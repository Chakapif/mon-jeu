extends "res://scripts/test_donjon_ouvert.gd"
## Le tremplin du toit du donjon monte trois fois plus haut (carte d'essai).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tremplin_donjon.gd
## Code de sortie 1 si un test échoue. Les outils sont ceux du test du donjon.
## Vérifie aussi que la foudre des îles tue qui s'y pose en volant depuis là-haut, même en
## plongeant ou en rebondissant, et que l'orage le prévient bien avant.

const HAUTEUR := 36.0

var _vol: Node3D
var _tremplin: Node3D
var _iles: Node3D
var _evenement: Node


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
		# En haut d'une tour du dôme, les créneaux l'arrêtent : on en part par
		# l'escalier ou en sautant, voir test_tour_du_dome.gd.
		if get_nodes_in_group("batiments_ouverts").any(func(b: Node) -> bool: return b.porte(fin)):
			_verifier(gagne > 1.5, "cap %.0f° : posé en haut d'une tour du dôme, en %s ; il y marche (%.1f m)" % [
				rad_to_deg(cap), fin.snappedf(0.1), gagne])
			continue
		_verifier(absf(fin.x) < 245.0 and absf(fin.z) < 245.0 and gagne > 10.0,
			"cap %.0f° : dans la carte, posé en %s à %.0f m ; il en repart à pied" % [
			rad_to_deg(cap), fin.snappedf(0.1), _loin(fin)])


