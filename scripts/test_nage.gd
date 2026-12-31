extends SceneTree
## =============================================================================
## test_nage.gd — Dans l'eau profonde, le héros et les ennemis avancent moins vite
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_nage.gd
## Sur la carte d'essai seulement : la carte de jeu et Jeanzantest ne changent pas.

const Cartes := preload("res://scripts/cartes.gd")
const Nage := preload("res://scripts/nage.gd")
## Au fond du lac, plat sur une dizaine de mètres.
const AU_FOND := Vector3(98.0, -3.0, -108.0)
## Sur la terre ferme, au départ.
const AU_SEC := Vector3(0.0, 0.0, 12.0)
const EN_IMAGES := 30

var _nb := 0
var _echecs := 0
var _joueur: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[nage] "):
			_lignes.append(ligne))
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("nage"), "%s : le système est éteint" % carte)
		var terre := await _allure(AU_SEC, "avancer")
		var eau := await _allure(AU_FOND, "avancer")
		_verifier(terre > 1.0 and absf(eau - terre) < 0.05, "%s : aussi vite dans l'eau que sur terre (%.2f et %.2f m/s)" % [carte, eau, terre])
		await _tester_un_squelette(carte, 1.0)
		_verifier(_lignes.is_empty(), "%s : rien au journal" % carte)
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	var part := Catalogue.reglage("nage_part_vitesse")
	_verifier(is_equal_approx(part, 0.4), "essai : 40 %% de l'allure (%s)" % part)
	for touche: String in ["avancer", "reculer", "pas_gauche"]:
		var terre := await _allure(AU_SEC, touche)
		var eau := await _allure(AU_FOND, touche)
		_verifier(terre > 1.0 and absf(eau / terre - part) < 0.02, "essai, « %s » : %.2f m/s sur terre, %.2f dans l'eau" % [touche, terre, eau])
	await _tester_un_squelette("essai", 0.4)
	_verifier(Nage.d_un_ennemi(Catalogue.obtenir_pnj("dragon_boss")) == null
		and Nage.d_un_ennemi(Catalogue.obtenir_pnj("squelette_golem")) != null, "essai : l'eau ne ralentit pas Cethiel, mais le golem, si")
	await _tester_le_voleur()
	await _sauter_du_fond(part)
	await _entrer_et_sortir()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("CombatJoueur").intouchable = true
	await _physique(10)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _poser(ou: Vector3) -> void:
	_joueur.global_position = ou + Vector3.UP * 0.3
	_joueur.velocity = Vector3.ZERO
	await _physique(40)


func _vitesse() -> float:
	return Vector2(_joueur.velocity.x, _joueur.velocity.z).length()


func _allure(ou: Vector3, touche: String) -> float:
	await _poser(ou)
	Input.action_press(touche)
	await _physique(8)
	var vitesse := _vitesse()
	Input.action_release(touche)
	await _physique(2)
	return vitesse


# Il court vers le héros, à douze mètres, sur terre puis au fond du lac.
func _tester_un_squelette(carte: String, part: float) -> void:
	for lieu: Array in [["sur terre", AU_SEC, 1.0], ["dans l'eau", AU_FOND, part]]:
		await _poser(lieu[1] + Vector3(4.0, 0.0, 0.0))
		_lignes.clear()
		var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.id_pnj = "squelette_guerrier"
		ennemi.position = lieu[1] + Vector3(-8.0, 0.3, 0.0)
		current_scene.add_child(ennemi)
		await _physique(20)
		ennemi.distance_detection = 40.0
		ennemi._acharne = 100.0
		ennemi._changer_etat(ennemi.Etat.POURSUITE)
		var plus_vite := 0.0
		var detours := 0
		for i in 25:
			await physics_frame
			plus_vite = maxf(plus_vite, Vector2(ennemi.velocity.x, ennemi.velocity.z).length())
			detours += int(ennemi._detour_restant > 0.0)
		var attendue: float = ennemi.vitesse * lieu[2]
		_verifier(absf(plus_vite - attendue) < 0.1, "%s, %s : le squelette court à %.2f m/s, %.2f attendus" % [carte, lieu[0], plus_vite, attendue])
		_verifier(detours == 0, "%s, %s : il ne se croit pas bloqué" % [carte, lieu[0]])
		if lieu[2] < 1.0:
			_verifier(_lignes.any(func(l: String) -> bool: return l.contains("squelette_guerrier#") and l.contains("nage en ")),
				"%s : le journal dit que le squelette nage" % carte)
		ennemi.queue_free()
		await _physique(2)
	await _poser(AU_SEC)
	_lignes.clear()


