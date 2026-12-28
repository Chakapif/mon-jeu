extends "res://scripts/test_donjon_ouvert.gd"
## Le tremplin du toit du donjon monte trois fois plus haut (carte d'essai).
##   godot --headless --path . -s res://scripts/test_tremplin_donjon.gd
## Code de sortie 1 si un test échoue. Les outils sont ceux du test du donjon.
## Vérifie aussi que la foudre des îles ramène qui s'y pose depuis là-haut.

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
	await _tester_iles_fermees()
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
		_verifier(absf(fin.x) < 245.0 and absf(fin.z) < 245.0 and gagne > 10.0,
			"cap %.0f° : dans la carte, posé en %s à %.0f m ; il en repart à pied" % [
			rad_to_deg(cap), fin.snappedf(0.1), _loin(fin)])


## La foudre ferme l'escalier des îles : par les airs non plus, on n'y va pas. Il est
## ramené près du tremplin, sans dégât, et sait pourquoi. Ouvertes, on s'y pose.
func _tester_iles_fermees() -> void:
	print("\n-- Îles fermées par la foudre --")
	var evenement := current_scene.get_node("Essais/EvenementManche")
	evenement.process_mode = Node.PROCESS_MODE_INHERIT
	evenement.set_process(false)
	_iles.faire_surgir()
	while not _iles.presentes:
		await physics_frame
	evenement._presenter("iles", true)
	evenement._fermer_le_chemin()
	await _images(10)
	_ouvrir_le_journal()
	var personnage: Object = root.get_node("Joueur").personnage
	personnage.restaurer_tout()
	personnage.invulnerable = false
	var ramene := [0, 0]  # combien de fois, et sa vie à ce moment-là
	var perdue := 0
	_vol.repousse.connect(func() -> void:
		ramene[0] += 1
		ramene[1] = personnage.obtenir_pv())
	var atteintes: Array[int] = []
	var restees: Array[int] = []
	var retours := []
	for i in _iles.positions.size():
		var avant: int = ramene[0]
		personnage.restaurer_tout()
		await _viser(_iles.to_global(_iles.centre(i)))
		await _images(3)
		if ramene[0] > avant:
			atteintes.append(i + 1)
			retours.append(_donjon.to_local(_joueur.global_position))
		await _images(300)
		if ramene[0] > avant:
			perdue += maxi(ramene[1] - personnage.obtenir_pv(), 0)
		if _iles.porte(_joueur.global_position) or _vol.actif():
			restees.append(i + 1)
	_verifier(not atteintes.is_empty() and restees.is_empty(),
		"les sept îles visées : posé sur %s, ramené à chaque fois (reste sur %s)" % [atteintes, restees])
	_verifier(retours.all(func(p: Vector3) -> bool: return absf(p.y - 13.25) < 0.6 and Vector2(p.x, p.z).length() < 7.5
		and Vector2(p.x - 0.8, p.z - 1.0).length() > 1.5),
		"ramené sur le toit du donjon, hors de l'anneau %s" % [retours.map(func(p: Vector3) -> Vector3: return p.snappedf(0.1))])
	_verifier(personnage.est_vivant() and perdue == 0, "la foudre ne lui prend aucune vie")
	var ecrites := _lignes("vol").filter(func(l: String) -> bool: return l.contains("îles fermées par la foudre : posé en"))
	_verifier(ecrites.size() == ramene[0] and ramene[0] > 0, "le fichier de partie le note : « %s »" % (ecrites[-1] if not ecrites.is_empty() else ""))
	if atteintes.is_empty():
		return

	# Il tient toujours « avancer », face au tremplin : pas de boucle.
	var ile: Vector3 = _iles.to_global(_iles.centre(atteintes[-1] - 1))
	await _viser(ile)
	await _images(3)
	var etiquette: Label = _joueur.get_node("Ciblage")._cadre.etiquette_message
	_verifier(etiquette.visible and etiquette.text.contains("La foudre protège les îles"), "le héros sait pourquoi : « %s »" % etiquette.text)
	var vers: Vector3 = _tremplin.global_position - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	Input.action_press("avancer")
	var relance := false
	for i in 80:
		await physics_frame
		relance = relance or _vol.actif()
	Input.action_release("avancer")
	_verifier(not relance, "ramené en courant vers l'anneau, il n'est pas relancé aussitôt")
	await _images(60)
	_poser(_donjon.to_global(Vector3(-1.5, 13.4, 4.8)))
	await _images(20)
	await _sauter(PI, false)
	_verifier(_vol.actif(), "un peu plus tard, le tremplin marche de nouveau")

	# Posé en vol sur l'escalier : il redescend à pied devant la barrière.
	await _images(5)
	var bas: Vector3 = _iles.to_global(_iles.trajets[0][0])
	var haut: Vector3 = _iles.to_global(_iles.trajets[0][2])
	var compte: int = ramene[0]
	_joueur.global_position = bas.lerp(haut, 0.6) + Vector3.UP * 2.0
	_vol.arreter()
	await _images(900)
	_verifier(ramene[0] == compte + 1 and not _iles.porte(_joueur.global_position) and not evenement._barriere.derriere(_joueur),
		"posé sur l'escalier : il redescend devant la barrière, et le message le dit (en %s)" % _joueur.global_position.snappedf(0.1))

	# Déjà là-haut quand la foudre ferme : il y reste, même s'il vole d'une île à l'autre.
	compte = ramene[0]
	_vol.arreter()
	_poser(_iles.to_global(_iles.centre(0)) + Vector3.UP * 0.3)
	await _images(20)
	_vol.decoller()
	while _vol.etat == _vol.Etat.MONTEE:
		await physics_frame
	_vol.arreter()
	while not _joueur.is_on_floor():
		await physics_frame
	await _images(10)
	_verifier(ramene[0] == compte and _iles.porte(_joueur.global_position), "parti d'une île, il y retombe : la foudre le laisse")

	evenement._ouvrir_le_chemin(true)
	await _images(5)
	await _viser(ile)
	await _images(3)
	await _images(120)
	_verifier(ramene[0] == compte and _iles.porte(_joueur.global_position), "Cethiel vaincu, la foudre s'ouvre : il se pose sur l'île")
	personnage.invulnerable = true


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
