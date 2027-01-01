extends SceneTree
## =============================================================================
## test_gain_des_vagues.gd — Une vague plus dure rapporte un peu plus
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gain_des_vagues.gd
## Vraie carte d'essai : de vraies vagues, un squelette tué pour l'expérience, et la
## fouille d'un corps qui porte deux objets.

const Vagues := preload("res://scripts/vagues.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const TIRAGES := 1000

var _echecs := 0
var _vagues: Node
var _butin_joueur: Node
var _heros: Node  # l'autoload Joueur
var _perso: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _lancer() -> void:
	var rien := func(n: int) -> bool: return Vagues.gain_en_plus(n) == 0.0
	Catalogue.choisir_reglages("")
	_verifier([1, 9, 20, 500].all(rien), "carte de jeu : aucune vague ne rapporte plus")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages("essai")
	_verifier([1, 9, 20, 500].all(rien), "une carte qui reprend les réglages d'essai (Jeanzantest) : non plus")
	CarteHeritiere.ranger()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_la_part()
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("geants_vague", false)  # au hasard : voir test_geants_vague.gd
	Catalogue.forcer_systeme("vagues_solides", false)  # les vagues ordinaires, encore celles des autres cartes
	await _images(30)
	_vagues = scene.get_node("Vagues")
	_butin_joueur = scene.find_child("ButinJoueur", true, false)
	_heros = root.get_node("Joueur")
	_perso = _heros.personnage
	_perso.invulnerable = true
	for n: int in [1, 9, 21]:
		await _experience(n)
	await _au_niveau_maximum()
	await _butin()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_part() -> void:
	print("\n-- La part en plus --")
	var parts := range(1, 1001).map(func(n: int) -> float: return Vagues.gain_en_plus(n))
	var maximum := float(Catalogue.reglages_vagues()["gain_en_plus_max"])
	var monte := true
	for i in range(1, parts.size()):
		monte = monte and parts[i] >= parts[i - 1]
	_verifier(parts[0] == 0.0 and monte and is_equal_approx(parts[19], maximum) and is_equal_approx(parts[999], maximum),
		"rien à la vague 1, +%.0f %% à la 9, +%.0f %% à la 15, +%.0f %% dès la 20, jamais plus" % [
			parts[8] * 100.0, parts[14] * 100.0, parts[19] * 100.0])


# Lance la vague [param n] et rend son premier squelette.
func _un_squelette(n: int) -> CharacterBody3D:
	_vagues.lancer(n)
	for i in 600:
		await physics_frame
		if not _vagues.ennemis_vivants().is_empty():
			break
	return _vagues.ennemis_vivants()[0]


func _experience(n: int) -> void:
	print("\n-- Vague %d : l'expérience d'un squelette --" % n)
	_perso.definir_niveau(10)
	var ennemi: CharacterBody3D = await _un_squelette(n)
	var avant := _perso.obtenir_experience()
	ennemi.subir_degats(ennemi.pv_max)
	var voulue := roundi(Vagues.gain_en_plus(n) * Catalogue.experience_requise(11))
	_verifier(_perso.obtenir_niveau() == 11 and _perso.obtenir_experience() - avant == voulue,
		"un niveau, et %d d'expérience en plus sur les %d du suivant (voulu %d)" % [
			_perso.obtenir_experience() - avant, Catalogue.experience_requise(11), voulue])
	_vagues.arreter()
	await _images(5)


func _au_niveau_maximum() -> void:
	_perso.definir_niveau(Catalogue.niveau_max())
	var ennemi: CharacterBody3D = await _un_squelette(21)
	ennemi.subir_degats(ennemi.pv_max)
	_verifier(_perso.obtenir_niveau() == Catalogue.niveau_max() and _perso.obtenir_experience() == 0,
		"niveau maximum : rien ne déborde")
	_vagues.arreter()
	await _images(5)


func _butin() -> void:
	print("\n-- Le second objet --")
	var ennemi: CharacterBody3D = await _un_squelette(21)
	ennemi.tirage.seed = 7
	var deux := 0
	for i in TIRAGES:
		ennemi.butin = {}
		ennemi.autres_butins = []
		ennemi._laisser_butin()
		deux += int(not ennemi.autres_butins.is_empty())
		ennemi.get_node("SigneButin").free()
	_verifier(absf(float(deux) / TIRAGES - ennemi.gain_en_plus) <= 0.05,
		"vague 21 : un second objet %.0f fois sur cent" % (deux * 100.0 / TIRAGES))
	ennemi.subir_degats(ennemi.pv_max)
	ennemi.butin = {"id": "piece", "rarete": "commun", "quantite": 40}
	ennemi.autres_butins = [{"id": "potion_vie", "rarete": "commun", "quantite": 1}]
	ennemi.global_position = root.get_node("Joueur").get_tree().get_first_node_in_group("joueur").global_position
	var pris := [0]
	ennemi.butin_pris.connect(func() -> void: pris[0] += 1)
	var bourse: int = _heros.inventaire.pieces
	var potions: int = _heros.inventaire.compter("potion_vie")
	var fouille: bool = _butin_joueur.fouiller(ennemi)
	_verifier(fouille and _heros.inventaire.pieces == bourse + 40 and _heros.inventaire.compter("potion_vie") == potions + 1,
		"une seule fouille donne les deux")
	_verifier(pris[0] == 1 and ennemi.butin.is_empty() and ennemi.get_node_or_null("SigneButin") == null,
		"le corps est vidé une seule fois")
	_vagues.arreter()
	var ordinaire: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ordinaire.id_pnj = "squelette_guerrier"
	current_scene.add_child(ordinaire)
	_verifier(ordinaire.gain_en_plus == 0.0, "hors des vagues, un squelette ne donne rien de plus")
	ordinaire.free()
