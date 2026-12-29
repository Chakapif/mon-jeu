extends "res://scripts/test_siege_infernal.gd"
## =============================================================================
## test_grande_tour.gd — Un éléphant et un infernal ouvrent la grande tour
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_grande_tour.gd
## Un mur cède, la tour tient : le héros qui est dedans n'est ni blessé, ni enseveli, ni
## enfermé. Code 1 si échec.

const MurDeTour := preload("res://scripts/mur_de_tour.gd")
const PIED := 4.0  # m du mur : au pied de la pente, avant la clôture de l'arène

var _tour: Node3D


func _tout_tester() -> void:
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	_personnage = root.get_node("Joueur").personnage
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	_verifier(current_scene.find_children("Mur_Tour", "", true, false).is_empty(), "aucun mur de tour ne s'y casse")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("chateau_cassable", true)
	Catalogue.forcer_systeme("siege", true)
	await _ouvrir_l_essai()
	_chateau = get_first_node_in_group("chateau_cassable")
	_de_base = _siege.reglages.duplicate(true)
	await _attendre(func() -> bool: return _chateau.tour != null, 10.0)
	_tour = _chateau.tour
	_verifier(_tour != null, "la grande tour peut s'ouvrir")
	if _tour == null:
		return
	await _attendre(Navigation.pour(_joueur).batiments_prets, 60.0)
	await _tester_le_mur_entier()
	await _tester_le_trou()
	await _tester_ne_pas_etre_pris_dedans()
	await _tester_la_partie_de_la_tour()
	await _tester_l_elephant_et_la_tour(Vector3(0.5, 0, 11.0), "devant ce mur")
	await _tester_l_elephant_et_la_tour(Vector3(4.0, 0, -22.0), "de l'autre côté")
	await _tester_l_infernal_et_la_tour()


func _ici(x: float, y: float, z: float) -> Vector3:
	return _tour.pan.to_global(Vector3(x, y, z))


# Le héros marche en ligne droite, avec son vrai corps. Rend où il finit, vu du mur.
func _marcher(de: Vector3, vers: Vector3) -> Vector3:
	_joueur.set_physics_process(false)
	_joueur.global_position = de + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	for i in 240:
		var reste := (vers - _joueur.global_position) * Vector3(1, 0, 1)
		if reste.length() < 0.2:
			break
		_joueur.velocity = reste.normalized() * 5.0 + Vector3.UP * (_joueur.velocity.y - 0.35 if not _joueur.is_on_floor() else -0.5)
		_joueur.move_and_slide()
		await physics_frame
	_joueur.set_physics_process(true)
	return _tour.pan.to_local(_joueur.global_position)


func _tester_le_mur_entier() -> void:
	print("-- Entière --")
	_verifier(_tour.etat() == [0, 0] and not _tour.est_perce(), "aucun coup")
	var fin := await _marcher(_ici(0, 0, -3), _ici(0, 0, PIED))
	_verifier(fin.z < 0.0, "le mur arrête le héros (%s)" % fin.snappedf(0.1))
	_verifier(MurDeTour.de(_tour._batisse) == _tour, "un choc contre la tour est pour ce mur")
	_verifier(_tour.casse_ici(_ici(0, 1, 1)) and not _tour.casse_ici(_ici(0, 1, -13)) and not _tour.casse_ici(_ici(6, 1, 1)), "seulement à cet endroit-là")


func _tester_le_trou() -> void:
	print("-- Percée --")
	var formes: int = _tour._batisse.find_children("*", "CollisionShape3D", false, false).size()
	_joueur.global_position = _ici(0, 0.1, -2.5)
	var vie := _personnage.obtenir_pv()
	for i in int(_tour.reglages["coups"]):
		_tour.fremir(1, 1.0)
		_tour.encaisser(1, _tour.milieu(1), -_tour.pan.global_basis.z)
	_verifier(_tour.est_perce() and _personnage.obtenir_pv() == vie, "trois coups l'ouvrent, le héros juste derrière n'a rien")
	await _images(60)
	var fin := await _marcher(_ici(0, 0, -3), _ici(0, 0, PIED))
	_verifier(fin.z > PIED - 0.5 and fin.y < -0.6, "il sort par le trou et descend dans la cour (%s)" % fin.snappedf(0.1))
	fin = await _marcher(_ici(1.0, -0.9, PIED), _ici(-0.5, 0, -3))
	_verifier(fin.z < -2.5 and fin.y > -0.2, "il remonte la pente et rentre (%s)" % fin.snappedf(0.1))
	var batiment: Node3D = _tour.batiment
	var devant: Vector3 = _tour.pan.to_local(batiment.devant())
	fin = await _marcher(batiment._batiment.to_global(Vector3(0, 0.96, 0)), batiment.devant())
	_verifier(Vector2(fin.x - devant.x, fin.z - devant.z).length() < 1.0, "la porte de la tour sert toujours de sortie")
	var route: PackedVector3Array = Navigation.pour(_joueur).chemin(_ici(5, -0.9, PIED), _ici(0, 0, -4))
	_verifier(Navigation.pour(_joueur).par_un_passage(route) and Navigation.longueur_de(route) < 16.0, "les ennemis ordinaires passent par là : %.0f m" % Navigation.longueur_de(route))
	_tour.reparer()
	await _images(5)
	_verifier(_tour._batisse.find_children("*", "CollisionShape3D", false, false).size() == formes, "réparée : rien ne reste en trop")
	fin = await _marcher(_ici(0, 0, -3), _ici(0, 0, PIED))
	_verifier(fin.z < 0.0, "et le mur arrête de nouveau")


