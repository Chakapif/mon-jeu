extends SceneTree
## =============================================================================
## photo_tornades.gd — Les tornades du duel contre Vorndrak, vues de loin, au pied, dedans
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_tornades.gd -- planche.jpg
## Sur la carte d'essai, autour du lac, de nuit, sans les dragons : tornades.gd seul. Six vues
## côte à côte : de loin (150 m, un éclair), au pied, en planant, dedans (un éclair) ; un
## souffle chaud de loin, puis tout près. N'écrit que l'image demandée.

const Tornades := preload("res://scripts/duel_dragons/tornades.gd")
const CARTE := "res://scenes/essai.tscn"
const CASE := Vector2i(480, 360)

var _oeil := Camera3D.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	root.size = CASE * 2
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var joueur: Node3D = current_scene.get_node("Player")
	joueur.get_node("StatsVitales").invincible = true
	await _attendre(2.0)
	for toile in root.find_children("*", "CanvasLayer", true, false):
		toile.visible = false
	_faire_nuit(joueur)
	var monde := current_scene as Node3D
	var tornades := Tornades.new()
	current_scene.add_child(tornades)
	var eau := float(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/dragon_attaques.json"))["mur"]["niveau_eau_m"]) \
		+ float(tornades.reglages["souffles"]["sec_m"])
	tornades.preparer(func(p: Vector3) -> float: return _sol(monde, p), [], Callable(), func(p: Vector3) -> bool: return p.y >= eau)
	tornades.commencer()
	_oeil.fov = 60.0
	current_scene.add_child(_oeil)
	_oeil.make_current()
	await _attendre(4.0)
	var une: Node3D = tornades.vives()[0]
	var pied: Vector3 = une.pied()
	var centre := Vector3(float(tornades.reglages["centre"][0]), 0.0, float(tornades.reglages["centre"][2]))
	var dehors := ((pied - centre) * Vector3(1, 0, 1)).normalized()
	var cote := dehors.cross(Vector3.UP)
	# [d'où, vers où, un éclair ?]
	var vues := [
		[pied + cote * 150.0 + Vector3.UP * 8.0, pied + Vector3.UP * 70.0, true],      # de loin, 150 m
		[pied + dehors * 14.0 + Vector3.UP * 1.7, pied + Vector3.UP * 25.0, false],    # au pied
		[pied + cote * 30.0 + Vector3.UP * 35.0, pied + Vector3.UP * 30.0, false],     # en planant
		[pied + Vector3(1.5, 40.0, 0.0), pied + Vector3(6.0, 60.0, 6.0), true],        # dedans
	]
	if not tornades.souffles.is_empty():
		var souffle: Vector3 = tornades.souffles[0].pied()
		var loin := ((souffle - centre) * Vector3(1, 0, 1)).normalized()
		vues.append([souffle + loin * 60.0 + Vector3.UP * 12.0, souffle + Vector3.UP * 12.0, false])  # souffle de loin
		vues.append([souffle + loin * 7.0 + Vector3.UP * 1.7, souffle + Vector3.UP * 6.0, false])     # souffle, tout près
	var planche := Image.create(CASE.x * 3, CASE.y * 2, false, Image.FORMAT_RGB8)
	for i in vues.size():
		_oeil.look_at_from_position(vues[i][0], vues[i][1])
		# Trois secondes d'images dessinées avant chaque vue : les particules ont le temps de vivre.
		await _attendre(3.0)
		if vues[i][2]:
			for tornade: Node3D in tornades.vives():
				tornade.eclairer()
		for k in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), Vector2i(i % 3 * CASE.x, i / 3 * CASE.y))
	planche.save_jpg(mots[0] if not mots.is_empty() else "tornades.jpg", 0.85)
	print("photo écrite : ", mots[0] if not mots.is_empty() else "tornades.jpg")
	quit()


# Comme outils/photo_bouton_special.gd : le soleil presque éteint, le ciel sombre.
func _faire_nuit(joueur: Node3D) -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.06
	var airs: Array = [joueur.get_world_3d().environment]
	for monde: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		airs.append(monde.environment)
	for air: Environment in airs.filter(func(a: Variant) -> bool: return a != null):
		air.ambient_light_energy *= 0.25
		air.background_energy_multiplier *= 0.15


func _sol(monde: Node3D, point: Vector3) -> float:
	var touche := monde.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(point.x, 15.0, point.z), Vector3(point.x, -60.0, point.z), 1))
	return touche.position.y if not touche.is_empty() else 0.0


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
