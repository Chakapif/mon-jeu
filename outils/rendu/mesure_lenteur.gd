extends SceneTree
## =============================================================================
## mesure_lenteur.gd — Ce que la carte d'essai donne à dessiner, au château (88 ; 5)
## =============================================================================
##   godot --path . --resolution 960x508 --rendering-method gl_compatibility \
##         -s res://outils/rendu/mesure_lenteur.gd -- <dossier> [vague] [decors]
## Même place, même caméra, qualité « Haute » (image entière), partie neuve. Les comptes
## (appels de dessin, objets, triangles, ombres, mémoire d'images, temps des scripts et de
## la physique) ne dépendent pas de la carte graphique : ils se comparent d'une version à
## l'autre. « vague » : 32 ennemis autour du héros. « decors » : chaque décor de la carte
## caché à son tour, ce qu'il coûte. Une ligne « MESURE » par compte, dans <dossier>/mesure.json
## aussi, et une image de la vue. N'écrit rien d'autre. Marche sur les versions d'hier.

const CARTE := "res://scenes/essai.tscn"
const ICI := Vector3(88, 0, 5)
## [d'où, vers où], par rapport au héros : vers l'est (la cour), vers l'ouest (la porte, la campagne).
const VUES := {"est": [Vector3(-6, 3.2, 0), Vector3(10, 1.2, 0)], "ouest": [Vector3(6, 3.2, 0), Vector3(-10, 1.2, 0)]}
const IMAGES := 40

var _dossier := ""
var _cam: Camera3D
var _resultat := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	var t := Time.get_ticks_msec()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_resultat["ouverture_s"] = (Time.get_ticks_msec() - t) / 1000.0
	await _images(120)
	root.scaling_3d_scale = 1.0  # « Haute »
	var joueur: Node3D = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	joueur.global_position = _sol(ICI) + Vector3.UP * 0.2
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var jeu_cam := root.get_camera_3d()
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
		_cam.near = jeu_cam.near
	current_scene.add_child(_cam)
	_cam.make_current()
	_resultat["camera"] = {"fov": _cam.fov, "far": _cam.far, "near": _cam.near}
	if "vague" in mots:
		_vague(joueur.global_position)
	await _images(90)
	var sol := _sol(ICI)
	for nom: String in VUES:
		_cam.look_at_from_position(sol + VUES[nom][0], sol + VUES[nom][1])
		await _images(10)
		_resultat[nom] = await _mesurer(IMAGES)
		print("MESURE %s %s" % [nom, JSON.stringify(_resultat[nom])])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_dossier.path_join("vue_%s.jpg" % nom), 0.85)
		if "decors" in mots:
			_resultat["decors_" + nom] = await _decors(_resultat[nom])
	_resultat["lumieres"] = _lumieres(sol)
	print("MESURE lumieres %s" % JSON.stringify(_resultat["lumieres"]))
	var f := FileAccess.open(_dossier.path_join("mesure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_resultat, "\t"))
	f.close()
	print("MESURE finie")
	quit()


func _vague(centre: Vector3) -> void:
	var ids := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_arbaletrier"]
	for i in 32:
		var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = ids[i % ids.size()]
		var a := TAU * i / 32.0
		current_scene.add_child(e)
		e.global_position = _sol(centre + Vector3(cos(a), 0, sin(a)) * (9.0 + (i % 3) * 3.0)) + Vector3.UP * 0.3
	print("MESURE vague : 32 ennemis")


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


## Chaque décor caché à son tour : ce qu'il ajoute. Les enfants de la carte et de « Essais »,
## puis, pour ceux qui coûtent beaucoup, leurs enfants.
func _decors(base: Dictionary) -> Array:
	var sortie := []
	var a_voir: Array[Node3D] = []
	for parent: Node in [current_scene, current_scene.get_node_or_null("Essais")]:
		if parent == null:
			continue
		for n in parent.get_children():
			if n is Node3D and n.visible and n != _cam and n.name != "Player":
				a_voir.append(n)
	var vus := 0
	while not a_voir.is_empty() and vus < 160:
		var n: Node3D = a_voir.pop_front()
		vus += 1
		n.visible = false
		await _images(2)
		var m := await _mesurer(4)
		n.visible = true
		var d := {"decor": str(current_scene.get_path_to(n)), "appels": base["appels"] - m["appels"],
			"objets": base["objets"] - m["objets"], "triangles": base["triangles"] - m["triangles"],
			"appels_ombres": base["appels_ombres"] - m["appels_ombres"]}
		if d["appels"] > 20 or d["triangles"] > 50000:
			sortie.append(d)
			print("MESURE decor %s" % JSON.stringify(d))
			if d["appels"] > 150 and n.get_child_count() > 1:
				for c in n.get_children():
					if c is Node3D and c.visible:
						a_voir.append(c)
	sortie.sort_custom(func(x, y) -> bool: return x["appels"] > y["appels"])
	return sortie


func _lumieres(ici: Vector3) -> Dictionary:
	var r := {"avec_ombre": 0, "avec_ombre_a_60m": 0, "sans_ombre_a_60m": 0, "soleils": 0}
	for l: Light3D in current_scene.find_children("*", "Light3D", true, false):
		if not l.is_visible_in_tree():
			continue
		if l is DirectionalLight3D:
			r["soleils"] += 1
		var pres := l.global_position.distance_to(ici) < 60.0
		if l.shadow_enabled:
			r["avec_ombre"] += 1
			r["avec_ombre_a_60m"] += int(pres)
		else:
			r["sans_ombre_a_60m"] += int(pres)
	return r


func _sol(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60, p + Vector3.DOWN * 60)
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if h else p


func _images(n: int) -> void:
	for i in n:
		await process_frame