func _tester_ne_pas_etre_pris_dedans() -> void:
	print("-- Réparer, debout dans le trou --")
	for z: float in [-0.2, 0.2]:
		_tour.encaisser(99, _tour.milieu(1), -_tour.pan.global_basis.z)
		await _images(3)
		_joueur.global_position = _ici(0.3, 0.05, z)
		_tour.reparer()
		await _images(20)
		var ici: Vector3 = _tour.pan.to_local(_joueur.global_position)
		_verifier(absf(ici.z) > _tour._demi_epaisseur(0.0) + 0.3 and signf(ici.z) == signf(z), "le héros se retrouve %s (%s)" % ["dehors" if z > 0.0 else "dans la salle", ici.snappedf(0.1)])
	_mettre_a_l_abri()


func _tester_la_partie_de_la_tour() -> void:
	print("-- La partie --")
	_tour.encaisser(2, _tour.milieu(1), -_tour.pan.global_basis.z)
	_verifier(_sauvegarde.chateau.get("tour") == 2, "les coups sont écrits dans la partie")
	var auto := Sauvegarde.new()
	var abimes := []
	_verifier(auto._lire_chateau({"murs": {}, "portes": {}, "tour": 2.0}, abimes).get("tour") == 2 and abimes.is_empty(), "et relus")
	_verifier(not auto._lire_chateau({"murs": {}, "portes": {}}, abimes).has("tour") and abimes.is_empty(), "une partie d'avant se lit toujours")
	auto.free()
	_tour.reparer()


# [param depart] : dans le repère du mur, au sol. Le héros est dans la salle.
func _tester_l_elephant_et_la_tour(depart: Vector3, ou: String) -> void:
	print("-- Un éléphant, %s --" % ou)
	_siege.commande(["stop"])
	_personnage.restaurer_tout()
	_joueur.global_position = _ici(0.5, 0.1, -4.0)
	_joueur.reset_physics_interpolation()
	var vie := _personnage.obtenir_pv()
	_elephant = Apparition.creer(ID)
	_elephant.position = Navigation.pour_un_gros(_joueur, 1.35, 4.6, PlaceDeCombat.NIVEAU_EAU).au_plus_pres(_ici(depart.x, 0, depart.z)) + Vector3.UP * 0.1
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	var perce := await _attendre(func() -> bool: return _tour.est_perce(), 100.0)
	_verifier(perce >= 0.0, "il ouvre la tour en %.0f s (coups : %s, il est en %s)" % [perce, _tour.etat(), _tour.pan.to_local(_elephant.global_position).snappedf(0.1)])
	_verifier(_personnage.obtenir_pv() == vie, "le héros, dans la salle, n'a rien")
	await _images(300)
	_verifier(not _tour.batiment.porte(_elephant.global_position), "trop gros, il reste dehors")
	_elephant.free()
	_tour.reparer()
	_mettre_a_l_abri()
	await _images(5)


func _tester_l_infernal_et_la_tour() -> void:
	print("-- Un infernal, la vague le prévoit --")
	await _une_vague_de([{"tombe": "infernal", "par": "gauche", "ouvre_la_tour": true}], {}, true)
	await _attendre(func() -> bool: return not _infernaux().is_empty(), 5.0)
	var lui: CharacterBody3D = _infernaux()[0]
	var perce := await _attendre(func() -> bool: return _tour.est_perce(), 120.0)
	_verifier(perce >= 0.0 and _murs_intacts(), "il passe la porte du château, puis ouvre la tour en %.0f s" % perce)
	_verifier(_dit("s'en prend à Mur_Tour (prévu)") and _siege._titre.text.contains("la grande tour"), "« %s »" % _siege._titre.text)
	var pv: int = _siege._cible.pv
	var au_plus_pres := [INF]
	var suivre := func() -> void:
		if is_instance_valid(lui):
			au_plus_pres[0] = minf(au_plus_pres[0], lui.global_position.distance_to(_tour.milieu(1)))
	physics_frame.connect(suivre)
	var touche := await _attendre(func() -> bool: return _siege._cible.pv < pv, 40.0)
	physics_frame.disconnect(suivre)
	_verifier(touche >= 0.0 and au_plus_pres[0] < 1.8, "il entre par le trou et frappe le coffre, %.0f s plus tard" % touche)
	_siege.commande(["stop"])
	_tour.reparer()
