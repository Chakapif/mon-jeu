extends SceneTree
## Le pic et le volcan dans la carte du Nord, d'où le joueur passe ; avec et sans le dôme. Sans carte graphique : aucune mesure.
const Monde := preload("res://scripts/monde/monde.gd")
# nom, x, z, hauteur de l'œil, point visé, dôme allumé
const VUES := [["pic-lac", -158, 74, 1.7, Vector3(-170, 90, -1030), true], ["pic-lac-sans-dome", -158, 74, 1.7, Vector3(-170, 90, -1030), false],
	["pic-gue", -168, -62, 1.7, Vector3(-170, 110, -1030), true], ["volcan-depart", -170, 262, 1.7, Vector3(-1432, 120, 334), true],
	["volcan-route", -470, 2, 1.7, Vector3(-1432, 120, 334), true], ["volcan-cote", -560, 22, 1.7, Vector3(-1432, 130, 334), true],
	["volcan-cote-sans-dome", -560, 22, 1.7, Vector3(-1432, 130, 334), false], ["volcan-phare", -572, 172, 3, Vector3(-1432, 120, 334), true]]
var cam := Camera3D.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai+mondes/nord")
	for nom in ["vagues", "terminal", "tout_perdu_a_la_mort"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file("res://scenes/mondes/nord.tscn")
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path.ends_with("nord.tscn"):
			break
	for i in 60:
		await physics_frame
	(get_first_node_in_group("joueur").get_node("CombatJoueur")).intouchable = true
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	cam.fov = 70.0
	cam.far = root.get_camera_3d().far
	current_scene.add_child(cam)
	cam.make_current()
	for v: Array in VUES:
		cam.global_position = Vector3(v[1], maxf(Monde.hauteur("nord", v[1], v[2]), -0.6) + v[3], v[2])
		cam.look_at(v[4])
		for d in get_nodes_in_group("dome_magique"):
			d.visible = v[5]
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://photos_horizon/" + v[0] + ".jpg", 0.9)
		print("PHOTO ", v[0])
	quit()
