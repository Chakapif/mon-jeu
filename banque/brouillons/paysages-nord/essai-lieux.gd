extends SceneTree
## Le col et le canyon dans la carte du Nord. Sans carte graphique : aucune mesure.
const Monde := preload("res://scripts/monde/monde.gd")
# lieu, nom, œil dans son repère (x, hauteur au-dessus du sol, z), point visé (hauteur depuis le lieu)
const VUES := [["col_enneige", "col-1-arrivee", Vector3(0.5, 1.7, 34), Vector3(-1, 6, -20)], ["col_enneige", "col-2-dedans", Vector3(0, 1.7, 8), Vector3(4, 5, -40)],
	["col_enneige", "col-3-retour", Vector3(6, 1.7, -30), Vector3(0, 3, 20)], ["col_enneige", "col-4-loin", Vector3(8, 1.7, 75), Vector3(0, 12, -20)],
	["canyon_de_lave", "canyon-1-entree", Vector3(0, 1.7, 52), Vector3(3, 3, 0)], ["canyon_de_lave", "canyon-2-milieu", Vector3(-0.5, 1.7, 14), Vector3(4, 3.5, -50)],
	["canyon_de_lave", "canyon-3-sortie", Vector3(0, 1.7, -40), Vector3(6, 14, -400)], ["canyon_de_lave", "canyon-4-haut", Vector3(-6, 40, 85), Vector3(6, 0, -20)]]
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
		var lieu := current_scene.get_node("Lieux/" + v[0]) as Node3D
		var oeil := lieu.to_global(v[2])
		oeil.y = maxf(Monde.hauteur("nord", oeil.x, oeil.z), -0.6) + v[2].y
		cam.global_position = oeil
		cam.look_at(lieu.to_global(v[3]))
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://photos_lieux/" + v[1] + ".jpg", 0.9)
		print("PHOTO ", v[1])
	quit()
