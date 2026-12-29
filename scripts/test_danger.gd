extends SceneTree
## =============================================================================
## test_danger.gd — Les squelettes des vagues peuvent tuer, jamais d'un seul coup
## =============================================================================
##   godot --headless --path . -s res://scripts/test_danger.gd

const Danger := preload("res://scripts/danger_des_vagues.gd")
const Assaut := preload("res://scripts/assaut.gd")
const NIVEAUX := [2, 4, 5, 6, 7, 8, 10, 11, 12]
const Bord := preload("res://scripts/bord_de_vie_basse.gd")
const CADENCE := 1.6

var _echecs := 0


func _initialize() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	_la_force_des_coups()
	_l_armure_et_le_plafond()
	_les_attaquants()
	_lancer_la_suite.call_deferred()


func _lancer_la_suite() -> void:
	await _le_bord_rouge()
	await _encercle()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


# La vie d'un héros moyen de cette vague : celle de son niveau, et ses cartes.
func _vie(numero: int) -> float:
	var i := mini(numero, 9) - 1
	return (1000.0 + 100.0 * (NIVEAUX[i] - 1)) * float(Assaut.reglages()["danger"]["force_du_heros"][i])


# Ce que [param brut] retire vraiment, une fois passé par l'armure du héros.
func _retire(brut: float, reduction: float, vie: int, special := false) -> float:
	return Danger.coup_recu(brut, reduction, vie, special) * (1.0 - reduction)


func _la_force_des_coups() -> void:
	print("\n-- Encerclé, immobile, sans défense --")
	for cas in [[1, 8.4], [5, 4.6], [6, 4.15], [7, 3.7], [8, 2.91], [9, 2.61]]:
		var n: int = cas[0]
		var vie := roundi(_vie(n))
		var coup := Danger.coup(n, NIVEAUX[n - 1], 40)
		var par_seconde := Danger.attaquants(n) / CADENCE
		var sans := vie / (_retire(coup, 0.0, vie) * par_seconde)
		var bleu := vie / (_retire(coup, 0.55, vie) * par_seconde)
		var violet := vie / (_retire(coup, 0.6, vie) * par_seconde)
		_verifier(absf(sans - cas[1]) <= cas[1] * 0.03 and absf(bleu - sans / 0.45) < 0.3 and violet > bleu,
			"vague %d : %.1f s sans armure, %.1f s au chevalier en bleu, %.1f s en violet" % [n, sans, bleu, violet])
	for cas in [[1, 2.4], [7, 5.4], [9, 7.7]]:
		var part: float = 100.0 * Danger.coup(cas[0], NIVEAUX[cas[0] - 1], 40) / _vie(cas[0])
		_verifier(absf(part - cas[1]) <= 0.1, "vague %d : un coup prend %.1f %% de la vie" % [cas[0], part])
	var montent := true
	for n in range(2, 100):
		montent = montent and Danger.coup(n, 12, 40) > Danger.coup(n - 1, 12, 40)
	_verifier(montent, "chaque vague frappe plus fort que la précédente, jusqu'à la 99")
	_verifier(is_equal_approx(Danger.coup(5, 7, 50), Danger.coup(5, 7, 40) * 1.25), "la hache garde ses 25 % de plus")


func _l_armure_et_le_plafond() -> void:
	print("\n-- Armure et plafond --")
	for reduction in [0.0, 0.45, 0.65]:
		_verifier(absf(_retire(1000.0, reduction, 100000) / 1000.0 - (1.0 - reduction)) <= 0.01,
			"armure %d %% : elle arrête bien %d %% du coup" % [roundi(reduction * 100.0), roundi(reduction * 100.0)])
	for reduction in [0.0, 0.65]:
		_verifier(absf(_retire(5000.0, reduction, 300) - 54.0) <= 1.0 and absf(_retire(5000.0, reduction, 300, true) - 75.0) <= 1.0,
			"300 points de vie, armure %d %% : 54 au plus, 75 pour un spécial sans coup levé" % roundi(reduction * 100.0))
	var vie := roundi((1000.0 + 5900.0) * 8.0)
	var lointain := _retire(Danger.coup(999, 60, 40), 0.0, vie)
	_verifier(absf(lointain / vie - 0.18) < 0.001, "vague 999, niveau 60 : 18 %, rien ne déborde")
	var plus_gros := 0.0
	for n in range(1, 1000):
		plus_gros = maxf(plus_gros, _retire(Danger.coup(n, 60, 50), 0.0, vie) / vie)
	var brute := float(Assaut.reglages()["speciaux"]["brute"]["coup"]["part_de_vie"])
	_verifier(brute + plus_gros < 0.99, "à pleine vie, le coup de la Brute puis un coup ordinaire ne tuent pas (%.0f %% et %.0f %% au plus)" % [brute * 100.0, plus_gros * 100.0])
	_verifier(Danger.coup_recu(0.2, 0.0, 1000, false) == 1, "un coup retire toujours au moins un point")


func _les_attaquants() -> void:
	print("\n-- Combien frappent à la fois --")
	var nombres := [1, 9, 13, 14, 19, 49, 98].map(Danger.attaquants)
	_verifier(nombres == [8, 8, 8, 9, 10, 16, 16], "8 jusqu'à la 13, un de plus toutes les 5 vagues, 16 au plus %s" % [nombres])


