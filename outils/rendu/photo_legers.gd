extends SceneTree
## =============================================================================
## photo_legers.gd — L'herbe et le sol, d'origine puis allégés : deux photos, même vue
## =============================================================================
##   godot --path . --resolution 640x338 --rendering-method gl_compatibility \
##         -s res://outils/rendu/photo_legers.gd -- <dossier> [avant|legers]
## Carte d'essai, au départ, la caméra à hauteur de jeu. « legers » : les systèmes
## herbe_legere et sol_leger allumés avant d'ouvrir la carte. Une photo, <dossier>/<choix>.jpg,
## et les comptes de l'image (appels, triangles) en une ligne « LEGERS ».

const CARTE := "res://scenes/essai.tscn"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	var dossier: String = mots[0] if not mots.is_empty() else "/tmp/photo_legers"
	var choix: String = mots[1] if mots.size() > 1 else "avant"
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for nom: String in ["herbe_legere", "sol_leger"]:
		Catalogue.forcer_systeme(nom, choix == "legers")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	for i in 120:
		await process_frame
	var carte := current_scene as Node3D
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var joueur: Node3D = carte.get_node("Player")
	var cam := Camera3D.new()
	var jeu_cam := root.get_camera_3d()
	if jeu_cam != null:
		cam.fov = jeu_cam.fov
		cam.far = jeu_cam.far
	carte.add_child(cam)
	cam.make_current()
	var ici := joueur.global_position
	cam.look_at_from_position(ici + Vector3(0, 3.2, 6), ici + Vector3(0, 1.2, -10))
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(dossier.path_join(choix + ".jpg"), 0.92)
	print("LEGERS %s appels %d triangles %d" % [choix,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
