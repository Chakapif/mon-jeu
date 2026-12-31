extends SceneTree
## =============================================================================
## mesure_ombres.gd — Les ombres d'avant contre les ombres réduites, mêmes vues, même partie
## =============================================================================
##   godot --path . --resolution 320x170 --rendering-method gl_compatibility \
##         -s res://outils/rendu/mesure_ombres.gd -- <dossier> [vague]
## Carte d'essai, de jour, qualité « Haute ». Aux quatre vues (cour, château, départ, marché),
## les deux choix d'ombres du soleil (ambiance.json, « ombres_au_loin ») l'un après l'autre,
## sans recharger : appels de dessin et triangles, vus et d'ombre à part (l'ombre : le total
## moins ce que la caméra voit). Une ligne « OMBRES » par vue et par choix, et deux images au
## château, avant et après, dans <dossier>.

const CARTE := "res://scenes/essai.tscn"
const CHATEAU := Vector3(88, 0, 5)
const CHOIX := ["avant", "reduites"]
const IMAGES := 30

var _dossier := ""
var _cam: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else "/tmp/mesure_ombres"
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(120)
	root.scaling_3d_scale = 1.0
	var carte := current_scene as Node3D
	var joueur: Node3D = carte.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	var depart := joueur.global_position
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var jeu_cam := root.get_camera_3d()
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
		_cam.near = jeu_cam.near
	carte.add_child(_cam)
	_cam.make_current()
	var marche: Node3D = carte.get_node_or_null("Essais/Marche")
	# [où est le héros, d'où regarde la caméra, vers où], par rapport au héros.
	var vues := {
		"cour": [CHATEAU, Vector3(-6, 3.2, 0), Vector3(10, 1.2, 0)],
		"chateau": [CHATEAU, Vector3(6, 3.2, 0), Vector3(-10, 1.2, 0)],
		"depart": [depart, Vector3(0, 3.2, 6), Vector3(0, 1.2, -10)],
	}
	if marche != null:
		vues["marche"] = [marche.global_position, Vector3(0, 3.2, 8), Vector3(0, 1.2, -8)]
	if "vague" in mots:
		_vague(_sol(CHATEAU))
	var ambiance: Node = carte.get_node("Essais/Ambiance")
	for nom: String in vues:
		var sol := _sol(vues[nom][0])
		joueur.global_position = sol + Vector3.UP * 0.2
		_cam.look_at_from_position(sol + vues[nom][1], sol + vues[nom][2])
		await _images(30)
		for choix: String in CHOIX:
			ambiance.choisir_les_ombres(choix)
			await _images(10)
			var m := await _mesurer(IMAGES)
			print("OMBRES %s %s %s" % [nom, choix, JSON.stringify(m)])
			if nom == "chateau":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(_dossier.path_join("chateau_%s.jpg" % choix), 0.9)
	print("OMBRES fini")
	quit()


func _vague(centre: Vector3) -> void:
	var ids := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_arbaletrier"]
	for i in 32:
		var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = ids[i % ids.size()]
		var a := TAU * i / 32.0
		current_scene.add_child(e)
		e.global_position = _sol(centre + Vector3(cos(a), 0, sin(a)) * (9.0 + (i % 3) * 3.0)) + Vector3.UP * 0.3
		e.set_physics_process(false)


func _mesurer(n: int) -> Dictionary:
	var s := {"appels": 0.0, "triangles": 0.0, "appels_vus": 0.0, "triangles_vus": 0.0}
	for i in n:
		await process_frame
		s["appels"] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		s["triangles"] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		s["appels_vus"] += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		s["triangles_vus"] += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var m := {}
	for k: String in s:
		m[k] = roundi(s[k] / n)
	m["appels_ombre"] = m["appels"] - m["appels_vus"]
	m["triangles_ombre"] = m["triangles"] - m["triangles_vus"]
	return m


func _sol(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60, p + Vector3.DOWN * 60)
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if h else p


func _images(n: int) -> void:
	for i in n:
		await process_frame
