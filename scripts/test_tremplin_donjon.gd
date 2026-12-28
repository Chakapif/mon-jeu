extends "res://scripts/test_donjon_ouvert.gd"
## Le tremplin du toit du donjon monte trois fois plus haut (carte d'essai).
##   godot --headless --path . -s res://scripts/test_tremplin_donjon.gd
## Code de sortie 1 si un test échoue. Les outils sont ceux du test du donjon.
## Affiche aussi où l'on peut se poser depuis là-haut, îles et boss compris.

const HAUTEUR := 36.0

var _vol: Node3D
var _tremplin: Node3D
var _iles: Node3D


func _lancer() -> void:
	print("\n-- Carte de jeu : inchangée --")
	await _ouvrir("jeu")
	_verifier(Catalogue.reglage("tremplin_donjon_hauteur_m") == 12.0 and _donjon.get_node_or_null("DonjonOuvert") == null,
		"le réglage y reste à 12 m, et le donjon n'est pas ouvert")

	await _ouvrir("essai")
	_verifier(current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"], "carte d'essai chargée")
	_calmer()
	Engine.physics_ticks_per_second = 240  # quatre fois plus vite, mêmes pas de 1/60 s
	Engine.time_scale = 4.0
	_vol = _joueur.get_node("VolPlane")
	_tremplin = _donjon.get_node("DonjonOuvert/Haut/Tremplin")
	_iles = current_scene.get_node("Essais/IlesVolantes")
	await _tester_hauteur()
	await _tester_montee()
	await _ou_l_on_se_pose()
	_finir()


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


# Dans l'anneau, au cap donné ; « avancer » tenu une fois en l'air.
func _sauter(cap: float, avancer: bool) -> void:
	_vol.arreter()
	Input.action_release("avancer")
	_poser(_donjon.to_global(Vector3(-1.5, 13.4, 4.8)))
	await _images(5)
	_poser(_tremplin.global_position + Vector3.UP * 0.2)
	_joueur.cap = cap
	for i in 60:
		await physics_frame
		if _vol.actif():
			break
	if avancer:
		Input.action_press("avancer")


func _monter() -> float:
	var depart := _joueur.global_position.y
	while _vol.etat == _vol.Etat.MONTEE:
		await physics_frame
	return _joueur.global_position.y - depart


func _tester_hauteur() -> void:
	print("\n-- Hauteur --")
	var propres: Dictionary = _tremplin.reglages_propres
	_tremplin.reglages_propres = {}
	await _sauter(PI, false)
	var avant := await _monter()
	_tremplin.reglages_propres = propres
	await _sauter(PI, false)
	var apres := await _monter()
	_verifier(absf(avant - 12.0) < 1.0 and absf(apres - HAUTEUR) < 1.5,
		"saut de %.1f m avant, %.1f m maintenant (%.1f fois), soit %.1f m au-dessus de la cour" % [
		avant, apres, apres / avant, _joueur.global_position.y])
	_verifier(Catalogue.lister_differences().any(func(d: Dictionary) -> bool: return d["cle"] == "tremplin_donjon_hauteur_m"),
		"F1 a sa case pour revenir à 12 m")
	var autres := current_scene.find_children("*", "Area3D", true, false).filter(func(n: Node) -> bool:
		return "reglages_propres" in n and n != _tremplin)
	var hauteurs := autres.map(func(n: Node) -> float:
		return n.reglages_propres.get("hauteur_saut", _vol._communs["hauteur_saut"]))
	hauteurs.sort()
	_verifier(hauteurs.count(36.0) == 1 and hauteurs.count(12.0) == hauteurs.size() - 1,
		"les autres tremplins gardent leur hauteur %s" % [hauteurs])


## Dans toutes les directions, rien ne le touche ; la voile s'ouvre en haut ; la
## caméra le garde à l'image.
func _tester_montee() -> void:
	print("\n-- Montée --")
	var chocs: Array[String] = []
	var voiles := 0
	var perdu := 0
	var loin := 0.0
	var pres := INF
	var camera: Camera3D = _bras.get_node("Camera3D")
	for pas in 9:
		await _sauter(TAU * pas / 8.0, pas < 8)  # le neuvième, sans touche
		while _vol.etat == _vol.Etat.MONTEE:
			await physics_frame
			await process_frame
			if _joueur.get_slide_collision_count() > 0 and _joueur.velocity.y < 35.0:
				chocs.append("cap %d° à %.1f m" % [pas * 45, _joueur.global_position.y])
			var tete := _joueur.global_position + Vector3.UP * 0.85
			loin = maxf(loin, camera.global_position.distance_to(tete))
			pres = minf(pres, camera.global_position.distance_to(tete))
			perdu += 0 if camera.is_position_in_frustum(tete) else 1
		voiles += 1 if _vol.etat == _vol.Etat.PLANE and _vol._voile.visible else 0
	_verifier(chocs.is_empty(), "neuf montées : ni toit, ni mur, ni île touchés %s" % [chocs])
	_verifier(voiles == 9, "la voile s'ouvre en haut, neuf fois sur neuf")
	_verifier(perdu == 0 and loin < 13.0, "la caméra suit : entre %.1f et %.1f m du héros, jamais hors de l'image" % [pres, loin])


## Seuls les bords de la carte sont vérifiés ; le reste est une mesure.
func _ou_l_on_se_pose() -> void:
	print("\n-- Où l'on se pose --")
	for pas in 16:
		var cap := TAU * pas / 16.0
		await _sauter(cap, true)
		await _planer(func() -> float: return cap)
		var fin := _joueur.global_position
		var gagne := 0.0
		Input.action_press("avancer")
		for i in 300:
			var vers := _donjon.global_position - _joueur.global_position
			_joueur.cap = atan2(vers.x, vers.z)
			await physics_frame
			gagne = maxf(gagne, ((_joueur.global_position - fin) * Vector3(1, 0, 1)).length())
		Input.action_release("avancer")
		# En haut d'une tour du dôme, les créneaux l'arrêtent : on en part par
		# l'escalier ou en sautant, voir test_tour_du_dome.gd.
		if get_nodes_in_group("batiments_ouverts").any(func(b: Node) -> bool: return b.porte(fin)):
			_verifier(gagne > 1.5, "cap %.0f° : posé en haut d'une tour du dôme, en %s ; il y marche (%.1f m)" % [
				rad_to_deg(cap), fin.snappedf(0.1), gagne])
			continue
		_verifier(absf(fin.x) < 245.0 and absf(fin.z) < 245.0 and gagne > 10.0,
			"cap %.0f° : dans la carte, posé en %s à %.0f m ; il en repart à pied" % [
			rad_to_deg(cap), fin.snappedf(0.1), _loin(fin)])
	# Les îles sorties du lac, leur escalier fermé par la foudre.
	var evenement := current_scene.get_node("Essais/EvenementManche")
	evenement.process_mode = Node.PROCESS_MODE_INHERIT
	evenement.set_process(false)
	_iles.faire_surgir()
	while not _iles.presentes:
		await physics_frame
	evenement._presenter("iles", true)
	evenement._fermer_le_chemin()
	await _images(10)
	for i in _iles.positions.size():
		var but: Vector3 = _iles.to_global(_iles.centre(i))
		await _viser(but)
		await _images(600)  # assez pour que l'escalier le ramène, s'il doit le faire
		var fin := _joueur.global_position
		print("MESURE île %d (%.0f m de haut, à %.0f m), escalier fermé : %s en %s" % [
			i + 1, but.y, _loin(but), "POSÉ DESSUS" if _iles.porte(fin) else "pas atteinte, posé", fin.snappedf(0.1)])
	for boss in current_scene.get_node("Essais").get_children().filter(func(n: Node) -> bool: return "boss" in String(n.name).to_lower()):
		var but: Vector3 = boss.global_position
		await _viser(but)
		print("MESURE %s en %s, à %.0f m : posé à %.0f m de lui" % [boss.name, but.snappedf(0.1), _loin(but),
			((_joueur.global_position - but) * Vector3(1, 0, 1)).length()])


func _loin(point: Vector3) -> float:
	return ((point - _tremplin.global_position) * Vector3(1, 0, 1)).length()


# Vole droit vers [param but], et ferme la voile au-dessus, comme avec Espace.
func _viser(but: Vector3) -> void:
	var vers := func() -> float:
		var ecart := but - _joueur.global_position
		return atan2(ecart.x, ecart.z)
	await _sauter(vers.call(), true)
	await _planer(vers, but)


func _planer(cap: Callable, but := Vector3.INF) -> void:
	for i in 2400:
		_joueur.cap = cap.call()
		await physics_frame
		if not _vol.actif():
			break
		if _vol.etat == _vol.Etat.PLANE and ((_joueur.global_position - but) * Vector3(1, 0, 1)).length() < 3.0:
			_vol.arreter()
	Input.action_release("avancer")
	for i in 300:
		await physics_frame
		if _joueur.is_on_floor():
			break
