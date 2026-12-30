extends SceneTree
## =============================================================================
## photo_camp.gd — Le camp de l'ouest en images, dans le jeu (points_tenus.gd)
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_camp.gd -- dossier
## Quatre vues, puis une planche qui les réunit (dossier/planche.jpg) : le camp tenu de près,
## sa fumée de loin, un guetteur qui sonne l'alerte, le camp pris (bannière au sol).
## Rien n'est dessiné pendant la mise en place : seulement DESSINEES images avant chaque photo.

const PointsTenus := preload("res://scripts/points_tenus.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1600, 900)
const DESSINEES := 4

var _dossier := "photos_camp"
var _scene: Node
var _joueur: CharacterBody3D
var _points: Node3D
var _camp: Dictionary
var _camera: Camera3D
var _photos: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("camps", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	await _attendre(3.0)
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	p.invulnerable = true
	_points = get_first_node_in_group(PointsTenus.GROUPE)
	_camp = _points.camps[0]
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_scene.add_child(_camera)
	_camera.make_current()

	# Le héros à l'écart, à l'est : les ennemis du camp existent, sans le voir.
	_aller(36.0, 2.0)
	await _attendre(3.0)
	_viser(Vector3(19.0, 5.5, 9.0), Vector3(-2.0, 0.8, 0.0))
	await _prendre("1-camp-tenu")
	_viser(Vector3(130.0, 14.0, 30.0), Vector3(0.0, 8.0, 0.0))
	await _prendre("2-fumee-de-loin")

	_aller(26.0, -5.0)
	var guetteur: CharacterBody3D = get_first_node_in_group("postes_ennemis").noeud_de("camp_ouest_0")
	for i in 120:
		if _camp["cor"] >= 0.0:
			break
		await physics_frame
	await _attendre(0.8)
	if guetteur != null:
		var g := guetteur.global_position - _centre()
		_viser(g + Vector3(5.0, 2.2, 4.0), g + Vector3(0.0, 1.6, 0.0))
	await _prendre("3-guetteur-sonne")

	_aller(36.0, 2.0)
	var chef: CharacterBody3D = get_first_node_in_group("postes_ennemis").noeud_de("camp_ouest_8")
	if chef != null:
		chef.subir_degats(99999999)
	await _attendre(4.0)
	_viser(Vector3(4.5, 2.6, 6.5), Vector3(-2.6, 1.0, -0.5))  # la bannière tombée, le coffre, le foyer éteint
	await _prendre("4-camp-pris")
	_planche()
	quit()


func _centre() -> Vector3:
	return _camp["centre_3d"]


# Le héros à x et z mètres du centre du camp.
func _aller(x: float, z: float) -> void:
	_joueur.global_position = _points._place(_camp, x, z) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


# La caméra, depuis le centre du camp : d'où, et vers où.
func _viser(depuis: Vector3, vers: Vector3) -> void:
	_camera.global_position = _centre() + depuis
	_camera.look_at(_centre() + vers)
	_camera.reset_physics_interpolation()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	if erreur == OK:
		_photos.append(chemin)
	RenderingServer.render_loop_enabled = false


# Les photos deux par deux, à moitié de leur taille.
func _planche() -> void:
	var moitie := TAILLE / 2
	var planche := Image.create(moitie.x * 2, moitie.y * 2, false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var photo := Image.load_from_file(_photos[i])
		photo.convert(Image.FORMAT_RGB8)
		photo.resize(moitie.x, moitie.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, moitie), Vector2i(i % 2 * moitie.x, i / 2 * moitie.y))
	var chemin := _dossier.path_join("planche.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.88) == OK else "erreur"])