## La foudre ferme les îles : venir s'y poser en volant tue, sans un mot. Et
## seulement cela : ni à pied, ni emmené là, ni déjà là-haut, ni une fois ouvertes.
func _tester_iles_fermees() -> void:
	print("\n-- Îles fermées par la foudre --")
	_evenement = current_scene.get_node("Essais/EvenementManche")
	_evenement.process_mode = Node.PROCESS_MODE_INHERIT
	_evenement.set_process(false)
	_iles.faire_surgir()
	while not _iles.presentes:
		await physics_frame
	_evenement._presenter("iles", true)
	_evenement._fermer_le_chemin()
	await _images(10)
	_ouvrir_le_journal()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # mourir ici n'efface pas la partie
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var personnage: Object = root.get_node("Joueur").personnage

	# Avec /immortel, la foudre tombe et il vit.
	personnage.invulnerable = false
	personnage.immortel = true
	var atteintes: Array[int] = []
	var frappees: Array[int] = []
	for i in _iles.positions.size():
		var avant := _foudres().size()
		personnage.restaurer_tout()
		await _viser(_iles.to_global(_iles.centre(i)))
		await _images(5)
		if _iles.pose_dessus(_joueur.global_position):
			atteintes.append(i + 1)
		if _foudres().size() > avant:
			frappees.append(i + 1)
	_verifier(not atteintes.is_empty() and atteintes == frappees, "les sept îles visées depuis le grand tremplin : posé sur %s, foudroyé sur %s" % [atteintes, frappees])
	_verifier(personnage.est_vivant() and _foudres().all(func(l: String) -> bool: return l.contains("protégé : foudroyé")),
		"avec /immortel, il survit à la foudre (vie : %d)" % personnage.obtenir_pv())
	if atteintes.is_empty():
		return
	var ile: Vector3 = _iles.to_global(_iles.centre(atteintes[-1] - 1))

	await _tester_le_plongeon(ile)
	await _tester_l_orage(ile)

	personnage.immortel = false
	await _vivant("il vole ailleurs, îles fermées", func() -> void:
		await _sauter(PI, true)
		await _planer(func() -> float: return PI))
	var bas: Vector3 = _iles.to_global(_iles.trajets[0][0])
	var haut: Vector3 = _iles.to_global(_iles.trajets[0][2])
	var marche := bas.lerp(haut, 0.6)
	# La voile se ferme 3 m avant le but, et l'escalier n'a que 2 m de chaque côté : viser au-delà.
	var au_dela := marche + ((marche - _tremplin.global_position) * Vector3(1, 0, 1)).normalized() * 1.5
	await _vivant("posé en volant sur l'escalier", func() -> void:
		await _viser(au_dela)
		print("MESURE escalier visé en %s : posé en %s" % [marche.snappedf(0.1), _joueur.global_position.snappedf(0.1)])
		await _images(900))
	_verifier(not _iles.porte(_joueur.global_position) and not _evenement._barriere.derriere(_joueur), "l'escalier le fait redescendre devant la barrière (en %s)" % _joueur.global_position.snappedf(0.1))
	await _vivant("retombé sur l'île sans avoir volé, comme projeté par un ennemi", func() -> void:
		_poser(ile + Vector3.UP * 6.0)
		await _toucher_le_sol())
	_verifier(_iles.pose_dessus(_joueur.global_position), "il est bien sur l'île")
	await _vivant("déjà là-haut, il vole et s'y repose", func() -> void:
		_vol.decoller()
		while _vol.etat == _vol.Etat.MONTEE:
			await physics_frame
		_vol.arreter()
		await _toucher_le_sol())
	_verifier(_iles.pose_dessus(_joueur.global_position), "il est bien sur l'île")
	await _vivant("emmené là en plein vol, comme par « Y aller »", func() -> void:
		await _sauter(PI, false)
		await _images(5)
		_poser(ile + Vector3.UP * 0.5)
		await _toucher_le_sol())
	_verifier(_iles.pose_dessus(_joueur.global_position), "il est bien sur l'île")
	await _vivant("parti en vol plané, puis venu à la longue-vue de MJ", func() -> void:
		await _sauter(PI, false)
		await _images(5)
		var mj: Node = _joueur.get_node("VolMJ")
		mj.allumer()
		_joueur.global_position = ile + Vector3.UP * 3.0
		await _images(10)
		mj.eteindre()
		await _toucher_le_sol())
	_verifier(_iles.pose_dessus(_joueur.global_position), "il est bien sur l'île")
	_verifier(not _iles.pose_dessus(ile + Vector3.DOWN * 5.0) and not _iles.porte(ile + Vector3.DOWN * 5.0), "sous une île, sur une berge, la foudre ne compte pas")

	_evenement._ouvrir_le_chemin(true)
	await _vivant("la foudre se ferme pendant qu'il vole", func() -> void:
		await _sauter(PI, false)
		_evenement._fermer_le_chemin()
		await _continuer_vers(ile))
	_verifier(_iles.pose_dessus(_joueur.global_position), "il est bien sur l'île")
	_evenement._ouvrir_le_chemin(true)
	await _vivant("Cethiel vaincue, la foudre s'ouvre", func() -> void: await _viser(ile))
	_verifier(_iles.pose_dessus(_joueur.global_position), "il est bien sur l'île")

	# En dernier : la mort recharge la carte, plus aucun nœud d'ici ne sert ensuite.
	_evenement._fermer_le_chemin()
	await _images(10)
	personnage.restaurer_tout()
	_vider_le_message()
	var combat: Node = load("res://scripts/debug_combat.gd").new()
	root.add_child(combat)
	root.get_node("Debug")._modules["combat"] = combat
	var combat_ecrit: String = combat.chemin
	await _viser(ile)
	await _images(5)
	_verifier(not personnage.est_vivant() and _retour().en_cours(), "sans protection : il meurt, la scène de la mort commence, comme pour une autre mort")
	_verifier(_message() == "", "aucun texte ne l'explique (« %s »)" % _message())
	_verifier(_foudres()[-1].contains("[vol] mort : foudroyé, posé en volant sur les îles fermées"), "le fichier de partie, si : « %s »" % _foudres()[-1])
	await _images(120)
	_verifier(_message() == "", "et toujours aucun texte deux secondes plus tard")
	root.get_node("Debug")._modules.erase("combat")
	combat.free()  # il finit d'écrire
	var coups := Array(FileAccess.get_file_as_string(combat_ecrit).split("\n", false)).filter(
		func(ligne: String) -> bool: return ligne.contains("mortel"))
	DirAccess.remove_absolute(combat_ecrit)
	_verifier(coups.size() == 1 and coups[0].contains("iles_fermees") and coups[0].contains("foudre"), "le journal de combat dit ce qui l'a tué : %s" % [coups])
	await _revenir_a_la_vie()


# Les gestes de plongeon.gd sur le vol : il l'arrête, le tient, emmène le héros, puis le lui rend.
func _plonger_sur(but: Vector3) -> void:
	await _sauter(PI, true)
	while _vol.etat != _vol.Etat.PLANE:
		await physics_frame
	_vol.arreter("plongeon")
	_vol.set_physics_process(false)
	_joueur.set_physics_process(false)
	Input.action_release("avancer")
	for i in 600:
		_joueur.global_position = _joueur.global_position.move_toward(but, 0.9)  # 54 m/s
		await physics_frame
		if _joueur.global_position.distance_to(but) < 0.05:
			break


