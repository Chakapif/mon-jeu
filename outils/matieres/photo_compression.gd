extends SceneTree
## =============================================================================
## photo_compression.gd — Un modèle avec ses images d'origine, puis avec ses images compressées
## =============================================================================
##   godot --path . --audio-driver Dummy -s res://outils/matieres/photo_compression.gd -- dossier modele.glb [modele2.glb…]
## Même place, même lumière, deux distances : le modèle entier, puis de tout près. Dans chaque photo, à gauche l'image
## d'origine, au milieu la compressée, à droite ce qui change, dix fois plus fort. Une ligne « PHOTO » par vue, avec l'écart.
## Les images d'origine sont relues dans le dépôt et posées sur le modèle à la place de celles que Godot a importées.

const TAILLE := Vector2i(900, 900)
const ENTIER := 1.25  # recul, en longueurs du modèle
const PRES := 0.22
const IMAGES := 6     # dessinées avant chaque photo

var _dossier := "photos"
var _origines := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	var monde := WorldEnvironment.new()
	monde.environment = Environment.new()
	monde.environment.background_mode = Environment.BG_COLOR
	monde.environment.background_color = Color(0.32, 0.34, 0.37)
	monde.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	monde.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	monde.environment.ambient_light_energy = 0.6
	root.add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-28, 55, 0)  # rasante : le relief se voit
	soleil.light_energy = 1.6
	root.add_child(soleil)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	for chemin in mots.slice(1):
		await _comparer(chemin if chemin.begins_with("res://") else "res://" + chemin, camera)
	quit()


func _comparer(chemin: String, camera: Camera3D) -> void:
	var scene := load(chemin) as PackedScene
	if scene == null:
		print("PHOTO ", chemin, " : ne se charge pas")
		return
	var modele := scene.instantiate() as Node3D
	root.add_child(modele)
	var boite := AABB()
	var premiere := true
	for m: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var ici := m.global_transform * m.get_aabb()
		boite = ici if premiere else boite.merge(ici)
		premiere = false
	var grand := boite.get_longest_axis_size()
	camera.near = grand * 0.005
	camera.far = grand * 10.0
	for vue: Array in [["entier", ENTIER, 0.5], ["pres", PRES, 0.35]]:
		var vise := boite.position + boite.size * Vector3(0.5, vue[2], 0.5)
		var vers := Vector3(0.75, 0.3, 1.0).normalized()
		var recul: float = grand * vue[1]
		if vue[0] == "pres":  # à cette distance de la surface, pas du milieu
			recul += absf(boite.size.x * 0.5 * vers.x) + absf(boite.size.z * 0.5 * vers.z)
		camera.look_at_from_position(vise + vers * recul, vise)
		if vue[0] == "pres":
			camera.fov = 22.0
		else:
			camera.fov = 45.0
		var apres := await _photo()
		var changees := _poser_les_origines(modele)
		var avant := await _photo()
		_rendre_les_compressees(modele)
		var ecart: Dictionary = avant.compute_image_metrics(apres, false)
		var planche := Image.create(TAILLE.x * 3, TAILLE.y, false, Image.FORMAT_RGB8)
		planche.blit_rect(avant, Rect2i(Vector2i.ZERO, TAILLE), Vector2i.ZERO)
		planche.blit_rect(apres, Rect2i(Vector2i.ZERO, TAILLE), Vector2i(TAILLE.x, 0))
		planche.blit_rect(_difference(avant, apres), Rect2i(Vector2i.ZERO, TAILLE), Vector2i(TAILLE.x * 2, 0))
		var nom: String = chemin.get_file().get_basename() + "_" + vue[0]
		planche.save_jpg(_dossier.path_join(nom + ".jpg"), 0.95)
		print("PHOTO %s : %d images remises d'origine, écart moyen %.3f sur 255, au plus %.0f, %.1f dB" % [nom, changees, ecart["mean"], ecart["max"], ecart["peak_snr"]])
	modele.queue_free()
	await process_frame


func _photo() -> Image:
	for i in IMAGES:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


# Rend le nombre d'images remplacées. 0 : la photo ne compare rien.
func _poser_les_origines(modele: Node3D) -> int:
	var changees := {}
	for m: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			var matiere := m.get_active_material(s) as BaseMaterial3D
			if matiere == null:
				continue
			var copie := matiere.duplicate() as BaseMaterial3D
			for sorte in BaseMaterial3D.TEXTURE_MAX:
				var texture := matiere.get_texture(sorte)
				if texture == null or not FileAccess.file_exists(texture.resource_path + ".import"):
					continue
				var origine := _origine(texture.resource_path, sorte == BaseMaterial3D.TEXTURE_NORMAL)
				if origine != null:
					copie.set_texture(sorte, origine)
					changees[texture.resource_path] = true
			m.set_surface_override_material(s, copie)
	return changees.size()


func _rendre_les_compressees(modele: Node3D) -> void:
	for m: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			m.set_surface_override_material(s, null)


func _origine(image: String, relief: bool) -> Texture2D:
	if not _origines.has(image):
		var reglages := ConfigFile.new()
		reglages.load(image + ".import")
		if not reglages.has_section_key("remap", "path.bptc"):
			_origines[image] = null
		else:
			var lue := Image.load_from_file(image)
			lue.generate_mipmaps(relief)
			_origines[image] = ImageTexture.create_from_image(lue)
	return _origines[image]


static func _difference(avant: Image, apres: Image) -> Image:
	var a := avant.get_data()
	var b := apres.get_data()
	for i in a.size():
		a[i] = mini(absi(a[i] - b[i]) * 10, 255)
	return Image.create_from_data(avant.get_width(), avant.get_height(), false, Image.FORMAT_RGB8, a)