# Le gobelin voleur a son propre déplacement (voleur.gd) : ralenti de même, il garde son but.
func _tester_le_voleur() -> void:
	await _poser(AU_SEC)
	var voleur: CharacterBody3D = get_first_node_in_group("gobelin_voleur").envoyer()
	_verifier(voleur != null, "essai : le gobelin voleur arrive")
	if voleur == null:
		return
	voleur.fuite_s = -60.0  # les mains vides, sa fuite ne dure que quelques secondes
	voleur._passer_a(voleur.Phase.FUITE)
	await _physique(70)  # son élan du départ passé
	voleur.global_position = AU_FOND + Vector3.UP * 0.3
	voleur.velocity = Vector3.ZERO
	voleur._but = Vector3.INF  # il choisira un terrier d'ici
	voleur._dernier = false
	await _physique(20)
	var but: Vector3 = voleur._but
	var coince: float = voleur.coince_s
	var plus_vite := 0.0
	for i in 90:
		await physics_frame
		plus_vite = maxf(plus_vite, Vector2(voleur.vitesse_voulue.x, voleur.vitesse_voulue.z).length())
	_verifier(absf(plus_vite - voleur.vitesse * 0.4) < 0.1, "essai, dans l'eau : le voleur fuit à %.2f m/s, %.2f sur terre" % [plus_vite, voleur.vitesse])
	_verifier(is_equal_approx(voleur.coince_s, coince) and voleur._but == but and voleur.phase == voleur.Phase.FUITE,
		"il ne se croit pas coincé, garde son terrier et ne disparaît pas")
	voleur.congedier()
	await _physique(2)
	await _poser(AU_SEC)
	_lignes.clear()


# Un saut du fond n'est pas une sortie de l'eau.
func _sauter_du_fond(part: float) -> void:
	await _poser(AU_FOND)
	Input.action_press("avancer")
	await _physique(3)
	Input.action_press("sauter")
	var plus_vite := 0.0
	var plus_haut := -INF
	for i in EN_IMAGES:
		await physics_frame
		plus_vite = maxf(plus_vite, _vitesse())
		plus_haut = maxf(plus_haut, _joueur.global_position.y)
	Input.action_release("sauter")
	Input.action_release("avancer")
	_verifier(plus_haut > AU_FOND.y + 1.0 and plus_vite < _joueur.vitesse * part + 0.05,
		"sauter au fond de l'eau n'accélère pas (%.2f m/s au plus, monté à %.2f)" % [plus_vite, plus_haut])


# Du milieu du lac à la terre : l'allure revient, et le journal le raconte.
func _entrer_et_sortir() -> void:
	await _poser(AU_SEC)
	_lignes.clear()
	await _poser(AU_FOND)
	_garder_celles_du_heros()
	_verifier(_lignes.size() == 1 and _lignes[0].contains("nage en ") and _lignes[0].contains("40 %"), "journal, à l'entrée : %s" % [_lignes])
	await _poser(AU_SEC)
	_garder_celles_du_heros()
	_verifier(_lignes.size() == 2 and _lignes[1].contains("a pied en "), "journal, à la sortie : %s" % [_lignes])
	var vitesse := await _allure(AU_SEC, "avancer")
	_verifier(absf(vitesse - _joueur.vitesse) < 0.05, "sorti de l'eau, toute son allure (%.2f m/s)" % vitesse)


# Un ennemi de la carte peut entrer dans l'eau pendant le test : sa ligne porte son numéro.
func _garder_celles_du_heros() -> void:
	_lignes = _lignes.filter(func(l: String) -> bool: return not l.contains("#"))
