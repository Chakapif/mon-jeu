extends SceneTree
## =============================================================================
## photos_osric.gd — Osric sur son trône, de près et à distance de jeu
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/poseur/photos_osric.gd -- dossier
## Trois vues, dans la grande salle de la Forteresse du Nord (carte d'essai) :
##   1-pres    de face, à 3 m, à hauteur d'homme ;
##   2-trois-quarts  de trois quarts, à 4 m ;
##   3-loin    depuis la porte, à 12 m.
## N'écrit que ces images, et une ligne par image.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 4

var _dossier := "photos"
var _scene: Node
var _joueur: CharacterBody3D
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	_joueur.get_node("CombatJoueur").intouchable = true
	var osric: Node3D = get_first_node_in_group(&"osric")
	if osric == null:
		print("pas d'Osric sur la carte")
		quit(1)
		return
	_cacher_l_interface()
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_scene.add_child(_camera)
	_camera.current = true
	var devant := osric.global_basis.z
	var cote := osric.global_basis.x
	var o := osric.global_position
	_joueur.global_position = o + devant * 6.0 + Vector3.DOWN * 0.8
	await _attendre(1.5)

	_viser(o + devant * 3.0 + Vector3.UP * 0.75, o + Vector3.UP * 0.35)
	await _prendre("1-pres")
	_viser(o + devant * 3.2 + cote * 2.4 + Vector3.UP * 0.9, o + Vector3.UP * 0.35)
	await _prendre("2-trois-quarts")
	_viser(o + devant * 12.0 + Vector3.UP * 0.8, o + Vector3.UP * 0.3)
	await _prendre("3-loin")
	quit()


func _viser(de: Vector3, vers: Vector3) -> void:
	_camera.look_at_from_position(de, vers)


func _cacher_l_interface() -> void:
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false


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
	RenderingServer.render_loop_enabled = false
