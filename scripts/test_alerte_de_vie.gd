extends SceneTree
## =============================================================================
## test_alerte_de_vie.gd — On sent sa vie descendre sans regarder la barre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_alerte_de_vie.gd

const Bord := preload("res://scripts/bord_de_vie_basse.gd")
const Assaut := preload("res://scripts/assaut.gd")
const SON := "battement_de_coeur"

var _echecs := 0
var _personnage: Personnage
var _bord: CanvasLayer


func _initialize() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	_lancer_la_suite.call_deferred()


func _lancer_la_suite() -> void:
	_personnage = root.get_node("Joueur").personnage
	_personnage.definir_pv_max(10000)
	_personnage.restaurer_tout()
	_bord = Bord.new()
	root.add_child(_bord)
	await _images(5)
	_verifier(not _bord.visible, "vie pleine : rien à l'écran")
	await _le_bord()
	await _l_eclat()
	await _le_coeur()
	await _l_interrupteur()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


# La vie à [param part] du maximum, une fois l'éclat du coup effacé.
func _a(part: float) -> void:
	_personnage.restaurer_tout()
	_personnage.definir_pv(roundi(_personnage.obtenir_pv_max() * part))
	await _images(40)


func _perdre(part: float) -> void:
	_personnage.definir_pv(_personnage.obtenir_pv() - roundi(_personnage.obtenir_pv_max() * part))


func _le_bord() -> void:
	print("\n-- Le bord rouge --")
	await _a(0.52)
	_verifier(not _bord.visible, "52 % : rien")
	var forces := []
	for part in [0.5, 0.4, 0.3, 0.2, 0.15, 0.05]:
		await _a(part)
		forces.append(snappedf(_bord.bord, 0.01))
	_verifier(forces[0] > 0.0 and forces[0] < 0.3, "50 %% : il commence, léger (%.2f)" % forces[0])
	_verifier(forces[0] < forces[1] and forces[1] < forces[2] and forces[2] < forces[3] and forces[3] < forces[4],
		"il grossit de 50 à 15 %% %s" % [forces])
	_verifier(forces[4] == 1.0 and forces[5] == 1.0, "au plus fort à 15 % et en dessous")
	var fiche: Dictionary = Assaut.reglages().get("alerte_de_vie", {})
	var largeurs: Array = fiche["bord"]["largeur"] + [fiche["eclat"]["largeur"]] if not fiche.is_empty() else [1.0]
	_verifier(largeurs.max() <= 0.4, "il laisse au moins 60 %% de l'écran libre au centre %s" % [largeurs])
	var clic: Control = _bord.find_children("*", "Control", true, false)[0]
	_verifier(clic.mouse_filter == Control.MOUSE_FILTER_IGNORE and _bord.layer < 5, "il laisse passer les clics, sous les titres et les écrans")
	_personnage.definir_pv(0)
	await _images(2)
	_verifier(not _bord.visible, "mort : plus rien")
	_personnage.restaurer_tout()
	await _images(40)
	_verifier(not _bord.visible, "soigné : plus rien")


func _l_eclat() -> void:
	print("\n-- L'éclat de chaque coup --")
	var pics := []
	for perte in [0.01, 0.05, 0.15]:
		_personnage.restaurer_tout()
		await _images(30)
		_perdre(perte)
		await _images(2)
		pics.append(snappedf(_bord.eclat, 0.01))
	_verifier(pics[0] >= 0.15 and pics[0] < pics[1] and pics[1] < pics[2] and pics[2] >= 0.9, "plus fort si le coup est gros : 1, 5 et 15 %% %s" % [pics])
	await _images(16)
	var reste: float = _bord.eclat
	await _images(10)
	_verifier(reste > 0.0 and _bord.eclat == 0.0 and not _bord.visible, "encore là après 0,3 s, effacé avant 0,5 s")
	for cas in [[0.01, 0.2, 0.45, "petits coups"], [0.043, 0.9, 1.0, "coups de la vague 9"]]:
		var serie: Array = await _serie(cas[0])
		_verifier(serie[0] >= cas[1] and serie[0] <= cas[2], "%s, cinq par seconde : l'éclat monte à %.2f" % [cas[3], serie[0]])
		_verifier(serie[1] > serie[0] * 0.5 and serie[2] >= 0.0, "%s : il ne retombe pas entre deux (%.2f au plus bas), et ne baisse jamais au coup" % [cas[3], serie[1]])
	_personnage.definir_pv_max(5000)
	_personnage.restaurer_tout()
	await _images(40)
	_personnage.definir_pv_max(4000)
	await _images(1)
	_verifier(_bord.eclat == 0.0, "changer d'équipement ou se soigner : aucun éclat")
	_personnage.definir_pv_max(10000)


# Douze coups de [param perte], un toutes les 0,2 s : [le plus haut, le plus bas une fois lancé, la pire marche au coup].
func _serie(perte: float) -> Array:
	_personnage.restaurer_tout()
	await _images(40)
	var haut := 0.0
	var bas := 1.0
	var marche := 1.0
	for coup in 12:
		var avant: float = _bord.eclat
		_perdre(perte)
		await _images(1)
		marche = minf(marche, _bord.eclat - avant)
		for i in 11:
			haut = maxf(haut, _bord.eclat)
			if coup >= 6:
				bas = minf(bas, _bord.eclat)
			await _images(1)
	return [haut, bas, marche]


func _le_coeur() -> void:
	print("\n-- Le battement de cœur --")
	var sons := root.get_node("Sons")
	var nombres := []
	for part in [0.4, 0.34, 0.2, 0.1]:
		await _a(part)
		var nombre := 0
		var avant := 1.0
		for i in 300:
			await process_frame
			nombre += 1 if _bord.pouls > avant else 0
			avant = _bord.pouls
		nombres.append(nombre)
	_verifier(nombres[0] == 0, "40 % : aucun battement")
	_verifier(nombres[1] >= 4 and nombres[1] <= 6 and nombres[2] > nombres[1] and nombres[3] > nombres[2] and nombres[3] <= 15,
		"en 5 secondes à 34, 20 et 10 %% : %s battements, trois par seconde au plus" % [nombres.slice(1)])
	var chemins: Array = sons.evenements.get(SON, {}).get("fichiers", [])
	_verifier(not chemins.is_empty() and sons._lecteurs.any(func(l: AudioStreamPlayer) -> bool: return l.stream != null and l.stream.resource_path in chemins),
		"on l'entend %s" % [chemins])
	_personnage.restaurer_tout()
	await _images(40)
	_verifier(_bord.pouls == 0.0 and not _bord.visible, "soigné : le cœur se calme")


func _l_interrupteur() -> void:
	print("\n-- L'interrupteur --")
	Catalogue.forcer_systeme("alerte_de_vie", false)
	await _a(0.1)
	_perdre(0.05)
	await _images(2)
	_verifier(not _bord.visible and _bord.pouls == 0.0, "éteint : ni bord, ni éclat, ni cœur")
	Catalogue.forcer_systeme("alerte_de_vie", true)
	await _images(30)
	_verifier(_bord.visible, "rallumé : il revient")
	_personnage.restaurer_tout()
	_bord.queue_free()
	await _images(2)