func _le_bord_rouge() -> void:
	print("\n-- Le bord rouge de vie basse --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	var bord: CanvasLayer = Bord.new()
	root.add_child(bord)
	await process_frame
	var vie := personnage.obtenir_pv_max()
	for cas in [[1.0, false, "vie pleine"], [0.32, false, "32 %"], [0.29, true, "29 %"], [0.33, true, "remonté à 33 % : il reste, sans clignoter"],
			[0.36, false, "36 %"], [0.05, true, "5 %"], [0.0, false, "mort"]]:
		personnage.definir_pv(roundi(vie * cas[0]))
		await process_frame
		_verifier(bord.visible == cas[1], "%s : %s" % [cas[2], "rouge" if cas[1] else "rien"])
	personnage.restaurer_tout()
	personnage.definir_pv(roundi(vie * 0.1))
	await process_frame
	var clic: Control = bord.find_children("*", "Control", true, false)[0]
	_verifier(bord.visible and clic.mouse_filter == Control.MOUSE_FILTER_IGNORE and bord.layer < 5, "il laisse passer les clics, sous les titres et les écrans")
	personnage.restaurer_tout()
	await process_frame
	_verifier(not bord.visible, "soigné : plus rien")
	bord.queue_free()


# Le robot immobile : dans la vraie carte, au milieu de la foule, sans défense.
func _encercle() -> void:
	print("\n-- Encerclé pour de vrai --")
	change_scene_to_file("res://scenes/jeanzantest.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	var joueur := root.get_node("Joueur")
	var corps: CharacterBody3D = current_scene.get_node("Player")
	var vagues: Node = current_scene.get_node("Vagues")
	for i in 1200:
		await physics_frame
		if vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	var choix: Node = current_scene.get_node("EcranChoix")
	# Du moment où ils l'entourent jusqu'à sa mort, moyenne de trois essais : les « secondes »
	# du réglage, plus 0,6 s avant le premier coup.
	for cas in [[3, 7.3], [7, 4.3], [8, 3.5], [9, 3.2]]:
		var durees := []
		for essai in 3:
			durees.append(await _mourir_encercle(cas[0], joueur, corps, vagues, choix))
		var moyenne: float = durees.reduce(func(somme: float, d: float) -> float: return somme + d, 0.0) / durees.size()
		_verifier(absf(moyenne - cas[1]) <= cas[1] * 0.12, "vague %d : mort en %.1f s pour %.1f voulues %s" % [cas[0], moyenne, cas[1],
			durees.map(func(d: float) -> float: return snappedf(d, 0.1))])


func _mourir_encercle(numero: int, joueur: Node, corps: CharacterBody3D, vagues: Node, choix: Node) -> float:
	joueur.personnage.definir_niveau(NIVEAUX[numero - 1])
	for i in 200:  # les cartes de niveau : on prend, elles ne changent pas la mesure
		await process_frame
		if choix.est_ouvert():
			choix._ouvert_depuis = 10.0
			choix.choisir(0)
	vagues.commande(PackedStringArray([str(numero)]))
	var foule := []
	for i in 6000:
		joueur.assaut.vie = 1.0
		joueur.personnage.definir_pv(joueur.personnage.obtenir_pv_max())
		corps.global_position = Vector3(0.0, 1.0, 200.0)
		await physics_frame
		foule = vagues.ennemis_vivants().filter(func(e: Node) -> bool: return not e.inebranlable and not e.marche.chasseur)
		if foule.size() >= 12:
			break
	for gros in vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.marche.chasseur):
		gros.set_physics_process(false)  # sa charge n'est pas un coup de la foule
	corps.global_position = Vector3(0.0, 0.5, 0.0)
	corps.velocity = Vector3.ZERO
	for i in foule.size():
		foule[i].global_position = corps.global_position + Vector3(1.3 if i % 2 == 0 else 2.6, 0.0, 0.0).rotated(Vector3.UP, TAU * i / foule.size())
		foule[i].marche.frappe()
	# La vie d'un héros moyen de cette vague, sans armure ni carte.
	var vie := roundi(_vie(numero))
	joueur.personnage.equipement.vider() if joueur.personnage.equipement.has_method("vider") else null
	joueur.personnage.definir_pv_max(vie)
	joueur.personnage.definir_pv(vie)
	var coups := []
	var avant := vie
	var secondes := 0.0
	var premier := -1.0
	while joueur.personnage.est_vivant() and secondes < 60.0:
		await physics_frame
		secondes += 1.0 / 60.0
		var pv: int = joueur.personnage.obtenir_pv()
		if pv < avant:
			coups.append([secondes, avant - pv])
			premier = secondes if premier < 0.0 else premier
		avant = pv
	_verifier(joueur.personnage.reduction_armure() == 0.0 and secondes < 60.0, "vague %d : sans armure, %.1f s, le premier coup à %.1f s" % [numero, secondes, premier])
	var plus_gros: float = coups.map(func(c: Array) -> int: return c[1]).max() * 100.0 / vie
	var ensemble := 0
	for c in coups:
		ensemble = maxi(ensemble, coups.filter(func(autre: Array) -> bool: return autre[0] >= c[0] and autre[0] < c[0] + 1.5).size())
	_verifier(ensemble <= Danger.attaquants(numero) + 1, "vague %d : %d coups au plus en 1,5 s" % [numero, ensemble])
	_verifier(plus_gros < 24.75, "vague %d : deux coups au plus au même instant, %.1f %% de la vie" % [numero, plus_gros])
	for i in 1500:
		await physics_frame
		if vagues._ecran != null:
			break
	for i in 70:
		await process_frame
	vagues._ecran.find_child("Action", true, false).pressed.emit()
	for i in 900:
		await physics_frame
		if joueur.personnage.est_vivant() and not corps.get_node("RetourAuSpawn").en_cours():
			break
	return secondes
