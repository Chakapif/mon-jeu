extends SceneTree
## =============================================================================
## photo_lanterne.gd — La lanterne d'une porte de la maison, l'ancienne puis la nouvelle
## =============================================================================
##   godot --path . --resolution 960x540 -s res://outils/remplacements/photo_lanterne.gd -- <dossier> <ancienne> <nouvelle>
## Sur la carte d'essai, contre un pan de planches devant le héros, la lanterne que pose habits_maison.gd
## avec le modèle <ancienne> (« avant »), puis <nouvelle> (« apres »), à la même place et à la même heure :
## lanterne_avant.jpg, lanterne_apres.jpg, et les comptes dans <dossier>/lanterne_mesure.json.

const Habits := preload("res://scripts/habits_maison.gd")
const CARTE := "res://scenes/essai.tscn"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	var dossier: String = a[0]
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == CARTE and current_scene.is_node_ready():
			break
	for i in 120:
		await process_frame
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var joueur := get_first_node_in_group("joueur") as Node3D
	var ici := joueur.global_position + Vector3(0, 0, -3.0)
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Habits.REGLAGES))
	var mur := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = Vector3(2.4, 3.2, 0.2)
	mur.mesh = boite
	mur.material_override = Habits.new(reglages, reglages["ensemble"]).matiere("planches")
	current_scene.add_child(mur)
	mur.global_position = ici + Vector3(0, 1.6, 0.1)  # sa face au héros en z = ici.z
	var cam := Camera3D.new()
	cam.fov = 45.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	cam.look_at_from_position(ici + Vector3(0.55, 2.0, -1.3), ici + Vector3(0, 2.2, 0))
	cam.make_current()
	var resultat := {}
	for temps: String in ["avant", "apres"]:
		reglages["lanterne"]["modele"] = a[1] if temps == "avant" else a[2]
		var lanterne: Node3D = Habits.new(reglages, reglages["ensemble"]).lanterne()
		current_scene.add_child(lanterne)
		lanterne.global_position = ici + Vector3(0, 2.45, 0)
		for i in 30:
			await process_frame
		var m := await _mesurer(20)
		resultat[temps] = m
		print("MESURE %s %s %s" % [temps, a[1] if temps == "avant" else a[2], JSON.stringify(m)])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(dossier.path_join("lanterne_%s.jpg" % temps), 0.9)
		lanterne.queue_free()
		await process_frame
	var f := FileAccess.open(dossier.path_join("lanterne_mesure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(resultat, "\t"))
	f.close()
	print("MESURE finie")
	quit()


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var cles := {
		"appels": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
	}
	for i in n:
		await process_frame
		for k: String in cles:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(cles[k][0], cles[k][1])
	var m := {}
	for k: String in somme:
		m[k] = roundi(somme[k] / n)
	return m
