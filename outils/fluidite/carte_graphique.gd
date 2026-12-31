extends SceneTree
## =============================================================================
## carte_graphique.gd — Où passe le temps de la carte graphique, en un seul lancement
## =============================================================================
##   godot --path . --gpu-profile --audio-driver Dummy -s res://outils/fluidite/carte_graphique.gd
## Sur un vrai poste, au calme, avec l'accord de celui qui s'en sert : environ quatre minutes, sans toucher à rien.
## « --gpu-profile » fait écrire à Godot, chaque seconde, le temps de chaque étape du dessin (ombres, profondeur, objets,
## ciel, interface). Les lignes « LIEU » et « FIN LIEU » disent à quel endroit elles appartiennent.
## Puis, au même endroit, les images des modèles compressées (BC7) ou remises d'origine, trois fois l'une puis l'autre :
## lignes « IMAGES », avec la mémoire. Sans image BC7 dans cette version, ce passage est sauté et le dit.
## N'écrit rien dans les parties : la sauvegarde est coupée.

const Calques := preload("res://scripts/calques.gd")
const TAILLE := Vector2i(1920, 1017)
const LIEUX := {  # héros, caméra, ce qu'elle regarde : les mêmes que le banc de l'image
	"départ": [Vector3(-20, 0, 184), Vector3(-20, 4.5, 192), Vector3(-20, 2.5, 168)],
	"cour": [Vector3(88, 0, 5), Vector3(80, 4.0, 3), Vector3(98, 1.5, 6)],
	"porte du nord": [Vector3(-75, 0, -186), Vector3(-75, 5.0, -180), Vector3(-75, 4.0, -215)],
	"église noire": [Vector3(38, 0, -160), Vector3(36, 5.0, -158), Vector3(60, 4.0, -169)],
}
const S_CALME := 12.0
const S_PROFIL := 10.0
const S_MESURE := 5.0

var _camera: Camera3D
var _origines := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = TAILLE
	change_scene_to_file("res://scenes/essai.tscn")
	await _attendre(20.0)
	root.scaling_3d_scale = 1.0  # l'image entière
	root.get_node("Joueur").personnage.immortel = true
	_camera = Camera3D.new()
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var jeu := root.get_camera_3d()
	_camera.fov = jeu.fov
	_camera.near = jeu.near
	_camera.far = jeu.far
	current_scene.add_child(_camera)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("CARTE %s, %s, fenêtre %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), root.size])
	for lieu: String in LIEUX:
		var ou: Array = LIEUX[lieu]
		(current_scene.get_node("Player") as Node3D).global_position = _sol(ou[0]) + Vector3.UP * 0.2
		_camera.look_at_from_position(_sol(ou[1]) + Vector3.UP * ou[1].y, _sol(ou[2]) + Vector3.UP * ou[2].y)
		_camera.make_current()
		await _attendre(S_CALME)
		print("LIEU ", lieu)
		await _attendre(S_PROFIL)
		print("FIN LIEU ", lieu)
		await _comparer_les_images(lieu)
	quit()


func _attendre(secondes: float) -> void:
	var fin := Time.get_ticks_msec() + int(secondes * 1000.0)
	while Time.get_ticks_msec() < fin:
		await process_frame


func _sol(p: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 80, p.z), Vector3(p.x, -40, p.z), Calques.DECOR)
	var touche: Dictionary = root.find_world_3d().direct_space_state.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else Vector3(p.x, 0, p.z)


func _comparer_les_images(lieu: String) -> void:
	var paires := _matieres_a_changer()
	if paires.is_empty():
		print("IMAGES %s : aucune image BC7 sortie d'un modèle ici, rien à comparer" % lieu)
		return
	for tour in 3:
		for d_origine: bool in [false, true]:
			for p: Array in paires:
				(p[0] as BaseMaterial3D).set_texture(p[1], p[3] if d_origine else p[2])
			await _attendre(2.0)
			var m := await _mesurer()
			print("IMAGES %s, tour %d, %s : carte graphique %.2f ms, image %.2f ms, mémoire des images %.0f Mo ; %d images changées" % [lieu, tour + 1,
				"d'origine" if d_origine else "compressées", m[0], m[1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e6, paires.size()])
	for p: Array in paires:
		(p[0] as BaseMaterial3D).set_texture(p[1], p[2])
	_origines.clear()  # leur place est rendue avant le lieu suivant


# Valeurs du milieu : [temps de la carte graphique, temps d'une image entière], en ms.
func _mesurer() -> Array:
	var carte: Array[float] = []
	var images: Array[float] = []
	var fin := Time.get_ticks_msec() + int(S_MESURE * 1000.0)
	var avant := Time.get_ticks_usec()
	while Time.get_ticks_msec() < fin:
		await process_frame
		var ici := Time.get_ticks_usec()
		images.append((ici - avant) / 1000.0)
		avant = ici
		carte.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	carte.sort()
	images.sort()
	return [carte[carte.size() / 2], images[images.size() / 2]]


# [matière, sorte d'image, image compressée, image d'origine], une fois par matière et par sorte.
func _matieres_a_changer() -> Array:
	var paires := []
	var vues := {}
	for m: MeshInstance3D in current_scene.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		for s in m.mesh.get_surface_count():
			var matiere := m.get_active_material(s) as BaseMaterial3D
			if matiere == null or vues.has(matiere):
				continue
			vues[matiere] = true
			for sorte in BaseMaterial3D.TEXTURE_MAX:
				var texture := matiere.get_texture(sorte)
				var origine := _origine(texture.resource_path, sorte == BaseMaterial3D.TEXTURE_NORMAL) if texture != null else null
				if origine != null:
					paires.append([matiere, sorte, texture, origine])
	return paires


func _origine(image: String, relief: bool) -> Texture2D:
	if not _origines.has(image):
		_origines[image] = null
		var reglages := ConfigFile.new()
		if FileAccess.file_exists(image + ".import") and reglages.load(image + ".import") == OK \
				and reglages.has_section_key("remap", "path.bptc") and reglages.has_section_key("remap", "generator_parameters"):
			var lue := Image.load_from_file(image)
			lue.generate_mipmaps(relief)
			_origines[image] = ImageTexture.create_from_image(lue)
	return _origines[image]
