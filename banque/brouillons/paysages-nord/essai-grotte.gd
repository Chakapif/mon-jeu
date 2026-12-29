extends SceneTree
## La caverne au lac dans la carte du Nord. Sans carte graphique : aucune mesure.
const Monde := preload("res://scripts/monde/monde.gd")
# lieu, nom, œil dans son repère (x, hauteur au-dessus du sol, z), point visé (hauteur depuis le lieu)
const VUES := [["caverne_au_lac", "caverne-1-dehors", Vector3(6, 1.7, 46), Vector3(0, 6, 8)], ["caverne_au_lac", "caverne-2-bouche", Vector3(0.5, 1.7, 29), Vector3(0.5, 3, 8)],
	["caverne_au_lac", "caverne-3-seuil", Vector3(1, 2.9, 11), Vector3(1.2, 4.4, -16)], ["caverne_au_lac", "caverne-4-salle", Vector3(-4, 3.1, 4), Vector3(2.5, 4.5, -18)],
	["caverne_au_lac", "caverne-5-du-fond", Vector3(-9, 3.1, -14), Vector3(3, 3.5, 6)], ["caverne_au_lac", "caverne-6-plafond", Vector3(-3, 3, 2), Vector3(3, 14, -12)], ["caverne_au_lac", "caverne-7-du-ciel", Vector3(0, 45, 60), Vector3(0, 5, -8)]]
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
	# Le héros entre à pied, tout droit : on note où il s'arrête.
	var grotte := current_scene.get_node("Lieux/caverne_au_lac") as Node3D
	var joueur := get_first_node_in_group("joueur") as CharacterBody3D
	var espace := joueur.get_world_3d().direct_space_state
	for z in range(24, -26, -4):
		var ligne := "GROTTE z %3d :" % z
		for x in range(-12, 13, 4):
			var p := grotte.global_position + Vector3(x, 3.0, z)
			var bas := espace.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3(0, -8, 0), 1))
			var haut := espace.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3(0, 30, 0), 1))
			ligne += " %s/%s" % ["%.1f" % (bas.position.y - p.y + 3.0) if bas else "--", "%.0f" % (haut.position.y - p.y + 3.0) if haut else "ciel"]
		print(ligne)
	for v: Array in VUES:
		var lieu := current_scene.get_node("Lieux/" + v[0]) as Node3D
		var oeil := lieu.to_global(v[2])
		oeil.y = maxf(Monde.hauteur("nord", oeil.x, oeil.z), -0.6) + v[2].y
		cam.global_position = oeil
		cam.look_at(lieu.to_global(v[3]))
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://photos_grotte/" + v[1] + ".jpg", 0.9)
		print("PHOTO ", v[1])
	quit()
