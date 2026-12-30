extends SceneTree
## =============================================================================
## photo_sorcier.gd — Le Sorcier en images, de près et de loin, avec ce que coûte son allure
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_sorcier.gd -- dossier [allure…]
## Pour chaque allure de corps_sorcier.json (toutes, si on n'en donne pas) : trois photos de près
## à des moments différents (les filaments bougent), une de trois quarts et une de loin, dans un
## lieu sombre comme le Néant. Puis le temps de dessin d'une image (carte graphique) avec et sans
## ce qui émane de lui, écrit dans « dossier/cout.txt ». N'écrit que ces fichiers.

const Corps := preload("res://scripts/boss_final/sorcier/corps_sorcier.gd")
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4
const MESURES := 120  # images pour une mesure

var _dossier := "photos"
var _camera: Camera3D
var _cout := PackedStringArray()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var allures: Array = Corps.fiche()["allures"].keys() if mots.size() < 2 else mots.slice(1)
	var monde := _lieu()
	for allure: String in allures:
		var corps: Node3D = Corps.new()
		corps.set("_fiche", Corps.fiche(allure))
		monde.add_child(corps)
		await _attendre(1.5)
		for i in 3:
			await _viser(Vector3(0.0, 1.45, 2.3), Vector3(0.0, 1.15, 0.0), "%s-pres-%d" % [allure, i + 1])
			await _attendre(0.9)
		await _viser(Vector3(-2.2, 1.6, 1.6), Vector3(0.0, 1.1, 0.0), "%s-trois-quarts" % allure)
		await _viser(Vector3(1.5, 2.2, 10.0), Vector3(0.0, 1.0, 0.0), "%s-loin" % allure)
		await _mesurer(corps, allure)
		corps.queue_free()
		await _attendre(0.2)
	FileAccess.open(_dossier.path_join("cout.txt"), FileAccess.WRITE).store_string("\n".join(_cout) + "\n")
	print("\n".join(_cout))
	quit()


# Un sol de pierre sombre, un ciel presque noir, une lumière froide d'en haut : de quoi voir sa fumée.
func _lieu() -> Node3D:
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	var ciel := Environment.new()
	ciel.background_mode = Environment.BG_COLOR
	ciel.background_color = Color(0.05, 0.045, 0.085)
	ciel.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ciel.ambient_light_color = Color(0.32, 0.34, 0.46)
	ciel.ambient_light_energy = 0.6
	ciel.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var fond := WorldEnvironment.new()
	fond.environment = ciel
	monde.add_child(fond)
	var lune := DirectionalLight3D.new()
	lune.light_color = Color(0.7, 0.75, 0.95)
	lune.light_energy = 0.7
	lune.shadow_enabled = true
	lune.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	monde.add_child(lune)
	var dalle := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(40.0, 40.0)
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.16, 0.15, 0.17)
	pierre.roughness = 0.9
	plan.material = pierre
	dalle.mesh = plan
	monde.add_child(dalle)
	_camera = Camera3D.new()
	_camera.fov = 60.0
	monde.add_child(_camera)
	_camera.make_current()
	return monde


func _viser(de: Vector3, vers: Vector3, nom: String) -> void:
	_camera.look_at_from_position(de, vers)
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])


# Le temps de dessin moyen, de loin (comme en combat), avec puis sans ce qui émane de lui.
func _mesurer(corps: Node3D, allure: String) -> void:
	_camera.look_at_from_position(Vector3(0.0, 2.0, 7.0), Vector3(0.0, 1.1, 0.0))
	var emanations := corps.find_children("*", "MultiMeshInstance3D", false, false)
	var avec := await _temps()
	for e: Node3D in emanations:
		e.visible = false
	var sans := await _temps()
	for e: Node3D in emanations:
		e.visible = true
	var points := 0
	for e: MultiMeshInstance3D in emanations:
		points += e.multimesh.instance_count * e.multimesh.mesh.get_faces().size()
	_cout.append("%s : %.3f ms par image avec, %.3f ms sans (%+.3f ms) ; %d rubans, %d sommets" % [
		allure, avec, sans, avec - sans, emanations.reduce(func(n, e): return n + e.multimesh.instance_count, 0), points])


func _temps() -> float:
	for i in 20:
		await process_frame
	var total := 0.0
	for i in MESURES:
		await process_frame
		total += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	return total / MESURES


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await process_frame
