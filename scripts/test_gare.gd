extends SceneTree
## =============================================================================
## test_gare.gd — La gare sur les deux cartes : porte sud, quai, chauffeur, train
## =============================================================================
##   godot --headless --path . -s res://scripts/test_gare.gd
## Le voyage d'une carte à l'autre : test_voyage.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Gare := preload("res://scripts/gare.gd")
const Train := preload("res://scripts/train.gd")

var _echecs := 0
var _carte: Node3D
var _gare: Node3D
var _heros: CharacterBody3D
var _messages: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n := 5) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000.0)
	while Time.get_ticks_msec() < fin:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _lancer() -> void:
	for nom: String in ["jeu", "essai"]:
		print("\n== Carte %s ==" % nom)
		change_scene_to_file(Cartes.CARTES[nom]["scene"])
		await scene_changed
		await _images(20)
		_carte = current_scene
		_gare = _carte.get_node_or_null("Gare")
		_verifier(_gare != null, "la gare est là")
		if _gare == null:
			continue
		_heros = _carte.get_node("Player")
		_verifier(not _gare.has_meta(&"sons"), "sons_jeu.gd ne la prend pas pour un tir (signal « arrive »)")
		_messages.clear()
		_gare.message.connect(func(texte: String) -> void: _messages.append(texte))
		await _tester_la_porte()
		_tester_la_voie()
		await _tester_le_chauffeur(nom)
		await _tester_les_refus()
		await _tester_l_aller_retour()
	await _tester_la_vraie_porte()
	print("\n-- Une carte qui n'est pas citée --")
	Catalogue.choisir_reglages("essai+ailleurs")
	_verifier(not Catalogue.systeme_actif("gare"), "ni gare ni train : systemes_reserves.json")
	Catalogue.choisir_reglages("")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_la_porte() -> void:
	print("\n-- La porte sud et le quai --")
	var chateau := _carte.get_node("Chateau")
	var pan: Node3D = chateau.get_node("Mur_Sud_2")
	_verifier(_nombre_d_arches(pan) == 1, "une arche, et une seule, dans le mur")
	var ouvert := []
	for x: float in [92.0, 92.8, 93.7, 94.6, 95.4]:
		ouvert.append(_libre(Vector3(x, 1.5, 26.0), Vector3(x, 1.5, 34.0)))
	_verifier(ouvert == [false, true, true, true, false], "2,4 m de passage, le mur est plein à côté %s" % [ouvert])
	_verifier(not _libre(Vector3(93.7, 4.0, 26.0), Vector3(93.7, 4.0, 34.0)), "et au-dessus")
	_verifier(_genants(Vector3(94.0, 1.6, 33.6), Vector3(12.0, 2.4, 4.6)).is_empty()
		and _genants(Vector3(97.0, 3.0, 48.5), Vector3(10.0, 5.0, 25.0)).is_empty(),
		"rien du décor devant la porte ni sur le quai %s %s" % [_genants(Vector3(94.0, 1.6, 33.6), Vector3(12.0, 2.4, 4.6)),
			_genants(Vector3(97.0, 3.0, 48.5), Vector3(10.0, 5.0, 25.0))])
	await _de_la_cour_au_quai()


# À pied, touche « avancer » tenue.
func _de_la_cour_au_quai() -> void:
	_heros.get_node("CombatJoueur").intouchable = true
	_heros.global_position = Vector3(93.7, 0.5, 20.0)
	_heros.reset_physics_interpolation()
	_heros.cap = 0.0
	_heros.camera_rig.rotation.y = PI
	await _images()
	Input.action_press("avancer")
	var arrive := await _jusqu_a(func() -> bool: return _heros.global_position.z > 40.0, 12.0)
	Input.action_release("avancer")
	await _images(20)
	_verifier(arrive and absf(_heros.global_position.y - Gare.HAUT_DU_QUAI) < 0.15,
		"on passe la porte et on monte sur le quai %s" % _heros.global_position)
	_heros.get_node("CombatJoueur").intouchable = false


# Les portes du château allumées (chateau_cassable.gd) : la gare se sert de la leur.
func _tester_la_vraie_porte() -> void:
	print("\n-- Avec les portes du château --")
	Catalogue.forcer_systeme("chateau_cassable", true)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await scene_changed
	await _images(20)
	_carte = current_scene
	_gare = _carte.get_node("Gare")
	_heros = _carte.get_node("Player")
	_verifier(_nombre_d_arches(_carte.get_node("Chateau/Mur_Sud_2")) == 1, "une seule arche : la leur")
	var porte: Node3D = _carte.get_node("ChateauCassable/PorteDroite")
	_verifier(porte.ouverte, "elle est ouverte au départ")
	await _de_la_cour_au_quai()
	Catalogue.revenir_aux_differences()


func _nombre_d_arches(pan: Node) -> int:
	return pan.find_children("Arche*", "Node3D", false, false).size()


func _libre(depuis: Vector3, vers: Vector3) -> bool:
	var requete := PhysicsRayQueryParameters3D.create(depuis, vers, 0xFFFFFFFF, [_heros.get_rid()])
	return _carte.get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


# Ce qui n'est pas à la gare dans cette boîte.
func _genants(milieu: Vector3, taille: Vector3) -> Array:
	var boite := BoxShape3D.new()
	boite.size = taille
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boite
	requete.transform.origin = milieu
	requete.collision_mask = 0xFFFFFFFF
	requete.exclude = [_heros.get_rid()]
	for corps: CollisionObject3D in _gare.find_children("*", "CollisionObject3D", true, false):
		requete.exclude += [corps.get_rid()]
	return _carte.get_world_3d().direct_space_state.intersect_shape(requete).map(
		func(touche: Dictionary) -> String: return touche["collider"].name)


