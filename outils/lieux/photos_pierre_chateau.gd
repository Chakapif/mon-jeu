extends SceneTree
## =============================================================================
## photos_pierre_chateau.gd — La pierre du château du Nord : aujourd'hui, puis chaque essai (galerie)
## =============================================================================
##   godot --path . -s res://outils/lieux/photos_pierre_chateau.gd
## Sur la vraie carte d'essai, au jour fixe de la carte : les mêmes vues (de près, à 30 m, de loin)
## pour la pierre d'aujourd'hui puis pour chaque version de VERSIONS. Rien ne change en jeu : la
## matière d'essai remplace celle des murs dans cette prise de vue seulement ; les pièces ne
## changent pas. Seuls les remparts, les tours, le donjon et les portes du château sont habillés :
## ni le puits, ni la grande muraille, ni la porte de guerre.
## Les images sont dans banque/pierre_chateau (que Godot n'importe pas) : elles sont lues ici et
## compressées comme celles du jeu (BPTC, avec leurs mipmaps).
## Pour chaque vue : temps de rendu, appels de dessin, triangles et mémoire d'images.
## Photos dans photos_pierre/<version>-<vue>.jpg, 1 920 × 1 080 points.

const Calques := preload("res://scripts/calques.gd")
const DOSSIER := "res://photos_pierre/"
const BANQUE := "res://banque/pierre_chateau/"
## Les matières de pierre du château remplacées par l'essai.
const PIERRES := ["res://assets/chateau_nord/pierre.tres", "res://assets/chateau_nord/moellon.tres",
	"res://assets/chateau_nord/pierre_sans_uv.tres"]
## Les pièces du château (enfants de « Chateau ») : le donjon et les portes, puis le reste.
const DONJON_PORTES := ["Donjon", "Porte_Ouest", "Mur_Nord_2", "Mur_Sud_2"]
const REMPARTS_TOURS := ["Corner_NW", "Corner_NE", "Corner_SW", "Corner_SE", "Mur_Nord_1", "Mur_Sud_1",
	"Mur_Est_1", "Mur_Est_2", "Mur_Ouest", "Tour_Guet"]
## Les matières d'essai : leur image et ce qu'une image couvre (largeur, hauteur en mètres).
const MATIERES := {
	"ardoises": Vector2(2.5, 2.5),   # castle_wall_slates
	"moellons": Vector2(3.0, 3.0),   # broken_wall
	"briques": Vector2(2.2, 1.1),    # Bricks089
}
## Les versions : quelle matière sur les remparts et les tours, laquelle sur le donjon et les portes.
const VERSIONS := [
	["1_aujourdhui", "", ""],
	["2_ardoises", "ardoises", "ardoises"],
	["3_moellons", "moellons", "moellons"],
	["4_moellons_briques", "moellons", "briques"],
]
## [nom, appareil, ce qu'il regarde, champ] ; hauteurs au-dessus du terrain.
const VUES := [
	["pres", Vector3(50.0, 1.7, 4.0), Vector3(59.0, 3.0, -3.0), 60.0],
	["mur", Vector3(28.0, 5.0, -4.0), Vector3(58.0, 5.5, -8.0), 62.0],
	["loin", Vector3(-8.0, 16.0, 34.0), Vector3(80.0, 6.0, -4.0), 55.0],
]
const TAILLE := Vector2i(1920, 1080)

