extends SceneTree
## =============================================================================
## test_gare.gd — La gare sur les deux cartes : porte sud, quai, chauffeur, train
## =============================================================================
##   godot --headless --path . -s res://scripts/test_gare.gd
## Le voyage d'une carte à l'autre : test_voyage.gd. La carte d'essai a une boucle, la
## carte de jeu garde la gare montrée au game designer (issue 257) : _tester_la_gare_du_jeu().

const Cartes := preload("res://scripts/cartes.gd")
const Gare := preload("res://scripts/gare.gd")
const Train := preload("res://scripts/train.gd")
const Voie := preload("res://scripts/voie.gd")
const Calques := preload("res://scripts/calques.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")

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
		if nom == "jeu":
			_tester_la_gare_du_jeu()
		else:
			_verifier(_gare.boucle, "la voie est une boucle")
			_tester_les_vues_de_loin()
		await _tester_la_porte()
		_tester_la_voie()
		await _tester_le_chauffeur(nom)
		await _tester_les_refus()
		if _gare.boucle:
			await _tester_la_boucle()
		else:
			await _tester_l_aller_retour()
	await _tester_la_vraie_porte()
	await _tester_jeanzantest()
	print("\n-- Une carte qui n'est pas citée --")
	Catalogue.choisir_reglages("essai+ailleurs")
	_verifier(not Catalogue.systeme_actif("gare"), "ni gare ni train : systemes_reserves.json")
	Catalogue.choisir_reglages("")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# La carte de jeu ne change pas sans l'accord du game designer : ces nombres sont ceux de
# la gare qu'on lui a montrée. À ne changer qu'avec lui.
func _tester_la_gare_du_jeu() -> void:
	print("\n-- La gare de la carte de jeu n'a pas bougé --")
	var train: Train = _gare.train
	_verifier(not _gare.boucle and _gare._voie.get_point_position(0).is_equal_approx(Vector3(104.5, 0.95, 34.0))
		and _gare._voie.get_point_position(6).is_equal_approx(Vector3(104.5, 0.25, 198.0)), "la voie, tout droit de la gare à la galerie")
	_verifier(is_equal_approx(_gare.reglages["vitesse_m_s"], 12.0), "12 m/s")
	_verifier(train._voitures[0]["noeud"].global_position.is_equal_approx(Vector3(104.5, 0.95, 53.8))
		and train._voitures[1]["noeud"].global_position.is_equal_approx(Vector3(104.5, 0.95, 41.4)), "le train, à sa place")
	_verifier(is_equal_approx(train._voitures[0]["noeud"].get_child(0).scale.x, 1.6)
		and is_equal_approx(train._voitures[1]["noeud"].get_child(0).scale.x, 1.6), "et de la même taille")
	var dalle: MeshInstance3D = _gare.get_node("Quai").get_child(0)
	_verifier(dalle.global_position.is_equal_approx(Vector3(96.95, 0.25, 48.5))
		and dalle.mesh.size.is_equal_approx(Vector3(9.9, 2.5, 25.0)), "le quai")
	var objets := _gare.get_node("Objets").find_children("*", "OmniLight3D", true, false)
	_verifier(objets.map(func(l: Node3D) -> Vector3: return l.global_position.snapped(Vector3.ONE * 0.01))
		== [Vector3(92.4, 4.7, 37.0), Vector3(92.4, 4.7, 60.0)]
		and _gare.get_node("Objets").find_children("*", "MeshInstance3D", true, false).size() == 6, "deux poteaux et leurs lanternes, rien d'autre")
	_verifier(_gare.chauffeur.global_position.is_equal_approx(Vector3(100.6, 1.5, 55.0))
		and _gare.descente.is_equal_approx(Vector3(100.0, 1.55, 42.0)), "le chauffeur, et l'endroit où l'on descend")


