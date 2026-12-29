extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_gestes_lointains.gd — Loin ou hors de l'image, les gestes avancent moins souvent
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gestes_lointains.gd
## Chaque squelette a un jumeau que le système ne connaît pas : au même instant, les deux
## doivent en être au même point du même geste. Et un coup ou une mort ne perd rien.

const Gestes := preload("res://scripts/gestes_lointains.gd")
const PAR_IMAGE := 1.0 / 60.0

var _systeme: Node
var _camera: Camera3D


func _lancer() -> void:
	OS.add_logger(_oreille)
	for carte: String in ["jeu", "jeanzantest"]:
		await _charger(carte)
		_verifier(not current_scene.has_node("GestesLointains"), "%s : le système n'y est pas" % Cartes.CARTES[carte]["nom"])
	await _charger("essai")
	_systeme = current_scene.get_node_or_null("GestesLointains")
	_verifier(_systeme != null, "carte d'essai : il est là")
	if _systeme != null:
		_joueur.global_position = PLAINE
		_camera = Camera3D.new()
		current_scene.add_child(_camera)
		_camera.look_at_from_position(PLAINE + Vector3.UP * 2.0, PLAINE + Vector3(0.0, 2.0, 10.0))
		_camera.make_current()
		await _les_cadences()
		await _le_retour()
		await _l_ombre()
		await _un_coup()
		await _une_mort()
		await _la_carte_entiere()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _charger(carte: String) -> void:
	_donnees = root.get_node("Joueur")
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(1.0)
	_joueur = current_scene.get_node("Player")
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED


# Un squelette et son jumeau, au même endroit. Ils ne décident de rien : le test choisit leurs gestes.
func _jumeaux(ecart: Vector3) -> Array:
	var deux := []
	for i in 2:
		var e: CharacterBody3D = ENNEMI.instantiate()
		e.id_pnj = "squelette_guerrier"
		e.set_meta("poste_bulle", true)
		e.position = PLAINE + ecart
		current_scene.add_child(e)
		e.set_physics_process(false)
		e.lecteur.active = true
		deux.append(e)
	var temoin: Node = deux[1]
	temoin.remove_from_group("pnj")  # le système ne le verra pas
	await _images(roundi(Gestes.RECENSER * 60.0) + 2)
	_verifier(deux[0].lecteur.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		and temoin.lecteur.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "suivi, et son jumeau non")
	return deux


func _suivi(qui: Node) -> Object:
	return _systeme._suivis.filter(func(s: Object) -> bool: return s.qui == qui)[0]


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _jouer(deux: Array, geste: String) -> void:
	for e: Node in deux:
		e.lecteur.stop()
		e.lecteur.speed_scale = 1.0
		e.lecteur.play(e.bibliotheque_animations + "/" + geste)


# En secondes ; négatif s'il est en avance sur son jumeau.
func _retard(deux: Array) -> float:
	var long: float = deux[1].lecteur.current_animation_length
	return wrapf(deux[1].lecteur.current_animation_position - deux[0].lecteur.current_animation_position, -long * 0.5, long * 0.5)


# Combien de poses en [param images] images, le plus grand retard et la plus grande avance.
func _suivre(deux: Array, images: int) -> Array:
	var poses := 0
	var pire := 0.0
	var avance := 0.0
	var avant: float = deux[0].lecteur.current_animation_position
	for i in images:
		await process_frame
		var ici: float = deux[0].lecteur.current_animation_position
		poses += int(ici != avant)
		avant = ici
		pire = maxf(pire, _retard(deux))
		avance = maxf(avance, -_retard(deux))
	return [poses, pire, avance]


func _les_cadences() -> void:
	print("\n-- Loin de la caméra --")
	for cas: Array in [[8.0, 60, "à chaque image"], [20.0, 30, "30 fois par seconde"], [40.0, 15, "15 fois"], [80.0, 10, "10 fois"]]:
		var deux := await _jumeaux(Vector3(0.0, 0.0, cas[0]))
		for e: Node3D in deux:  # les distances sont celles d'un personnage de deux mètres
			e.global_position = PLAINE + Vector3(0.0, 0.0, cas[0]) * _suivi(deux[0]).hauteur / Gestes.TAILLE
		_jouer(deux, deux[0].anim_poursuite)
		var vu := await _suivre(deux, 60)
		_verifier(absi(vu[0] - cas[1]) <= 1, "à %d m, il bouge %s (%d)" % [cas[0], cas[2], vu[0]])
		_verifier(vu[1] <= 1.0 / cas[1] + PAR_IMAGE + 0.01 and vu[2] < 0.001,
			"jamais plus d'une pose de retard (%.0f ms), jamais d'avance (%.1f ms)" % [vu[1] * 1000.0, vu[2] * 1000.0])
		_joueur.get_node("Ciblage").choisir(deux[0])
		vu = await _suivre(deux, 30)
		_verifier(vu[0] >= 29, "choisi comme cible, il bouge à chaque image (%d sur 30)" % vu[0])
		_joueur.get_node("Ciblage").choisir(null)
		for e: Node in deux:
			e.free()


