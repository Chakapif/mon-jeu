extends SceneTree
## Le pic dans la carte du Nord, vu d'où le joueur passe. Dessiné sans carte graphique : aucune mesure.
const Monde := preload("res://scripts/monde/monde.gd")
const VUES := [["01-depart-nord", -170, 262, 1.7, -170, 60, -1030], ["02-depart-arbre-monde", -170, 262, 1.7, -330, 70, -236],
	["03-lac", -158, 74, 1.7, -170, 90, -1030], ["04-forteresse", -60, 150, 1.7, 20, 60, -300],
	["05-gue", -168, -62, 1.7, -170, 110, -1030], ["06-du-ciel", -170, 480, 160, -170, 60, -700]]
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
	var joueur := get_first_node_in_group("joueur") as Node3D
	joueur.get_node("CombatJoueur").intouchable = true
	joueur.camera_rig.global_rotation.y = 0.0
	print("PIC posé : ", current_scene.get_node_or_null("Lieux/pic_glace"), " portée caméra ", root.get_camera_3d().far)
	for i in 5:
		await process_frame
	await _photo("00-en-jouant")
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	cam.fov = 70.0
	current_scene.add_child(cam)
	cam.make_current()
	for v: Array in VUES:
		cam.global_position = Vector3(v[1], maxf(Monde.hauteur("nord", v[1], v[2]), -0.6) + v[3], v[2])
		cam.look_at(Vector3(v[4], v[5], v[6]))
		for i in 6:
			await process_frame
		await _photo(v[0])
	quit()


func _photo(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://photos_pic/" + nom + ".jpg", 0.9)
	print("PHOTO ", nom)
