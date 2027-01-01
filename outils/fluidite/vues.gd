extends SceneTree
## vues.gd -- <dossier> : la carte d'essai figée, mêmes endroits, à l'œil nu puis avec l'air de la longue-vue. Pour comparer deux versions.
const VUES := {"cour": [Vector3(80, 4, 3), Vector3(98, 1.5, 6)], "depart": [Vector3(-20, 4.5, 192), Vector3(-20, 2.5, 168)], "nord": [Vector3(-75, 5, -180), Vector3(-75, 4, -215)]}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var dossier := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn" or not current_scene.is_node_ready():
		await process_frame
	await process_frame
	while get_nodes_in_group("prechauffage").any(func(n: Node) -> bool: return n is CanvasLayer):
		await process_frame
	var jeu := root.get_camera_3d()
	print("VUES caméra du jeu rendue : %s ; reste du préchauffage : %s" % [jeu != null and current_scene.get_node("Player").is_ancestor_of(jeu), current_scene.has_node("PrechauffageMatieres")])
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for c: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	for i in 20:
		await process_frame
	paused = true
	Engine.time_scale = 0.0
	var loupe: Node = null
	for n in current_scene.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://scripts/longue_vue.gd":
			loupe = n
	var monde := current_scene.get_node("WorldEnvironment") as WorldEnvironment
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.far = 2000.0
	root.add_child(cam)
	cam.make_current()
	for vue: String in VUES:
		for sans: bool in [false, true]:
			cam.environment = null
			if sans:
				cam.environment = monde.environment.duplicate()
				if loupe.has_method("_vider_la_brume"):
					loupe._vider_la_brume(cam.environment)
				else:
					cam.environment.fog_enabled = false
			cam.look_at_from_position(VUES[vue][0], VUES[vue][1])
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s%s.png" % [dossier, vue, "-longue-vue" if sans else ""])
			print("VUES %s, %s" % [vue, "longue-vue" if sans else "à l'œil nu"])
	quit()
