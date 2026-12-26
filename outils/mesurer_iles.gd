extends SceneTree
## Coût d'affichage des îles volantes, avec et sans, depuis le départ et près
## du lac. À lancer avec une vraie carte graphique (pas en --headless) :
##   Godot --path . --disable-vsync -s res://outils/mesurer_iles.gd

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
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	scene.add_child(iles)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 800.0
	scene.add_child(camera)
	var joueur: Node3D = scene.get_node("Player")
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
