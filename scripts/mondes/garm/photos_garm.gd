extends SceneTree
## =============================================================================
## photos_garm.gd — Garm dans sa ville : de profil avec le héros, puis par la caméra du joueur
## =============================================================================
##   godot --path . -s res://scripts/mondes/garm/photos_garm.gd [-- dossier=/tmp/garm]
## Écrit profil.jpg (le cadrage de la vue 2 de la maquette), combat.jpg (la caméra du héros, en
## plein combat), et les images par seconde : dans la vieille arène avec un Garm de 1,75 m (avant),
## puis dans sa ville à 17,5 m (après). Rien n'est joué pour de vrai : c'est une preuve à montrer.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Pilote := preload("res://scripts/mondes/garm/pilote_garm.gd")
const GarmScene := preload("res://scenes/mondes/garm.tscn")

var _dossier := ProjectSettings.globalize_path("res://photos_garm")
var _carte: Node
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var tout := true
	var avant := true
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("dossier="):
			_dossier = argument.trim_prefix("dossier=")
		elif argument == "combat":
			tout = false  # seulement la vue du joueur en combat
		elif argument == "sans_avant":
			avant = false  # la vieille arène est déjà mesurée
	DirAccess.make_dir_recursive_absolute(_dossier)
	seed(5)
	Catalogue.choisir_reglages("essai")
	for nom in ["vagues", "terminal", "gobelin_voleur", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	_carte = current_scene
	root.get_node("Sauvegarde").actif = false
	_heros = _carte.get_node("Player")
	_heros.get_node("StatsVitales").invincible = true
	for i in 40:
		await physics_frame
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	# Avant : la vieille arène, un Garm de 1,75 m.
	var passage := PassageMonde.de(_heros)
	if tout and avant:
		await _avant(passage)
	passage.partir(_heros, "cour_de_garm")
	await _arrive(passage, "cour_de_garm")
	var cour: Node3D = passage.monde
	var garm: Node3D = cour.combat.garm
	if tout:
		await _profil(cour, garm)
	# En plein combat, par la caméra du joueur.
	_heros.global_position = cour.to_global(Vector3(-8, 0.2, 14))
	var pilote := Pilote.new(_heros, cour, garm)
	var temps := 0.0
	while temps < 4.0:
		pilote.jouer(1.0 / 60.0)
		await physics_frame
		temps += 1.0 / 60.0
	await _photo("combat")
	print("IPS APRÈS (sa ville, Garm de 17,5 m, en combat) : ", await _images_par_seconde(pilote))
	Pilote.tout_relacher()
	print("[OK] photos finies")
	quit()


# Avant : la vieille arène, un Garm de 1,75 m.
func _avant(passage: Node) -> void:
	passage.partir(_heros, "arene_vide")
	await _arrive(passage, "arene_vide")
	var petit: Node3D = GarmScene.instantiate()
	petit.regles["garrot_m"] = 1.75
	passage.monde.add_child(petit)
	petit.global_position = passage.monde.to_global(Vector3(0, 0, -6))
	petit.get_node("Collision").disabled = true
	_heros.global_position = passage.monde.to_global(Vector3(0, 0.2, 6))
	print("IPS AVANT (vieille arène, Garm de 1,75 m) : ", await _images_par_seconde())
	passage.revenir(_heros)
	await _attendre_que(func() -> bool: return not passage.ailleurs() and not passage._en_route)


func _profil(cour: Node3D, garm: Node3D) -> void:
	garm.corps.tenir("debout")
	print("[OK] garrot ", garm.regles["garrot_m"], ", collier à ", garm.corps.collier() - garm.global_position)
	# De profil et de près : la caméra là où aucun fût ne passe devant son poitrail ni sa tête,
	# le héros entre elle et lui, à 12 m d'elle.
	var o := garm.global_position
	var avant: Vector3 = garm.avant()
	var vise: Vector3 = o + avant * 3.0 + Vector3.UP * 10.0
	var depuis := Vector3.INF
	for sens: float in [1.0, -1.0]:
		for degres: float in [0.0, 12.0, -12.0, 24.0, -24.0, 36.0]:
			var cote: Vector3 = avant.cross(Vector3.UP).rotated(Vector3.UP, deg_to_rad(degres)) * sens
			var ici := o + avant * 8.0 + cote * 32.0 + Vector3.UP * 3.0
			if depuis == Vector3.INF and _a_vue(cour, ici, [garm.os_du_corps("spine_05"), garm.os_du_corps("neck_02"), garm.os_du_corps("head")]):
				depuis = ici
	if depuis == Vector3.INF:
		print("[!] aucune place sans fût devant lui : vue de côté quand même")
		depuis = o + avant * 8.0 + avant.cross(Vector3.UP) * 32.0 + Vector3.UP * 3.0
	var vers_lui := Vector3(vise.x - depuis.x, 0.0, vise.z - depuis.z).normalized()
	_heros.global_position = Vector3(depuis.x, o.y + 0.2, depuis.z) + vers_lui * 14.0 + vers_lui.cross(Vector3.UP) * 2.5
	_heros.cap = atan2(vers_lui.x, vers_lui.z)
	for i in 30:
		await physics_frame
	var cam := Camera3D.new()
	cam.far = 700.0
	cam.environment = _heros.camera_rig.spring_arm.get_node("Camera3D").environment
	cour.add_child(cam)
	cam.fov = 62.0
	cam.look_at_from_position(depuis, vise)
	cam.make_current()
	await _photo("profil")
	cam.queue_free()
	_heros.camera_rig.spring_arm.get_node("Camera3D").make_current()


# Rien du décor (calque 1) entre [param depuis] et chacun des [param points].
func _a_vue(cour: Node3D, depuis: Vector3, points: Array) -> bool:
	var espace := cour.get_world_3d().direct_space_state
	for point: Vector3 in points:
		if not espace.intersect_ray(PhysicsRayQueryParameters3D.create(depuis, point, 1)).is_empty():
			return false
	return true


func _arrive(passage: Node, nom: String) -> void:
	await _attendre_que(func() -> bool: return passage.nom == nom and not passage._en_route)
	for i in 60:
		await process_frame


func _attendre_que(condition: Callable) -> void:
	for i in 1200:
		if condition.call():
			return
		await process_frame


# Trois secondes à compter les images.
func _images_par_seconde(pilote: RefCounted = null) -> float:
	var debut := Time.get_ticks_msec()
	var images := 0
	while Time.get_ticks_msec() - debut < 3000 or images < 3:
		if pilote != null:
			pilote.jouer(1.0 / 60.0)
		await process_frame
		images += 1
	return images * 1000.0 / (Time.get_ticks_msec() - debut)


func _photo(nom: String) -> void:
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	root.get_texture().get_image().save_jpg(chemin, 0.92)
	print("[OK] ", chemin)
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = true
