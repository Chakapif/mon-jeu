extends SceneTree
## La caverne dans la carte du Nord : dehors, au seuil, dedans. Dessinée sans carte graphique : aucune mesure.
## Le héros y entre à pied, tout droit puis vers la salle : on note où il arrive et à quelle hauteur.
const Monde := preload("res://scripts/monde/monde.gd")
const LIEU := Vector2(-60, -371)
# nom, place de l'œil dans le repère de la caverne (x, hauteur, z), point visé
const VUES := [["01-du-chemin", Vector3(6, 2.0, 46), Vector3(0, 6, 10)], ["02-devant", Vector3(-2, 1.8, 27), Vector3(-0.5, 3.4, 10)],
	["03-couloir", Vector3(-1.6, 2.6, 13.5), Vector3(0.6, 3.2, -4)], ["04-salle", Vector3(-1.2, 3.4, 5.5), Vector3(4, 4.2, -9)],
	["05-du-fond", Vector3(-6, 3.4, -8), Vector3(3, 3.6, 6)], ["06-plafond", Vector3(-5, 2.9, 1), Vector3(3, 9, -5)]]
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
	var lieu := current_scene.get_node("Lieux/caverne_nord") as Node3D
	var o := lieu.global_position
	print("CAVERNE posée en ", o, ", sol du terrain ", Monde.hauteur("nord", LIEU.x, LIEU.y), ", au fond ", Monde.hauteur("nord", LIEU.x, LIEU.y - 19), ", à l'entrée ", Monde.hauteur("nord", LIEU.x, LIEU.y + 19))
	print("CAVERNE corps : ", lieu.find_children("*", "StaticBody3D", true, false).size())
	var joueur := get_first_node_in_group("joueur") as CharacterBody3D
	joueur.get_node("CombatJoueur").intouchable = true
	# Le sol et le plafond, par des rayons, sur la grille de la salle.
	var espace := joueur.get_world_3d().direct_space_state
	for z in range(18, -16, -3):
		var ligne := "CAVERNE z %3d :" % z
		for x in range(-12, 13, 3):
			var q := PhysicsRayQueryParameters3D.create(o + Vector3(x, 3.6, z), o + Vector3(x, -3, z), 1)
			var bas := espace.intersect_ray(q)
			q = PhysicsRayQueryParameters3D.create(o + Vector3(x, 3.6, z), o + Vector3(x, 30, z), 1)
			var haut := espace.intersect_ray(q)
			ligne += " %s/%s" % ["%.1f" % (bas.position.y - o.y) if bas else "--", "%.0f" % (haut.position.y - o.y) if haut else "ciel"]
		print(ligne)
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	cam.fov = 70.0
	current_scene.add_child(cam)
	cam.make_current()
	joueur.global_position = o + Vector3(-3.4, 2.4, 2.5)
	joueur.velocity = Vector3.ZERO
	for i in 20:
		await physics_frame
	print("CAVERNE héros debout en ", joueur.global_position - o, " au sol : ", joueur.is_on_floor())
	for v: Array in VUES:
		var oeil: Vector3 = o + v[1]
		if v[1].z > 19.0:
			oeil.y = Monde.hauteur("nord", oeil.x, oeil.z) + v[1].y
		cam.global_position = oeil
		cam.look_at(o + v[2])
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://photos_pic/caverne-" + v[0] + ".jpg", 0.9)
		print("PHOTO ", v[0])
	quit()
