extends SceneTree
## =============================================================================
## photo_peaux_vorndrak.gd — Les peaux de Vorndrak côte à côte : de près, en vol, de nuit
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_peaux_vorndrak.gd -- dossier
## Une colonne par peau de data/peau_vorndrak.json (l'actuelle d'abord), trois lignes : de près
## au sol en plein jour avec un homme de 1,80 m, en vol vu d'en bas, puis de nuit sous la lune.
## Écrit « dossier/planche.jpg », une image par case et « dossier/mesures.txt » : appels de dessin,
## triangles et temps du GPU de chaque case, pour comparer l'actuelle aux autres.

const Peau := preload("res://scripts/peau_vorndrak.gd")
const Dragon := preload("res://scripts/dragon.gd")
const CASE := Vector2i(560, 400)
const ENVERGURE := 28.0  # celle du jeu (dragon.gd), à l'échelle du héros
const VUES := ["pres", "vol", "nuit"]

var _dossier := "photos"
var _camera: Camera3D
var _ciel: Environment
var _soleil: DirectionalLight3D
var _monde: Node3D
var _nom: Label
var _mesures := PackedStringArray()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = CASE
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_lieu()
	var peaux: Array = Peau.fiche()["peaux"].keys()
	var planche := Image.create_empty(CASE.x * peaux.size(), CASE.y * VUES.size(), false, Image.FORMAT_RGB8)
	for colonne in peaux.size():
		var peau: String = peaux[colonne]
		var corps: Node3D = load(Dragon.MODELES["vorndrak"]["scene"]).instantiate()
		corps.scale = Vector3.ONE * Dragon.echelle_du_corps("vorndrak", ENVERGURE)
		_monde.add_child(corps)
		Peau.habiller(corps, peau, "photo")
		var lecteur: AnimationPlayer = corps.find_children("*", "AnimationPlayer", true, false)[0]
		for ligne in VUES.size():
			var vue: String = VUES[ligne]
			_nom.text = "%d. %s — %s" % [colonne + 1, Peau.fiche()["peaux"][peau]["nom"], {"pres": "de près, jour", "vol": "en vol", "nuit": "de nuit"}[vue]]
			var image := await _photo(corps, lecteur, vue)
			_mesurer(peau, vue)
			image.save_jpg(_dossier.path_join("%d_%s_%s.jpg" % [colonne + 1, peau, vue]), 0.9)
			planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), Vector2i(colonne * CASE.x, ligne * CASE.y))
		corps.free()
	var erreur := planche.save_jpg(_dossier.path_join("planche.jpg"), 0.9)
	print("planche : %s" % ("ok" if erreur == OK else "erreur %d" % erreur))
	var fichier := FileAccess.open(_dossier.path_join("mesures.txt"), FileAccess.WRITE)
	fichier.store_string("\n".join(_mesures) + "\n")
	quit()


func _photo(corps: Node3D, lecteur: AnimationPlayer, vue: String) -> Image:
	var nuit := vue == "nuit"
	_eclairer(nuit)
	if vue == "vol":
		lecteur.play("vol")
		lecteur.seek(0.5, true)
		corps.position = Vector3(0.0, 16.0, 0.0)
		_camera.fov = 50.0
		_camera.look_at_from_position(Vector3(16.0, 1.7, 20.0), Vector3(0.0, 15.0, 0.0))
	else:
		lecteur.play("sol")
		lecteur.seek(0.3, true)
		corps.position = Vector3.ZERO
		_camera.fov = 42.0
		_camera.look_at_from_position(Vector3(11.0, 3.2, 14.0), Vector3(1.0, 3.2, 0.0))
	lecteur.pause()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


# Ce qu'a coûté la dernière image : tout le lieu compris, le même pour chaque peau.
func _mesurer(peau: String, vue: String) -> void:
	var ligne := "mesure : %s %s : %d appels de dessin, %d triangles, GPU %.2f ms" % [peau, vue,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())]
	print(ligne)
	_mesures.append(ligne)


func _eclairer(nuit: bool) -> void:
	var ciel := _ciel.sky.sky_material as ProceduralSkyMaterial
	ciel.sky_top_color = Color("#070b16") if nuit else Color("#5f7f9f")
	ciel.sky_horizon_color = Color("#141b2a") if nuit else Color("#b9c2c6")
	ciel.ground_horizon_color = ciel.sky_horizon_color
	ciel.ground_bottom_color = Color("#05070c") if nuit else Color("#4a4f4a")
	ciel.sun_angle_max = 8.0 if nuit else 30.0
	_ciel.ambient_light_energy = 0.45 if nuit else 0.7
	_ciel.ambient_light_color = Color("#3c4a6b") if nuit else Color("#aebccb")
	_soleil.light_color = Color("#9db4e0") if nuit else Color("#fff1dc")
	_soleil.light_energy = 0.35 if nuit else 1.5
	_soleil.rotation_degrees = Vector3(-50.0, -40.0, 0.0) if nuit else Vector3(-42.0, 35.0, 0.0)


# Les lumières « jour » et « nuit » de l'arène (data/galerie.json), un sol de terre, un homme.
func _lieu() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	_ciel = Environment.new()
	_ciel.background_mode = Environment.BG_SKY
	_ciel.sky = Sky.new()
	_ciel.sky.sky_material = ProceduralSkyMaterial.new()
	_ciel.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_ciel.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_ciel.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var fond := WorldEnvironment.new()
	fond.environment = _ciel
	_monde.add_child(fond)
	_soleil = DirectionalLight3D.new()
	_soleil.shadow_enabled = true
	_monde.add_child(_soleil)
	var sol := MeshInstance3D.new()
	sol.mesh = PlaneMesh.new()
	sol.mesh.size = Vector2(200.0, 200.0)
	var terre := StandardMaterial3D.new()
	terre.albedo_color = Color(0.32, 0.29, 0.25)
	terre.roughness = 0.95
	sol.material_override = terre
	_monde.add_child(sol)
	var homme := MeshInstance3D.new()
	homme.mesh = CapsuleMesh.new()
	homme.mesh.radius = 0.25
	homme.mesh.height = 1.8
	homme.position = Vector3(5.5, 0.9, 6.0)
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.55, 0.55, 0.55)
	homme.material_override = gris
	_monde.add_child(homme)
	_camera = Camera3D.new()
	_monde.add_child(_camera)
	_camera.make_current()
	var calque := CanvasLayer.new()
	_monde.add_child(calque)
	_nom = Label.new()
	_nom.position = Vector2(10.0, 8.0)
	_nom.add_theme_font_size_override("font_size", 18)
	_nom.add_theme_color_override("font_color", Color.WHITE)
	_nom.add_theme_color_override("font_outline_color", Color.BLACK)
	_nom.add_theme_constant_override("outline_size", 5)
	calque.add_child(_nom)
