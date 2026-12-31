extends SceneTree
## =============================================================================
## photo.gd — L'épave du nord-ouest en images, dans la carte d'essai
## Hors liste.
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/epave/photo.gd -- planche.jpg
## Quatre vues réunies sur une planche : de loin, comme on arrive ; de trois quarts ; la brèche
## et le fusil, de près ; de haut, avec le sillon. L'interface est cachée. N'écrit que la planche.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(960, 540)
const DESSINEES := 6
## Les vues, dans le repère de l'épave : d'où regarde la caméra, et vers quoi.
const VUES := [
	[Vector3(3.0, 1.7, -24.0), Vector3(0.0, 0.5, 0.0)],
	[Vector3(13.0, 4.5, -11.0), Vector3(0.0, 0.0, 0.0)],
	[Vector3(0.6, 2.4, -4.6), Vector3(-0.3, 0.2, -1.4)],
	[Vector3(-30.0, 22.0, -14.0), Vector3(-10.0, 0.0, 0.0)],
]

var _sortie := "planche.jpg"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_sortie = mots[0]
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var carte := current_scene
	for i in 120:
		await physics_frame
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for calque: CanvasLayer in carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var epave: Node3D = carte.get_node_or_null("Essais/Epave")
	if epave == null:
		print("ECHEC : pas d'épave sur la carte d'essai")
		quit(1)
		return
	var joueur: Node3D = carte.get_node("Player")
	joueur.global_position = epave.to_global(Vector3(0.0, 1.0, -9.0))
	var camera := Camera3D.new()
	camera.fov = 60.0
	carte.add_child(camera)
	camera.make_current()
	var planche := Image.create(TAILLE.x * 2, TAILLE.y * 2, false, Image.FORMAT_RGB8)
	for i in VUES.size():
		camera.global_position = epave.to_global(VUES[i][0])
		camera.look_at(epave.to_global(VUES[i][1]))
		camera.make_current()
		for j in DESSINEES:
			await process_frame
		await RenderingServer.frame_post_draw
		var vue := root.get_texture().get_image()
		vue.convert(Image.FORMAT_RGB8)
		vue.resize(TAILLE.x, TAILLE.y)
		planche.blit_rect(vue, Rect2i(Vector2i.ZERO, TAILLE), Vector2i((i % 2) * TAILLE.x, (i / 2) * TAILLE.y))
	var erreur := planche.save_jpg(_sortie, 0.88)
	print("%s : %s" % [_sortie, "ok" if erreur == OK else "erreur %d" % erreur])
	quit(0 if erreur == OK else 1)
