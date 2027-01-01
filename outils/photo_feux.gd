extends SceneTree
# Essai seulement, jamais fusionné : une image de chaque feu de camp, au ras du sol.
const Cartes := preload("res://scripts/cartes.gd")

func _initialize() -> void:
	_lancer.call_deferred()

func _lancer() -> void:
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	var carte: Node = null
	for i in 3000:
		await physics_frame
		carte = get_first_node_in_group("oeuf_de_la_carte")
		if i > 60 and carte != null and carte._pret:
			break
	for i in 120:
		await physics_frame
	var camera := Camera3D.new()
	camera.fov = 45.0
	current_scene.add_child(camera)
	for couche: Node in root.find_children("*", "CanvasLayer", true, false):
		couche.visible = false
	for i in carte.feux.size():
		var feu: Node3D = carte.feux[i]
		current_scene.get_node("Player").global_position = feu.global_position + Vector3(0.0, 0.3, 14.0)
		var ici := feu.global_position + (Vector3(2.6, 0.9, 2.6) if i == 0 else Vector3(-3.0, 0.9, 1.5))
		camera.global_position = ici
		camera.look_at(feu.global_position + Vector3.UP * 0.2)
		camera.make_current()
		print("feu %d en %s" % [i, feu.global_position])
		for k in 20:
			await physics_frame
		RenderingServer.render_loop_enabled = true
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://feu_%d.jpg" % i, 0.9)
		RenderingServer.render_loop_enabled = false
	quit(0)
