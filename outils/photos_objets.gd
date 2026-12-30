extends SceneTree
## =============================================================================
## photos_objets.gd — Les petites images des objets, photographiées sur leur modèle
## =============================================================================
##   godot --path . -s res://outils/photos_objets.gd [-- epee potion_vie]
## Une image par objet de la carte d'essai qui a un modèle réaliste, sur fond transparent,
## dans assets/icones/photos/<objet>.webp. À refaire quand un modèle change ou s'ajoute ; il
## faut un écran, même virtuel. Puis `godot --headless --import`. Le jeu les prend tout seul :
## objets_realistes.gd. Un objet mal tourné : POSES.

const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const DOSSIER := ObjetsRealistes.PHOTOS
const TAILLE := 160       # l'image rendue au jeu
const GRANDE := 640       # la prise de vue, réduite ensuite : des bords nets
const MARGE := 0.94       # part de l'image que l'objet remplit
const ALLONGE := 2.2      # plus long que large d'autant : l'objet se met en travers de l'image
## Degrés, à la place de la pose choisie toute seule.
const POSES := {"collier": [52, -20, 0], "pendentif": [52, -20, 0], "piece": [38, 0, 0]}
## Les trois métaux de la bourse (affichage_monnaie.gd), tirés de la même pièce.
const METAUX := {"or": Color(1.0, 0.79, 0.36), "argent": Color(0.86, 0.89, 0.94), "cuivre": Color(0.93, 0.56, 0.36)}

## Une arme noire se perdrait sur le fond sombre du sac : un liseré violet la détache.
const LISERE := Color("#9a5cff")

var _vue: SubViewport
var _contre_jour: Array[DirectionalLight3D] = []
var _socle: Node3D
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_installer()
	var voulus := OS.get_cmdline_user_args()
	var faites := 0
	for objet: Dictionary in Catalogue.lister_objets():
		var id := str(objet["id"])
		if not voulus.is_empty() and id not in voulus:
			continue
		var chemin := ObjetsRealistes.modele_a_photographier(objet)
		if chemin == "":
			print("sans modèle réaliste : ", id)
			continue
		var image := await _photographier(id, chemin)
		_garder(image, id)
		faites += 1
		if id == "piece":
			for metal: String in METAUX:
				_garder(_en_metal(image, METAUX[metal]), "piece_" + metal)
	print("photos faites : ", faites)
	quit()


func _installer() -> void:
	_vue = SubViewport.new()
	_vue.size = Vector2i.ONE * GRANDE
	_vue.transparent_bg = true
	_vue.own_world_3d = true
	_vue.msaa_3d = Viewport.MSAA_4X
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vue)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	# Un ciel d'atelier, qu'on ne voit pas : sans lui, le métal n'a rien à refléter et devient noir.
	var ciel := ProceduralSkyMaterial.new()
	ciel.sky_top_color = Color("#d9e2ea")
	ciel.sky_horizon_color = Color("#9a9184")
	ciel.ground_bottom_color = Color("#2a2521")
	ciel.ground_horizon_color = Color("#7c7264")
	air.environment.sky = Sky.new()
	air.environment.sky.sky_material = ciel
	air.environment.background_mode = Environment.BG_CLEAR_COLOR
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.environment.ambient_light_energy = 0.9
	air.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vue.add_child(air)
	for lampe: Array in [[Vector3(-42, -38, 0), 2.1, "#fff1dc"], [Vector3(-10, 140, 0), 1.3, "#cfdcf0"]]:
		var soleil := DirectionalLight3D.new()
		soleil.rotation_degrees = lampe[0]
		soleil.light_energy = lampe[1]
		soleil.light_color = Color(lampe[2])
		_vue.add_child(soleil)
	for cote: float in [150.0, -150.0]:
		var bord := DirectionalLight3D.new()
		bord.rotation_degrees = Vector3(-20.0, cote, 0.0)
		bord.light_color = LISERE
		bord.light_energy = 5.0
		_vue.add_child(bord)
		_contre_jour.append(bord)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vue.add_child(_camera)
	_camera.position.z = 20.0
	_camera.far = 60.0
	_socle = Node3D.new()
	_vue.add_child(_socle)


func _photographier(id: String, chemin: String) -> Image:
	var modele := (load(chemin) as PackedScene).instantiate() as Node3D
	_socle.add_child(modele)
	_socle.transform = Transform3D()
	for bord in _contre_jour:
		bord.visible = id.ends_with("_neant")
	_tourner(id, modele)
	# La taille se mesure à l'image, sur les points de la maille : pas de marge perdue.
	var cadre := _cadre(modele)
	var cote := maxf(cadre.size.x, cadre.size.y) / MARGE
	_camera.size = cote
	_camera.position = Vector3(cadre.get_center().x, cadre.get_center().y, 20.0)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := _vue.get_texture().get_image()
	modele.free()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(TAILLE, TAILLE, Image.INTERPOLATE_LANCZOS)
	return image


# Une arme ou un outil : son plat vers nous, la pointe en haut à droite. Le reste : debout, un
# peu de trois quarts et vu d'un peu haut.
func _tourner(id: String, modele: Node3D) -> void:
	if POSES.has(id):
		var pose: Array = POSES[id]
		modele.rotation_degrees = Vector3(pose[0], pose[1], pose[2])
		return
	var taille := _boite(modele).size
	var rangs := [Vector3.AXIS_X, Vector3.AXIS_Y, Vector3.AXIS_Z]
	rangs.sort_custom(func(a: int, b: int) -> bool: return taille[a] > taille[b])
	if taille[rangs[0]] < taille[rangs[1]] * ALLONGE and str(Catalogue.obtenir_objet(id)["type"]) != "arme":
		modele.rotation_degrees.y = -28.0
		_socle.rotation_degrees.x = 18.0
		return
	var long := Vector3.ZERO
	long[rangs[0]] = 1.0
	var mince := Vector3.ZERO
	mince[rangs[2]] = 1.0
	# « long » vers le haut, « mince » vers nous.
	var depart := Basis(long.cross(mince), long, mince)
	modele.basis = depart.inverse() * modele.basis
	_socle.rotation_degrees = Vector3(0.0, 0.0, -45.0)
	modele.basis = Basis(Vector3.UP, deg_to_rad(-18.0)) * modele.basis


func _points(modele: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if not maille.is_visible_in_tree():
			continue
		for surface in maille.mesh.get_surface_count():
			var sommets: PackedVector3Array = maille.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			points.append_array(maille.global_transform * sommets)
	return points


func _boite(modele: Node3D) -> AABB:
	var points := _points(modele)
	var boite := AABB(points[0], Vector3.ZERO)
	for point in points:
		boite = boite.expand(point)
	return boite


func _cadre(modele: Node3D) -> Rect2:
	var boite := _boite(modele)
	return Rect2(boite.position.x, boite.position.y, boite.size.x, boite.size.y)


func _en_metal(image: Image, teinte: Color) -> Image:
	var metal := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var point := image.get_pixel(x, y)
			var clair := clampf(point.get_luminance() * 1.35, 0.0, 1.0)
			metal.set_pixel(x, y, Color(teinte.r * clair, teinte.g * clair, teinte.b * clair, point.a))
	return metal


func _garder(image: Image, nom: String) -> void:
	image.fix_alpha_edges()
	image.save_webp(DOSSIER + nom + ".webp", true, 0.9)
