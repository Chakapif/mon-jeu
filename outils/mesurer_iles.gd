extends SceneTree
## Coût d'affichage des îles volantes, avec et sans, depuis le départ et près
## du lac. À lancer avec une vraie carte graphique (pas en --headless) :
##   Godot --path . --disable-vsync -s res://outils/mesurer_iles.gd
## Mesure aussi l'image la plus longue quand les îles surgissent en cours de
## partie. Avec "-- --drapeau=<fichier>", la fenêtre attend ce fichier avant de
## rien charger (le temps de la déplacer), et renonce après 20 s.

const IMAGES := 300
## [nom, position du joueur, point regardé]
const VUES := [
	["depuis le départ", Vector3(0, 0.2, 0), Vector3(100, 10, -105)],
	["près du lac", Vector3(65, 1.0, -75), Vector3(115, 15, -120)],
]


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--drapeau="):
			DisplayServer.window_set_title("MESURE-ILES")
			var limite := Time.get_ticks_msec() + 20000
			while not FileAccess.file_exists(arg.trim_prefix("--drapeau=")):
				if Time.get_ticks_msec() > limite:
					quit(3)
					return
				await process_frame
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	iles.au_chargement = false
	scene.add_child(iles)  # avant, comme sur la carte d'essai : préchauffage compris
	root.add_child(scene)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 800.0
	scene.add_child(camera)
	var joueur: Node3D = scene.get_node("Player")
	# D'abord l'apparition en pleine partie, vue du bord du lac : les nouveaux
	# matériaux se compilent à ce moment-là.
	joueur.global_position = VUES[1][1]
	camera.global_position = VUES[1][1] + Vector3.UP * 3.0
	camera.look_at(VUES[1][2])
	camera.make_current()
	for i in 600:
		await process_frame
	var debut_total := Time.get_ticks_usec()
	var avant := debut_total
	var pire := 0
	var images := 0
	iles.faire_surgir()
	for i in 40:
		await process_frame
		var maintenant := Time.get_ticks_usec()
		pire = maxi(pire, maintenant - avant)
		avant = maintenant
		if iles.presentes and images == 0:
			images = i + 1
			print("apparition : %d images, %.0f ms" % [images, (maintenant - debut_total) / 1000.0])
	print("apparition : image la plus longue %.1f ms" % (pire / 1000.0))
	for vue in VUES:
		joueur.global_position = vue[1]
		camera.global_position = vue[1] + Vector3.UP * 3.0
		camera.look_at(vue[2])
		camera.make_current()
		for avec in [false, true]:
			iles.visible = avec
			for i in 60:
				await process_frame
			var debut := Time.get_ticks_usec()
			for i in IMAGES:
				await process_frame
			print("%s, %s les îles : %.2f ms par image, %d appels de dessin, %d triangles" % [
				vue[0], "avec" if avec else "sans", (Time.get_ticks_usec() - debut) / 1000.0 / IMAGES,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
