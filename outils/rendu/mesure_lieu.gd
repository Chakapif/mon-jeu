extends SceneTree
## =============================================================================
## mesure_lieu.gd — Ce que coûte un lieu de la carte d'essai, vu du départ et de la cour
## =============================================================================
##   godot --path . --resolution 960x508 --rendering-method gl_compatibility \
##         -s res://outils/rendu/mesure_lieu.gd -- <dossier> lieux/duelliste_du_pont.gd [vieille_bete.gd]
## Pour chaque script donné (la fin de son chemin), le nœud de la carte qui le porte. Deux vues : le
## départ du héros, et la cour du château (assauts.json). Chacune deux fois : tout, puis sans ces lieux
## (cachés et arrêtés). Une ligne « LIEU » par mesure, comme mesure_eglise.gd : appels de dessin,
## objets, triangles vus et dans les ombres, temps des scripts et de la physique. Rien n'est changé.

const CARTE := "res://scenes/essai.tscn"

var _cam: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	var dossier := mots[0]
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(90)
	var carte := current_scene
	var joueur: Node3D = carte.get_node("Player")
	var depart := joueur.global_position
	root.get_node("Joueur").personnage.immortel = true
	var lieux: Array[Node3D] = []
	for fin: String in mots.slice(1):
		var lieu := _par_script(carte, fin)
		print("LIEU %s : %s" % [fin, "absent" if lieu == null else "%s en %s, %d objets à dessiner" % [
			carte.get_path_to(lieu), lieu.global_position.snappedf(0.1), lieu.find_children("*", "GeometryInstance3D", true, false).size()]])
		if lieu != null:
			lieux.append(lieu)
	_cam = Camera3D.new()
	var jeu_cam := root.get_camera_3d()
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
	carte.add_child(_cam)
	_cam.make_current()
	var cour: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/assauts.json"))["chateau"]["cour"]
	var milieu := Vector3((cour[0] + cour[2]) * 0.5, 0.0, (cour[1] + cour[3]) * 0.5)
	milieu.y = _sol(milieu)
	var vues := {
		"depart": [depart + Vector3(0, 3.2, 6), depart + Vector3(0, 1.2, -10)],
		"cour": [milieu + Vector3(0, 3.2, 6), milieu + Vector3(0, 1.2, -10)],
	}
	for nom: String in vues:
		joueur.global_position = vues[nom][0] + Vector3(0, -3, 2)
		_cam.look_at_from_position(vues[nom][0], vues[nom][1])
		for cas in ["tout", "sans"]:
			for lieu in lieux:
				lieu.visible = cas == "tout"
				lieu.process_mode = Node.PROCESS_MODE_INHERIT if cas == "tout" else Node.PROCESS_MODE_DISABLED
			await _images(30)
			var m := await _mesurer(30)
			print("LIEU %s %s %s" % [nom, cas, JSON.stringify(m)])
			if cas == "tout":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(dossier.path_join("lieu_%s.jpg" % nom), 0.85)
	print("LIEU fini")
	quit()


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var vues := {
		"triangles_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"appels_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"objets_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME],
	}
	var temps := {"scripts_ms": Performance.TIME_PROCESS, "physique_ms": Performance.TIME_PHYSICS_PROCESS}
	for i in n:
		await process_frame
		for k: String in vues:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(vues[k][0], vues[k][1])
		for k: String in temps:
			somme[k] = somme.get(k, 0.0) + Performance.get_monitor(temps[k]) * 1000.0
	var m := {}
	for k: String in somme:
		m[k] = snappedf(somme[k] / n, 0.01)
	return m


func _sol(point: Vector3) -> float:
	var espace := root.get_world_3d().direct_space_state
	var vu := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 300.0, point + Vector3.DOWN * 100.0))
	return vu["position"].y if not vu.is_empty() else 0.0


func _par_script(carte: Node, fin: String) -> Node3D:
	for n in carte.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path.ends_with(fin):
			return n
	return null


func _images(n: int) -> void:
	for i in n:
		await process_frame