# Derrière la caméra, il attend. Dès l'image où il est de nouveau visible, il a la pose de son jumeau.
func _le_retour() -> void:
	print("\n-- Hors de l'image, puis de retour --")
	var deux := await _jumeaux(Vector3(0.0, 0.0, -25.0))
	_jouer(deux, deux[0].anim_poursuite)
	var vu := await _suivre(deux, 50)
	_verifier(vu[0] <= 1, "derrière la caméra, il ne bouge pas (%d)" % vu[0])
	_camera.rotate_y(PI)
	await process_frame
	await process_frame
	_verifier(absf(_retard(deux)) <= 1.0 / 30.0 + PAR_IMAGE, "la caméra se retourne : déjà dans la bonne pose (%.0f ms d'écart)" % (_retard(deux) * 1000.0))
	var os: Array = deux.map(func(e: Node) -> Skeleton3D: return e.modele_racine.find_children("*", "Skeleton3D", true, false)[0])
	await _attendre_la_meme_image(deux)
	var ecart := 0.0
	for i in os[0].get_bone_count():
		ecart = maxf(ecart, os[0].get_bone_pose_rotation(i).angle_to(os[1].get_bone_pose_rotation(i)))
	_verifier(ecart < 0.35, "ses os aussi (%.2f radian au plus)" % ecart)
	_camera.rotate_y(PI)
	for e: Node in deux:
		e.free()


# Un géant hors de l'image, dont l'ombre y tombe : elle bouge encore.
func _l_ombre() -> void:
	print("\n-- Hors de l'image, son ombre dedans --")
	_verifier(_systeme._ombre.length() > 0.5, "le soleil fait de l'ombre (%.1f m par mètre de haut)" % _systeme._ombre.length())
	var a_plat: Vector3 = _systeme._ombre * Vector3(1.0, 0.0, 1.0)
	var haut := 18.0 / a_plat.length()
	var pointe := PLAINE + Vector3(0.0, 0.0, 25.0)
	var deux := await _jumeaux(Vector3(0.0, 0.0, 25.0) - a_plat * haut)
	var suivi := _suivi(deux[0])
	_verifier(suivi.hauteur > 1.5 and suivi.hauteur < 3.5, "un squelette mesure %.1f m" % suivi.hauteur)
	# De côté : l'image va de 8 m avant la pointe de l'ombre à 8 m après, son maître est à 18 m.
	var place := _camera.transform
	var angle := _camera.fov
	_camera.fov = 20.0
	_camera.look_at_from_position(pointe + a_plat.normalized().cross(Vector3.UP) * 25.0 + Vector3.UP, pointe + Vector3.UP)
	_jouer(deux, deux[0].anim_poursuite)
	var vu := await _suivre(deux, 60)
	_verifier(vu[0] <= 1, "sa petite ombre reste dehors : il attend (%d)" % vu[0])
	suivi.hauteur = haut
	vu = await _suivre(deux, 60)
	_verifier(vu[0] >= 14, "grand de %.0f m, son ombre est dans l'image : il bouge (%d)" % [haut, vu[0]])
	_camera.fov = angle
	_camera.transform = place
	for e: Node in deux:
		e.free()


func _attendre_la_meme_image(deux: Array) -> void:
	for i in 10:
		await process_frame
		if absf(_retard(deux)) < 0.02:
			return


# Un coup de loin, même hors de l'image : il finit à la même image que celui du jumeau.
func _un_coup() -> void:
	print("\n-- Un coup --")
	for ou: Vector3 in [Vector3(0.0, 0.0, 40.0), Vector3(0.0, 0.0, -40.0)]:
		var deux := await _jumeaux(ou)
		_jouer(deux, deux[0].anim_poursuite)
		await _images(20)
		_jouer(deux, deux[0].anim_attaque)
		var fins := [-1, -1]
		for i in 240:
			await process_frame
			for j in 2:
				if fins[j] < 0 and not deux[j].lecteur.is_playing():
					fins[j] = i
		_verifier(fins[0] > 0 and absi(fins[0] - fins[1]) <= 1, "à 40 m%s : fini à l'image %d, son jumeau %d" % [
			"" if ou.z > 0.0 else ", hors de l'image", fins[0], fins[1]])
		for e: Node in deux:
			e.free()


func _une_mort() -> void:
	print("\n-- Il disparaît --")
	var deux := await _jumeaux(Vector3(0.0, 0.0, 20.0))
	for e: Node in deux:
		e.free()
	await _images(40)
	_verifier(_systeme._suivis.all(func(s: Object) -> bool: return is_instance_valid(s.lecteur)), "oublié, sans erreur")


# Sur la vraie carte, combien de poses de moins.
func _la_carte_entiere() -> void:
	print("\n-- Toute la carte --")
	_joueur.get_node("CameraPivot").find_children("*", "Camera3D", true, false)[0].make_current()
	await _images(40)
	var suivis: Array = _systeme._suivis.filter(func(s: Object) -> bool: return s.lecteur.active and s.lecteur.is_playing())
	var poses := 0
	var places := suivis.map(func(s: Object) -> float: return s.lecteur.current_animation_position)
	for i in 60:
		await process_frame
		for j in suivis.size():
			if is_instance_valid(suivis[j].lecteur) and suivis[j].lecteur.current_animation_position != places[j]:
				places[j] = suivis[j].lecteur.current_animation_position
				poses += 1
	_verifier(suivis.size() > 0 and poses < suivis.size() * 60, "%d personnages animés : %d poses par image au lieu de %d" % [
		suivis.size(), roundi(poses / 60.0), suivis.size()])