# Rien du décor sur le passage du train, et le sol n'est jamais plus haut que les rails.
func _tester_la_voie() -> void:
	print("\n-- La voie --")
	var genants := {}
	for i in range(0, 164, 4):
		var rail: Vector3 = _gare._voie.sample_baked(float(i))
		for nom: String in _genants(rail + Vector3.UP * 2.75, Vector3(4.6, 5.0, 4.0)):
			genants["%s z=%.0f" % [nom, rail.z]] = true
	_verifier(genants.is_empty(), "rien sur le passage du train %s" % [genants.keys()])


func _tester_le_chauffeur(nom: String) -> void:
	print("\n-- Le chauffeur --")
	var dialogue := _carte.get_node("Dialogue")
	var fenetre: CanvasLayer = _gare.fenetre
	_verifier(_gare.chauffeur in get_nodes_in_group("pnj_amicaux"), "on peut lui parler")
	dialogue._ouvrir(_gare.chauffeur)
	await _images()
	_verifier(fenetre.est_ouverte() and not dialogue.est_ouvert(), "clic droit : la fenêtre du départ s'ouvre")
	var texte: String = fenetre.texte.text
	if nom == "jeu":
		_verifier("carte d'essai" in texte and "brouillon" in texte and "elle t'attend" in texte,
			"il prévient avant le départ : « %s »" % texte)
	else:
		_verifier("Nouvelle partie" in texte and "{etat}" not in texte, "il dit où en est l'autre partie : « %s »" % texte)
	var boutons := fenetre.boutons.get_children()
	_verifier(boutons.size() == 2 and boutons[0].text == "Rester ici" and boutons[0].has_focus(),
		"« Rester ici » est le choix par défaut")
	boutons[0].pressed.emit()
	await _images()
	_verifier(not fenetre.est_ouverte() and _gare.etat == Gare.Etat.A_QUAI, "rester : rien ne bouge")

	_gare.proposer()
	var echap := InputEventAction.new()
	echap.action = "pause"
	echap.pressed = true
	root.push_input(echap)
	await _images()
	_verifier(not fenetre.est_ouverte() and not paused and _gare.etat == Gare.Etat.A_QUAI,
		"Échap : on reste, sans ouvrir le menu")
	_gare.proposer()
	_carte.get_node("Carte").basculer()
	await _images()
	_verifier(not fenetre.est_ouverte(), "ouvrir la carte ferme sa fenêtre")
	_carte.get_node("Carte").fermer()
	_gare.proposer()
	_heros.global_position = Vector3(80.0, 0.5, 0.0)
	await _images()
	_verifier(not fenetre.est_ouverte(), "s'éloigner aussi")
	_heros.global_position = Gare.DESCENTE
	await _images()


func _tester_les_refus() -> void:
	print("\n-- Quand il ne part pas --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	_messages.clear()
	_heros.get_node("CombatJoueur").recevoir_degats(5)
	await _images(2)
	_gare.partir(_gare.reglages["destinations"][0])
	_verifier(_gare.etat == Gare.Etat.A_QUAI and _messages.size() == 1, "juste après un coup : %s" % [_messages])
	_gare._temps += float(_gare.reglages["apres_un_coup_s"])
	_verifier(_gare.empechement() == "", "cinq secondes plus tard, il peut partir")
	personnage.definir_pv(personnage.obtenir_pv_max())
	var vagues := _carte.get_node_or_null("Vagues")
	if vagues == null:
		return
	vagues.lancer(1)
	_verifier(_gare.empechement() != "", "pendant une vague : « %s »" % _gare.empechement())
	vagues.arreter()
	_verifier(_gare.empechement() == "", "les vagues arrêtées, il peut partir")


func _tester_l_aller_retour() -> void:
	print("\n-- Départ, puis Espace --")
	var combat := _heros.get_node("CombatJoueur")
	var personnage: Personnage = root.get_node("Joueur").personnage
	_heros.camera_rig.rotation.y = 0.0
	_gare.partir(_gare.reglages["destinations"][0])
	await _images(60)
	var train: Train = _gare.train
	_verifier(_gare.etat == Gare.Etat.DEPART and _gare._milieu > Gare.AU_QUAI, "le train part")
	_verifier(_heros.global_position.distance_to(train.place_du_voyageur()) < 0.3, "le héros est dans le wagon")
	_verifier(_heros.get_meta(Gare.A_BORD, Vector3.ZERO) == Gare.DESCENTE, "la partie s'écrira au quai")
	var pv := personnage.obtenir_pv()
	combat.recevoir_degats(50)
	_verifier(personnage.obtenir_pv() == pv, "à bord, rien ne le blesse")
	Input.action_press("avancer")
	await _images(20)
	Input.action_release("avancer")
	_verifier(_heros.global_position.distance_to(train.place_du_voyageur()) < 0.3, "il ne peut pas marcher hors du wagon")
	var saut := InputEventAction.new()
	saut.action = "sauter"
	saut.pressed = true
	root.push_input(saut)
	await _images(2)
	_verifier(_gare.etat == Gare.Etat.RETOUR, "Espace : le train fait demi-tour")
	var rentre := await _jusqu_a(func() -> bool: return _gare.etat == Gare.Etat.A_QUAI, 20.0)
	await _images(20)
	_verifier(rentre and is_equal_approx(_gare._milieu, Gare.AU_QUAI), "il s'arrête à sa place")
	_verifier(not combat.intouchable and _heros.is_physics_processing() and not _heros.has_meta(Gare.A_BORD),
		"le héros redevient comme avant")
	_verifier(_heros.is_on_floor() and absf(_heros.global_position.y - Gare.HAUT_DU_QUAI) < 0.15,
		"debout sur le quai %s" % _heros.global_position)
