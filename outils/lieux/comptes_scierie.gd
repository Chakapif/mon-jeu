extends SceneTree
## =============================================================================
## comptes_scierie.gd — Ce que la scierie ajoute à dessiner, avant et après sa version de loin
## =============================================================================
##   godot --path . -s res://outils/lieux/comptes_scierie.gd
## Sur la vraie carte d'essai, de jour, depuis la cour du château, le milieu de la carte et à 15 m
## d'elle : les triangles et les appels de dessin de l'image, sans la scierie, puis « avant » (le
## modèle de près partout, avec son ombre) et « après » (de près jusqu'à « detail_m », de loin au-delà,
## l'ombre par la version de loin). Une ligne « COMPTE » par vue et par état.

const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const TAILLE := Vector2i(1920, 1080)

var _cam: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "horloge_du_monde", "terminal", "tout_perdu_a_la_mort"]:
		Catalogue.forcer_systeme(systeme, false)
	root.size = TAILLE
	DisplayServer.window_set_size(TAILLE)
	change_scene_to_file(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	for i in 120:
		await physics_frame
	var lieu: Node3D = Lieu.trouver(self, "scierie")
	if lieu == null:
		print("[ECHEC] pas de scierie sur la carte d'essai")
		quit(1)
		return
	var heros: Node3D = get_first_node_in_group("joueur")
	heros.get_node("StatsVitales").invincible = true
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for calque: CanvasLayer in current_scene.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam = Camera3D.new()
	_cam.far = 900.0
	current_scene.add_child(_cam)
	_cam.make_current()
	var pres: Array = lieu.decor.pieces[0].find_children("*", "MeshInstance3D", true, false)
	var loin: Array = lieu.decor.pieces[1].find_children("*", "MeshInstance3D", true, false)
	var reglages := {}
	for m: MeshInstance3D in pres + loin:
		reglages[m] = [m.visibility_range_begin, m.visibility_range_end, m.cast_shadow, m.visible]
	var cible: Vector3 = lieu.global_position + Vector3.UP * 3.0
	var vues := [
		["cour du château", Vector3(90.0, 3.0, 0.0)],
		["milieu de la carte", Vector3(0.0, 3.0, 0.0)],
		["à 15 m", lieu.to_global(Vector3(15.0, 1.7, 0.0))],
	]
	for vue: Array in vues:
		heros.global_position = vue[1] + Vector3(0.0, -1.0, 3.0)
		_cam.global_position = vue[1]
		_cam.look_at(cible)
		var compte := {}
		for etat in ["sans", "avant", "apres"]:
			for m: MeshInstance3D in pres + loin:
				var r: Array = reglages[m]
				match etat:
					"sans":
						m.visible = false
					"avant":  # le modèle de près seul, dessiné partout, avec son ombre
						m.visible = m in pres
						m.visibility_range_end = 0.0
						m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					"apres":
						m.visible = r[3]
						m.visibility_range_begin = r[0]
						m.visibility_range_end = r[1]
						m.cast_shadow = r[2]
			for i in 20:
				await process_frame
			compte[etat] = [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
		print("COMPTE %s (%.0f m) : avant +%d triangles, +%d appels ; après +%d triangles, +%d appels" % [
			vue[0], vue[1].distance_to(lieu.global_position),
			compte["avant"][0] - compte["sans"][0], compte["avant"][1] - compte["sans"][1],
			compte["apres"][0] - compte["sans"][0], compte["apres"][1] - compte["sans"][1]])
	print("[OK] comptes faits")
	quit(0)