var _cam: Camera3D
var _originales := {}  # MeshInstance3D -> {surface: matière d'avant}
var _matieres := {}    # nom -> ShaderMaterial


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "horloge_du_monde", "terminal", "tout_perdu_a_la_mort"]:
		Catalogue.forcer_systeme(systeme, false)
	Catalogue.forcer_systeme("chateau_nord", true)
	root.size = TAILLE
	DisplayServer.window_set_size(TAILLE)
	change_scene_to_file(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	for i in 120:
		await physics_frame
	var heros: Node3D = get_first_node_in_group("joueur")
	heros.get_node("StatsVitales").invincible = true
	heros.global_position = Vector3(20.0, 1.0, 30.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for calque: CanvasLayer in current_scene.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	for genre in ["Sprite3D", "Label3D"]:
		for repere: Node3D in current_scene.find_children("*", genre, true, false):
			repere.visible = false
	var chateau := current_scene.get_node_or_null("Chateau")
	if chateau == null or chateau.scene_file_path != "res://scenes/chateau_nord.tscn":
		print("[ECHEC] pas de Forteresse du Nord sous « Chateau »")
		quit(1)
		return
	_cam = Camera3D.new()
	_cam.far = 900.0
	current_scene.add_child(_cam)
	_cam.make_current()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var shader := Shader.new()
	shader.code = FileAccess.get_file_as_string(BANQUE + "pierre_monde.gdshader")
	for nom: String in MATIERES:
		_matieres[nom] = _matiere(shader, nom)
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var faites := 0
	for version: Array in VERSIONS:
		var surfaces := _habiller(chateau, version[1], version[2])
		# Une pièce de chaque genre, compilée avant les mesures.
		for i in 60:
			await process_frame
		print("VERSION %s : %d surfaces de pierre habillées" % [version[0], surfaces])
		for vue: Array in VUES:
			_cam.fov = vue[3]
			_cam.global_position = _au_sol(vue[1])
			_cam.look_at(_au_sol(vue[2]))
			for i in 30:
				await process_frame
			var gpu := 0.0
			var cpu := 0.0
			for i in 60:
				await process_frame
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			var appels := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var memoire := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var chemin := ProjectSettings.globalize_path(DOSSIER + "%s-%s.jpg" % [version[0], vue[0]])
			image.save_jpg(chemin, 0.92)
			print("PHOTO %s %dx%d | rendu %.2f ms GPU, %.2f ms CPU | %d appels de dessin | %d triangles | images %.1f Mo" % [
				chemin, image.get_width(), image.get_height(), gpu / 60.0, cpu / 60.0, appels, triangles, memoire / 1048576.0])
			faites += 1
	print("[%s] %d photos" % ["OK" if faites == VERSIONS.size() * VUES.size() else "ECHEC", faites])
	quit(0)


# Une matière d'essai : ses deux images (couleur ; relief, occlusion et rugosité), compressées.
func _matiere(shader: Shader, nom: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("couleur", _image(nom + ".webp", true))
	m.set_shader_parameter("relief", _image(nom + "_relief.webp", false))
	m.set_shader_parameter("metres_image", MATIERES[nom])
	return m


func _image(fichier: String, srgb: bool) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(BANQUE + fichier))
	var points := image.get_size()
	image.generate_mipmaps()
	var source := Image.COMPRESS_SOURCE_SRGB if srgb else Image.COMPRESS_SOURCE_GENERIC
	var erreur := image.compress(Image.COMPRESS_BPTC, source)
	if erreur != OK:
		erreur = image.compress(Image.COMPRESS_S3TC, source)
	print("IMAGE %s %dx%d, %s, %.2f Mo en mémoire" % [fichier, points.x, points.y,
		"BPTC" if image.get_format() == Image.FORMAT_BPTC_RGBA else ("non compressée" if not image.is_compressed() else "S3TC"),
		image.get_data().size() / 1048576.0])
	return ImageTexture.create_from_image(image)


# Remet la pierre d'origine, puis pose celle de la version : « remparts » sur les remparts et les
# tours, « donjon » sur le donjon et les portes ("" : la pierre d'aujourd'hui).
func _habiller(chateau: Node, remparts: String, donjon: String) -> int:
	for maille: MeshInstance3D in _originales:
		for surface: int in _originales[maille]:
			maille.set_surface_override_material(surface, _originales[maille][surface])
	var compte := 0
	for piece: String in DONJON_PORTES + REMPARTS_TOURS:
		var noeud := chateau.get_node_or_null(piece)
		if noeud == null:
			print("PIECE absente : ", piece)
			continue
		var nom := donjon if piece in DONJON_PORTES else remparts
		for maille: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
			if maille.mesh == null:
				continue
			for surface in maille.mesh.get_surface_count():
				if not (_originales.has(maille) and _originales[maille].has(surface)):
					var avant := maille.get_surface_override_material(surface)
					var dessous := avant if avant != null else maille.mesh.surface_get_material(surface)
					if dessous == null or dessous.resource_path not in PIERRES:
						continue
					if not _originales.has(maille):
						_originales[maille] = {}
					_originales[maille][surface] = avant
				if nom != "":
					maille.set_surface_override_material(surface, _matieres[nom])
				compte += 1
	return compte


# Un point du monde, sa hauteur comptée depuis le terrain.
func _au_sol(point: Vector3) -> Vector3:
	var terrain := current_scene.get_node_or_null("Terrain")
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(point.x, 200.0, point.z), Vector3(point.x, -50.0, point.z), Calques.DECOR)
	var exclus: Array[RID] = []
	for i in 40:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if terrain == null or terrain.is_ancestor_of(touche["collider"]):
			return touche["position"] + Vector3.UP * point.y
		exclus.append(touche["rid"])
	return point