# De loin, le train, le quai et la halle ont une version simple : ses matières sont celles
# du modèle entier, elle ne fait pas d'ombre, et l'autre se cache derrière elle.
func _tester_les_vues_de_loin() -> void:
	print("\n-- De loin --")
	var vues := _gare.find_children("*_loin", "MeshInstance3D", true, false)
	_verifier(vues.size() == 5, "trois voitures, le quai et la halle ont leur version simple (%d)" % vues.size())
	for vue: MeshInstance3D in vues:
		var matieres := range(vue.mesh.get_surface_count()).map(func(s: int) -> Material: return vue.get_surface_override_material(s))
		var entier: Node3D = vue.get_parent().get_node(String(vue.name).trim_suffix("_loin"))
		_verifier(not matieres.has(null) and vue.visibility_range_begin > 0.0
			and vue.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and entier.get_node_or_null(entier.visibility_parent) == vue, "%s : %d matières" % [vue.name, matieres.size()])
	_verifier(not _gare._cadres.visible, "la galerie fermée n'éclaire rien")


# Aucune gare sur Jeanzantest : la carte est celle de `main`.
func _tester_jeanzantest() -> void:
	print("\n== Carte jeanzantest ==")
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	await scene_changed
	await _images(20)
	_carte = current_scene
	_heros = _carte.get_node("Player")
	_verifier(not _carte.has_node("Gare"), "ni gare ni train")
	_verifier(get_nodes_in_group("pnj_amicaux").all(func(p: Node) -> bool: return p.get("id_pnj") != "pnj_chauffeur"), "ni chauffeur")
	_verifier(_nombre_d_arches(_carte.get_node("Chateau/Mur_Sud_2")) == 0
		and not _libre(Vector3(93.7, 1.5, 26.0), Vector3(93.7, 1.5, 34.0)), "le mur sud est plein")


func _tester_la_porte() -> void:
	print("\n-- La porte sud et le quai --")
	var chateau := _carte.get_node("Chateau")
	var pan: Node3D = chateau.get_node("Mur_Sud_2")
	var deja: bool = pan.get_meta("porte", {}).has("arche_m")
	_verifier(_nombre_d_arches(pan) == (0 if deja else 1), "une arche, et une seule, dans le mur%s" % (" : la sienne" if deja else ""))
	var ouvert := []
	for x: float in [92.0, 92.8, 93.7, 94.6, 95.4]:
		ouvert.append(_libre(Vector3(x, 1.5, 26.0), Vector3(x, 1.5, 34.0)))
	_verifier(ouvert == [false, true, true, true, false], "2,4 m de passage, le mur est plein à côté %s" % [ouvert])
	_verifier(not _libre(Vector3(93.7, 4.0, 26.0), Vector3(93.7, 4.0, 34.0)), "et au-dessus")
	# Juste après le mur, puis juste au-dessus du quai (1,5 m et 1,2 m) : dessous, le sol peut monter.
	var devant := _genants(Vector3(94.0, 1.6, 34.0), Vector3(12.0, 2.4, 3.8))
	var dessus := _genants(Vector3(97.0, 4.1, 48.5), Vector3(10.0, 5.0, 25.0))
	if _gare.boucle:
		devant = _genants(Vector3(94.0, 1.6, 36.8), Vector3(5.0, 2.4, 9.5))
		dessus = _genants(Vector3(110.2, _gare._haut + 2.6, 59.5), Vector3(7.4, 5.0, 14.0))
	_verifier(devant.is_empty() and dessus.is_empty(), "rien du décor devant la porte ni sur le quai %s %s" % [devant, dessus])
	await _de_la_cour_au_quai()


