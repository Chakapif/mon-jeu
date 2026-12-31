extends SceneTree
## =============================================================================
## photo_tetes_du_ver.gd — Les têtes du Ver à choisir, dans les matières du jeu
## =============================================================================
##   godot --path . -s res://outils/photo_tetes_du_ver.gd -- dossier/
## Pour chaque tête (l'actuelle, puis celles que python3 outils/ver/gueules.py met dans
## outils/ver/propositions/, hors du dépôt) : une image de quatre
## vues, de face, de trois quarts, de profil et d'en bas, comme le héros la voit sortir du sable.
## Elle est à sa taille de jeu, sur trois anneaux, à côté d'une silhouette de 1,80 m.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Chairs := preload("res://scripts/boss_final/terre/chairs_ver.gd")
const TETES := [["actuelle", "res://assets/boss_final/ver/tete.glb"],
	["lamproie", "res://outils/ver/propositions/tete_lamproie.glb"],
	["gouffre", "res://outils/ver/propositions/tete_gouffre.glb"],
	["trois", "res://outils/ver/propositions/tete_trois.glb"]]
const CASE := Vector2i(640, 540)
## [nom, d'où on la regarde (azimut depuis l'avant, élévation), distance en rayons]
const VUES := [["de face", 0.0, 8.0, 4.6], ["trois quarts", 38.0, 14.0, 5.2], ["profil", 90.0, 4.0, 6.0], ["d'en bas", 24.0, -24.0, 4.8]]

var _oeil := Camera3D.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	var dossier: String = mots[0] if not mots.is_empty() else "user://"
	DirAccess.make_dir_recursive_absolute(dossier)
	root.size = CASE
	var monde := Node3D.new()
	root.add_child(monde)
	_eclairer(monde)
	var rayon := float(Formes.reglages()["ver"]["rayon"])
	_oeil.fov = 34.0
	monde.add_child(_oeil)
	_oeil.make_current()
	var toutes := Image.create(CASE.x * VUES.size() / 2, CASE.y * TETES.size() / 2, false, Image.FORMAT_RGB8)
	for rang in TETES.size():
		var ver := _ver(TETES[rang][1], rayon)
		monde.add_child(ver)
		var planche := Image.create(CASE.x * VUES.size(), CASE.y, false, Image.FORMAT_RGB8)
		for v in VUES.size():
			var vue: Array = VUES[v]
			var cap := deg_to_rad(float(vue[1]))
			var haut := deg_to_rad(float(vue[2]))
			var vise := Vector3(0.0, 0.0, rayon * 0.1)
			var depuis := vise + Vector3(sin(cap) * cos(haut), sin(haut), cos(cap) * cos(haut)) * rayon * float(vue[3])
			_oeil.look_at_from_position(depuis, vise)
			for i in 8:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), Vector2i(CASE.x * v, 0))
			var petite := image.duplicate() as Image
			petite.resize(CASE.x / 2, CASE.y / 2, Image.INTERPOLATE_LANCZOS)
			toutes.blit_rect(petite, Rect2i(Vector2i.ZERO, CASE / 2), Vector2i(CASE.x / 2 * v, CASE.y / 2 * rang))
		planche.save_jpg(dossier.path_join("tete_%s.jpg" % TETES[rang][0]), 0.9)
		print("tête « %s » : %d triangles" % [TETES[rang][0], _triangles(ver)])
		ver.free()
	toutes.save_jpg(dossier.path_join("tetes_du_ver.jpg"), 0.88)
	quit()


# La tête, posée sur trois anneaux qui rapetissent, l'avant vers +Z, comme dans le jeu.
func _ver(chemin: String, rayon: float) -> Node3D:
	var ver := Node3D.new()
	var etat := GLTFState.new()
	var doc := GLTFDocument.new()
	if doc.append_from_file(ProjectSettings.globalize_path(chemin), etat) != OK:
		push_error("illisible : " + chemin)
		return ver
	var modele: Node3D = doc.generate_scene(etat)
	modele.scale = Vector3.ONE * rayon
	Chairs.habiller(modele)
	ver.add_child(modele)
	for i in 3:
		var anneau := Formes.anneau(rayon * (0.98 - 0.03 * i), rayon * 0.9)
		anneau.position = Vector3(0.0, 0.0, -rayon * (1.0 + 0.45 + 0.9 * i))
		ver.add_child(anneau)
	var temoin := MeshInstance3D.new()
	var corps := CapsuleMesh.new()
	corps.radius = 0.25
	corps.height = 1.8
	temoin.mesh = corps
	temoin.material_override = Formes.matiere(Color(0.45, 0.47, 0.5))
	temoin.position = Vector3(rayon * 1.9, 0.9 - rayon * 1.1, rayon * 0.4)
	ver.add_child(temoin)
	return ver


func _triangles(ver: Node3D) -> int:
	var n := 0
	for morceau: MeshInstance3D in ver.find_children("*", "MeshInstance3D", true, false):
		if not morceau.mesh is ArrayMesh:
			continue  # la silhouette
		for i in morceau.mesh.get_surface_count():
			n += morceau.mesh.surface_get_array_len(i) / 3 if morceau.mesh.surface_get_array_index_len(i) <= 0 \
				else morceau.mesh.surface_get_array_index_len(i) / 3
	return n


# Le jour du désert : un soleil bas et chaud, un ciel clair, un contour froid de dos.
func _eclairer(monde: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.52, 0.58, 0.64)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var ciel := WorldEnvironment.new()
	ciel.environment = env
	monde.add_child(ciel)
	var soleil := DirectionalLight3D.new()
	soleil.light_color = Color(1.0, 0.9, 0.76)
	soleil.light_energy = 1.6
	soleil.shadow_enabled = true
	soleil.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	monde.add_child(soleil)
	var dos := DirectionalLight3D.new()
	dos.light_color = Color(0.7, 0.8, 1.0)
	dos.light_energy = 0.6
	dos.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	monde.add_child(dos)