func _tester_le_plongeon(ile: Vector3) -> void:
	var avant := _foudres().size()
	await _plonger_sur(ile + Vector3.UP * 0.1)
	_vol.set_physics_process(true)
	_joueur.set_physics_process(true)
	await _toucher_le_sol()
	await _images(5)
	_verifier(_foudres().size() == avant + 1, "un plongeon sur une île fermée : foudroyé une fois (%d)" % (_foudres().size() - avant))
	avant = _foudres().size()
	await _plonger_sur(ile + Vector3.UP * 0.1)
	_vol.set_physics_process(true)
	_joueur.set_physics_process(true)
	_vol.decoller({"hauteur_saut": 6.0}, false, "rebond")
	_verifier(_foudres().size() == avant + 1, "il plonge et rebondit aussitôt : foudroyé quand même (%d)" % (_foudres().size() - avant))
	_vol.arreter()
	await _toucher_le_sol()


# Il doit comprendre avant de se poser : l'orage redouble quand il approche.
func _tester_l_orage(ile: Vector3) -> void:
	var orage: Node3D = _iles.get_node("Orage")
	await _images(300)
	_verifier(orage.visible and not orage.averti and orage._densite == 1.0, "îles fermées : l'orage est levé, calme tant que personne n'arrive")
	var vers := func() -> float: return atan2(ile.x - _joueur.global_position.x, ile.z - _joueur.global_position.z)
	await _sauter(vers.call(), true)
	var prevenu := 0
	var tombes := 0
	var trop_pres := 0
	for i in 2400:
		_joueur.cap = vers.call()
		var avant: int = orage.tombes
		await physics_frame
		if orage.averti:
			prevenu += 1
		if orage.tombes > avant:
			tombes += 1 if orage.averti else 0
			trop_pres += int(orage.dernier.distance_to(_joueur.global_position) < 8.0)
		if not _vol.actif():
			break
		if _vol.etat == _vol.Etat.PLANE and ((_joueur.global_position - ile) * Vector3(1, 0, 1)).length() < 3.0:
			_vol.arreter()
	Input.action_release("avancer")
	print("MESURE orage : prévenu %.1f s avant la fin du vol, %d éclairs" % [prevenu / 60.0, tombes])
	_verifier(prevenu > 150 and tombes >= 3, "il est prévenu %.1f s avant d'arriver, par %d éclairs" % [prevenu / 60.0, tombes])
	_verifier(trop_pres == 0, "aucun de ces éclairs ne tombe sur lui")
	await _toucher_le_sol()
	await _images(20)
	_verifier(not orage.averti, "posé, l'orage se calme")
	var dits := _lignes("iles").filter(func(l: String) -> bool: return l.contains("il vole vers les îles fermées"))
	_verifier(not dits.is_empty(), "le fichier de partie dit que l'orage l'a prévenu (%d fois)" % dits.size())
	_evenement._ouvrir_le_chemin(true)
	await _images(330)
	_verifier(not orage.visible, "îles rouvertes : l'orage s'est dissipé")
	_evenement._fermer_le_chemin()
	await _images(10)


# Pendant [param quoi], ni mort ni foudre.
func _vivant(texte: String, quoi: Callable) -> void:
	var personnage: Object = root.get_node("Joueur").personnage
	personnage.restaurer_tout()
	var avant := _foudres().size()
	await quoi.call()
	await _images(10)
	_verifier(personnage.est_vivant() and _foudres().size() == avant, "%s : il vit" % texte)


func _foudres() -> Array:
	return _lignes("vol").filter(func(ligne: String) -> bool: return ligne.contains("foudroyé"))


func _retour() -> Node:
	return get_first_node_in_group("retour_au_spawn")


func _revenir_a_la_vie() -> void:
	for i in 6000:
		await physics_frame
		var retour := _retour()  # absent pendant que la carte se recharge
		if retour != null and not retour.en_cours() and root.get_node("Joueur").personnage.est_vivant():
			break
	_verifier(root.get_node("Joueur").personnage.est_vivant(), "il revient à la vie, la partie continue")


func _message() -> String:
	var etiquette: Label = _joueur.get_node("Ciblage")._cadre.etiquette_message
	return etiquette.text if etiquette.visible else ""


func _vider_le_message() -> void:
	_joueur.get_node("Ciblage")._cadre.etiquette_message.visible = false


func _toucher_le_sol() -> void:
	for i in 600:
		await physics_frame
		if _joueur.is_on_floor() and i > 3:
			break


func _loin(point: Vector3) -> float:
	return ((point - _tremplin.global_position) * Vector3(1, 0, 1)).length()


# Vole droit vers [param but], et ferme la voile au-dessus, comme avec Espace.
func _viser(but: Vector3) -> void:
	var vers := func() -> float:
		var ecart := but - _joueur.global_position
		return atan2(ecart.x, ecart.z)
	await _sauter(vers.call(), true)
	await _planer(vers, but)


func _continuer_vers(but: Vector3) -> void:
	Input.action_press("avancer")
	await _planer(func() -> float: return atan2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z), but)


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