# À pied, touche « avancer » tenue : tout droit par la porte. Le quai est droit devant, ou à
# gauche pour une boucle : on longe le mur, puis on monte par le nord.
func _de_la_cour_au_quai() -> void:
	_heros.get_node("CombatJoueur").intouchable = true
	_heros.global_position = Vector3(93.7, 0.5, 20.0)
	_heros.reset_physics_interpolation()
	_heros.cap = 0.0
	_heros.camera_rig.rotation.y = PI
	await _images()
	Input.action_press("avancer")
	var arrive := await _jusqu_a(func() -> bool: return _heros.global_position.z > (38.0 if _gare.boucle else 40.0), 12.0)
	if _gare.boucle:
		_heros.cap = PI / 2.0
		_heros.camera_rig.rotation.y = -PI / 2.0
		arrive = arrive and await _jusqu_a(func() -> bool: return _heros.global_position.x > 109.5, 12.0)
		_heros.cap = 0.0
		_heros.camera_rig.rotation.y = PI
		arrive = arrive and await _jusqu_a(func() -> bool: return _heros.global_position.z > 53.5, 12.0)
	Input.action_release("avancer")
	await _images(20)
	_verifier(arrive and absf(_heros.global_position.y - _gare._haut) < 0.15,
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
	# Un château qui a déjà la sienne (« arche_faite ») n'en reçoit aucune.
	_verifier(_nombre_d_arches(_carte.get_node("Chateau/Mur_Sud_2")) <= 1, "la gare n'ajoute pas la sienne à la leur")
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
	for i in range(0, int(_gare._longueur), 4):
		var rail: Vector3 = _gare._voie.sample_baked(float(i))
		for nom: String in _genants(rail + Vector3.UP * 2.75, Vector3(4.6, 5.0, 4.0)):
			genants["%s x=%.0f z=%.0f" % [nom, rail.x, rail.z]] = true
	for terrier: Node3D in get_nodes_in_group("terriers"):  # on ne bute pas dessus, mais il se voit
		if _gare._voie.get_closest_point(terrier.global_position).distance_to(terrier.global_position) < 6.0:
			genants["terrier %s" % terrier.global_position] = true
	_verifier(genants.is_empty(), "rien sur le passage du train %s" % [genants.keys()])
	var train: Train = _gare.train
	_verifier(train.devant_m + train.derriere_m < Gare.GALERIE - 3.0, "le train entier tient dans la galerie")
	if not _gare.boucle:
		return
	_verifier(train.place_du_voyageur().distance_to(_gare.descente) < 5.0, "à l'arrêt, son wagon est contre le quai")
	var fiche: Dictionary = _gare.reglages["trace"]["quai"]
	var trou := 0.0  # le plus large, entre le bord solide du quai et les voitures qui sont devant
	for forme in train._formes:
		var ici: Vector3 = _gare.get_node("Quai").to_local(forme.global_position)
		if absf(ici.z) < 7.0:
			trou = maxf(trou, ici.x - (forme.shape as BoxShape3D).size.x / 2.0 - 3.7 - float(fiche["bord_m"]))
	_verifier(trou < 0.7, "personne ne tombe entre le quai et le train (%.2f m)" % trou)
	# On passe la voie à pied : les bords du talus ne sont pas plus raides que ce qu'on monte.
	var bord: Vector2 = Voie.TALUS[1] - Voie.TALUS[0]
	_verifier(absf(bord.angle()) < _heros.floor_max_angle, "le talus se passe à pied (%.0f degrés)" % rad_to_deg(bord.angle()))


func _tester_le_chauffeur(nom: String) -> void:
	print("\n-- Le chauffeur --")
	var dialogue := _carte.get_node("Dialogue")
	var fenetre: CanvasLayer = _gare.fenetre
	_verifier(_gare.chauffeur in get_nodes_in_group("pnj_amicaux"), "on peut lui parler")
	# À côté de lui : de plus loin, sa fenêtre se referme aussitôt.
	_heros.global_position = _gare.chauffeur.global_position + _gare.chauffeur.global_position.direction_to(_gare.descente) * 2.5
	_heros.reset_physics_interpolation()
	await _images()
	dialogue._ouvrir(_gare.chauffeur)
	await _images()
	_verifier(fenetre.est_ouverte() and not dialogue.est_ouvert(), "clic droit : la fenêtre du départ s'ouvre")
	var texte: String = fenetre.texte.text
	if nom == "jeu":
		_verifier("carte d'essai" in texte and "brouillon" in texte and "elle t'attend" in texte,
			"il prévient avant le départ : « %s »" % texte)
	else:
		_verifier("Nouvelle partie" in texte and "{etat}" not in texte, "il dit où en est l'autre partie : « %s »" % texte)
	var boutons: Array[Node] = fenetre.boutons.get_children()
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
	_heros.global_position = _gare.descente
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
	PartieDecouverte.en_cours = true
	_messages.clear()
	_gare.partir(_gare.reglages["destinations"][0])
	_verifier(_gare.etat == Gare.Etat.A_QUAI and _messages.size() == 1, "pendant la découverte guidée : %s" % [_messages])
	PartieDecouverte.en_cours = false
	var vagues := _carte.get_node_or_null("Vagues")
	if vagues == null:
		return
	vagues.lancer(1)
	_verifier(_gare.empechement() != "", "pendant une vague : « %s »" % _gare.empechement())
	vagues.arreter()
	_verifier(_gare.empechement() == "", "les vagues arrêtées, il peut partir")


# Une impasse : il part, puis revient au quai en reculant.
func _tester_l_aller_retour() -> void:
	print("\n-- Départ, puis Espace --")
	var combat := _heros.get_node("CombatJoueur")
	var personnage: Personnage = root.get_node("Joueur").personnage
	_heros.camera_rig.rotation.y = 0.0
	_gare.partir(_gare.reglages["destinations"][0])
	await _images(60)
	var train: Train = _gare.train
	_verifier(_gare.etat == Gare.Etat.DEPART and _gare._milieu > _gare.au_quai, "le train part")
	_verifier(_heros.global_position.distance_to(train.place_du_voyageur()) < 0.3, "le héros est dans le wagon")
	_verifier(_heros.get_meta(Gare.A_BORD, Vector3.ZERO) == _gare.descente, "la partie s'écrira au quai")
	var pv := personnage.obtenir_pv()
	combat.recevoir_degats(50)
	_verifier(personnage.obtenir_pv() == pv, "à bord, rien ne le blesse")
	Input.action_press("avancer")
	await _images(20)
	Input.action_release("avancer")
	_verifier(_heros.global_position.distance_to(train.place_du_voyageur()) < 0.3, "il ne peut pas marcher hors du wagon")
	_espace()
	await _images(2)
	_verifier(_gare.etat == Gare.Etat.RETOUR, "Espace : le train revient")
	var rentre := await _jusqu_a(func() -> bool: return _gare.etat == Gare.Etat.A_QUAI, 20.0)
	await _images(20)
	_verifier(rentre and is_equal_approx(_gare._milieu, _gare.au_quai), "il s'arrête à sa place")
	_verifier(not combat.intouchable and _heros.is_physics_processing() and not _heros.has_meta(Gare.A_BORD),
		"le héros redevient comme avant")
	_verifier(_heros.is_on_floor() and absf(_heros.global_position.y - _gare._haut) < 0.15,
		"debout sur le quai %s" % _heros.global_position)


# Il part, le héros descend en route, et le train finit sa boucle : jamais en arrière.
func _tester_la_boucle() -> void:
	print("\n-- Départ, puis Espace --")
	var combat := _heros.get_node("CombatJoueur")
	var personnage: Personnage = root.get_node("Joueur").personnage
	_heros.camera_rig.rotation.y = 0.0
	var recule := [0]
	var avant := [_nez()]
	var suivre := func() -> void:
		# Au fond de la galerie il passe d'un bout de la boucle à l'autre : ce n'est pas rouler.
		var pas := _nez() - (avant[0] as Vector3)
		if pas.length() > 0.001 and pas.length() < 2.0 and pas.dot(_gare.train._voitures[0]["noeud"].global_basis.z) > 0.0:
			recule[0] += 1
		avant[0] = _nez()
	physics_frame.connect(suivre)
	_gare.partir(_gare.reglages["destinations"][0])
	await _images(60)
	var train: Train = _gare.train
	_verifier(_gare.etat == Gare.Etat.DEPART and _gare._milieu > _gare.au_quai, "le train part")
	_verifier(_heros.global_position.distance_to(train.place_du_voyageur()) < 0.3, "le héros est dans le wagon")
	_verifier(_heros.get_meta(Gare.A_BORD, Vector3.ZERO) == _gare.descente, "la partie s'écrira au quai")
	var pv := personnage.obtenir_pv()
	combat.recevoir_degats(50)
	_verifier(personnage.obtenir_pv() == pv, "à bord, rien ne le blesse")
	Input.action_press("avancer")
	await _images(20)
	Input.action_release("avancer")
	_verifier(_heros.global_position.distance_to(train.place_du_voyageur()) < 0.3, "il ne peut pas marcher hors du wagon")
	var vue: float = _heros.camera_rig.rotation.y
	var cap := train.cap()
	await _jusqu_a(func() -> bool: return _gare._milieu > _gare.au_quai + 40.0, 20.0)
	_verifier(absf(angle_difference(cap, train.cap())) > 0.5
		and absf(angle_difference(_heros.camera_rig.rotation.y - vue, train.cap() - cap)) < 0.05, "la vue tourne avec le wagon")
	_espace()
	await _images(2)
	_verifier(_gare.etat == Gare.Etat.FREINAGE, "Espace : le train freine")
	var descendu := await _jusqu_a(func() -> bool: return _gare.etat == Gare.Etat.A_VIDE, 10.0)
	await _images(30)
	_verifier(descendu and not combat.intouchable and _heros.is_physics_processing() and not _heros.has_meta(Gare.A_BORD),
		"le héros descend, et redevient comme avant")
	_verifier(_heros.is_on_floor(), "debout au bord de la voie %s" % _heros.global_position)
	_verifier(_gare.empechement() != "", "le train est reparti sans lui : « %s »" % _gare.empechement())
	# Le héros l'attend debout sur les rails, là où la locomotive va s'arrêter.
	await _jusqu_a(func() -> bool: return _gare.etat == Gare.Etat.ARRIVEE, 60.0)
	_heros.global_position = _gare._voie.sample_baked(_gare.au_quai) + Vector3.UP * 0.1
	_heros.reset_physics_interpolation()
	var rentre := await _jusqu_a(func() -> bool: return _gare.etat == Gare.Etat.A_QUAI, 60.0)
	physics_frame.disconnect(suivre)
	await _images(20)
	_verifier(train.pris_dedans(Calques.DECOR | Calques.PERSONNAGES).is_empty() and _heros.is_on_floor(),
		"qui attend sur les rails n'est pas pris dans le train %s" % _heros.global_position)
	_verifier(rentre and is_equal_approx(_gare._milieu, _gare.au_quai), "il finit son tour et revient à quai")
	_verifier(recule[0] == 0, "la locomotive devant, du départ au retour (%d images en arrière)" % recule[0])

	print("\n-- Espace trop tard --")
	_heros.global_position = _gare.descente
	await _images()
	_messages.clear()
	_gare._temps += float(_gare.reglages["apres_un_coup_s"])
	_gare.partir(_gare.reglages["destinations"][0])
	_gare._poser_a(_gare._longueur - Gare.GALERIE - _gare.train.vers_le_bout() - 1.0)
	_gare._vitesse = float(_gare.reglages["vitesse_m_s"])
	_espace()
	await _images(1)
	_verifier(_gare.etat == Gare.Etat.DEPART and _messages.size() == 2, "devant la galerie, on ne descend plus : %s" % [_messages])
	_gare._debarquer(_gare.descente)
	_gare.etat = Gare.Etat.A_VIDE
	await _jusqu_a(func() -> bool: return _gare.etat == Gare.Etat.A_QUAI, 60.0)


func _nez() -> Vector3:
	return _gare.train._voitures[0]["noeud"].global_position


func _espace() -> void:
	var saut := InputEventAction.new()
	saut.action = "sauter"
	saut.pressed = true
	root.push_input(saut)
