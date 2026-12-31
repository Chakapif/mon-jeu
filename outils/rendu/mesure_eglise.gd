extends SceneTree
## =============================================================================
## mesure_eglise.gd — Ce que coûte l'église noire, dehors, dans la nef et au départ
## =============================================================================
##   godot --path . --resolution 960x508 --rendering-method gl_compatibility \
##         -s res://outils/rendu/mesure_eglise.gd -- <dossier>
## Trois vues (dehors en (36 ; 4 ; -162), nef en (55 ; 5 ; -169), départ), chacune quatre fois :
## tout, sans l'église (cachée, arrêtée), sans ses lumières, sans les Veillés. Une ligne
## « EGLISE » par mesure : appels de dessin, objets, triangles (vus et ombres), temps des scripts et
## de la physique, lumières de l'église (avec ombre). Rien n'est changé dans le jeu.

const CARTE := "res://scenes/essai.tscn"

var _cam: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var dossier := OS.get_cmdline_user_args()[0]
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
	var eglise := _par_script(carte, "lieux/eglise/eglise.gd")
	if eglise == null:
		print("EGLISE absente")
		quit(1)
		return
	print("EGLISE trouvée : %s en %s" % [carte.get_path_to(eglise), eglise.global_position])
	var lumieres: Array = eglise.find_children("*", "Light3D", true, false)
	var veilles: Array = eglise.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and n.get_script().resource_path.ends_with("lieux/eglise/veille.gd"))
	var ombres := lumieres.filter(func(l: Light3D) -> bool: return l.shadow_enabled).size()
	var geo := eglise.find_children("*", "GeometryInstance3D", true, false).size()
	print("EGLISE %d lumières (%d avec ombre), %d Veillés, %d objets à dessiner, %d nœuds" % [
		lumieres.size(), ombres, veilles.size(), geo, eglise.find_children("*", "", true, false).size()])
	for l: Light3D in lumieres:
		print("EGLISE lumière %s : portée %.1f, ombre %s, énergie %.2f" % [eglise.get_path_to(l), l.get("omni_range") if l is OmniLight3D else l.get("spot_range"), l.shadow_enabled, l.light_energy])
	_cam = Camera3D.new()
	var jeu_cam := root.get_camera_3d()
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
	carte.add_child(_cam)
	_cam.make_current()
	var vues := {
		"dehors": [Vector3(36, 4, -162), eglise.global_position + Vector3.UP * 3.0],
		"nef": [Vector3(55, 5, -169), Vector3(62, 3, -169)],
		"depart": [depart + Vector3(0, 3.2, 6), depart + Vector3(0, 1.2, -10)],
	}
	for nom: String in vues:
		joueur.global_position = vues[nom][0] + Vector3(0, -3, 2)
		_cam.look_at_from_position(vues[nom][0], vues[nom][1])
		for cas in ["tout", "sans_eglise", "sans_lumieres", "sans_veilles"]:
			eglise.visible = cas != "sans_eglise"
			eglise.process_mode = Node.PROCESS_MODE_DISABLED if cas == "sans_eglise" else Node.PROCESS_MODE_INHERIT
			for l: Light3D in lumieres:
				l.visible = cas != "sans_lumieres"
			for v: Node3D in veilles:
				v.visible = cas != "sans_veilles"
				v.process_mode = Node.PROCESS_MODE_DISABLED if cas == "sans_veilles" else Node.PROCESS_MODE_INHERIT
			await _images(12)
			var m := await _mesurer(20)
			print("EGLISE %s %s %s" % [nom, cas, JSON.stringify(m)])
			if cas == "tout":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(dossier.path_join("eglise_%s.jpg" % nom), 0.85)
	print("EGLISE finie")
	quit()


func _par_script(carte: Node, fin: String) -> Node3D:
	for n in carte.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path.ends_with(fin):
			return n
	return null


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var cles := {
		"appels": RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME,
		"objets": RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME,
		"triangles": RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME,
	}
	var vues := {
		"appels_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"objets_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME],
		"triangles_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"objets_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_OBJECTS_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
	}
	var temps := {"scripts_ms": Performance.TIME_PROCESS, "physique_ms": Performance.TIME_PHYSICS_PROCESS}
	for i in n:
		await process_frame
		for k: String in cles:
			somme[k] = somme.get(k, 0.0) + RenderingServer.get_rendering_info(cles[k])
		for k: String in vues:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(vues[k][0], vues[k][1])
		for k: String in temps:
			somme[k] = somme.get(k, 0.0) + Performance.get_monitor(temps[k]) * 1000.0
	var m := {}
	for k: String in somme:
		m[k] = snappedf(somme[k] / n, 0.01)
	m["memoire_images_mio"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1)
	m["memoire_tampons_mio"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, 0.1)
	m["noeuds"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	m["ennemis"] = get_nodes_in_group("ennemis").size()
	return m


