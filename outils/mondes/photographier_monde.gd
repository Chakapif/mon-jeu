extends SceneTree
## =============================================================================
## photographier_monde.gd — Images d'un autre monde, sans ouvrir la carte ni jouer
## =============================================================================
##   godot --path . -s res://outils/mondes/photographier_monde.gd -- <monde> <dossier> <vue>…
## Une vue : nom:x,h,z:vers_x,vers_h,vers_z[:angle] ; h est la hauteur au-dessus du sol.
## Il faut un écran (filmer sur le PC, ou l'écran virtuel du serveur).

const TAILLE := Vector2i(1280, 720)


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var recus := OS.get_cmdline_user_args()
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/mondes.json"))[recus[0]]
	root.size = TAILLE
	var monde: Node3D = load(fiche["scene"]).instantiate()
	root.add_child(monde)
	if monde.get("navigation") != null:
		monde.navigation.process_mode = Node.PROCESS_MODE_DISABLED  # les chemins ne servent pas à une image
	print("monde prêt en %.1f s" % (Time.get_ticks_msec() / 1000.0))
	var camera := Camera3D.new()
	camera.environment = load(fiche["ambiance"]).duplicate()
	camera.far = 900.0
	monde.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(recus[1])
	for vue in recus.slice(2):
		var bouts := vue.split(":")
		var d_ou := _point(monde, bouts[1])
		camera.fov = float(bouts[3]) if bouts.size() > 3 else 60.0
		camera.look_at_from_position(monde.to_global(d_ou), monde.to_global(_point(monde, bouts[2])))
		if monde.has_node("Neige"):
			monde.get_node("Neige").global_position = camera.global_position + Vector3.UP * 6.0
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var chemin := recus[1].path_join(bouts[0] + ".png")
		root.get_texture().get_image().save_png(chemin)
		print("%s : %.1f s, %d triangles, %d appels" % [chemin, Time.get_ticks_msec() / 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()


func _point(monde: Node3D, texte: String) -> Vector3:
	var n := texte.split_floats(",")
	var sol: float = monde.terrain.hauteur(n[0], n[2]) if monde.get("terrain") != null else 0.0
	return Vector3(n[0], sol + n[1], n[2])
