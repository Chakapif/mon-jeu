extends SceneTree
## =============================================================================
## photo_vieille_bete.gd — La vieille bête vue de près et de loin, et ce qu'elle coûte
## =============================================================================
##   godot --path . --resolution 960x508 --rendering-method gl_compatibility \
##         -s res://outils/rendu/photo_vieille_bete.gd -- <dossier>
## Carte d'essai. La caméra la suit de trois quarts à 25, 60, 120 et 250 m : chaque fois avec elle,
## puis sans elle (cachée, arrêtée). Une ligne « BETE » par mesure : triangles vus et dans les ombres,
## appels de dessin. Photos à 25 et 60 m, sur son dos, puis couchée (morte).
## Ses scripts (elle, sa corde, ses lances, sa vue), le héros près d'elle puis à 200 m : « BETE
## scripts », en microsecondes par image de physique, gestes compris. Rien n'est changé dans le jeu.

const CARTE := "res://scenes/essai.tscn"
const Lance := preload("res://scripts/vieille_bete_lance.gd")
const VUE := preload("res://scripts/vieille_bete_vue.gd")

var _cam: Camera3D
var _bete: Node3D
var _dossier: String


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_dossier = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	root.get_node("Joueur").personnage.immortel = true
	_bete = current_scene.get_node("Essais/VieilleBete")
	await _images(int(float(_bete.reglages["attente_s"]) * 60.0) + 60)
	var joueur: Node3D = current_scene.get_node("Player")
	_cam = Camera3D.new()
	var jeu_cam := root.get_camera_3d()
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
	current_scene.add_child(_cam)
	_cam.make_current()
	for loin: float in [25.0, 60.0, 120.0, 250.0]:
		for cas in ["tout", "sans"]:
			_bete.visible = cas == "tout"
			_bete.process_mode = Node.PROCESS_MODE_INHERIT if cas == "tout" else Node.PROCESS_MODE_DISABLED
			var m := await _suivre(loin, 40)
			print("BETE %.0f m %s %s" % [loin, cas, JSON.stringify(m)])
			if cas == "tout" and loin <= 60.0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(_dossier.path_join("bete_%.0f_m.jpg" % loin), 0.88)
	_bete.visible = true
	_bete.process_mode = Node.PROCESS_MODE_INHERIT
	# Ses scripts : le héros tout près, puis loin.
	for ou in ["pres", "loin"]:
		var la: Vector3 = _bete.global_position + _bete.avant() * (30.0 if ou == "pres" else 200.0)
		joueur.global_position = Vector3(clampf(la.x, -170.0, 170.0), 0.0, clampf(la.z, -170.0, 170.0))
		joueur.global_position.y = _bete.sol(joueur.global_position) + 1.0
		await _images(90)
		print("BETE scripts %s %s" % [ou, JSON.stringify(await _couts(600))])
	# Sur son dos, comme le joueur la voit.
	_bete.commande(PackedStringArray(["amie"]))
	await _images(60)
	_cam.look_at_from_position(_bete.point_du_corps(Vector3(0.8, 6.2, -3.6)), _bete.point_du_corps(Vector3(0.0, 4.6, 2.6)))
	await _images(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_dossier.path_join("bete_sur_son_dos.jpg"), 0.88)
	# Couchée : trois lances au fond.
	_bete.commande(PackedStringArray(["neuve"]))
	for lance: Node3D in _bete.lances:
		lance.mettre(Lance.Etat.ENFONCEE)
	_bete._mourir()
	await _images(int(1.6 / float(_bete.reglages["chute_allure"]) * 60.0) + 60)
	var pos: Vector3 = _bete.point_du_corps(Vector3(-9.0, 4.0, -4.0))
	_cam.look_at_from_position(pos, _bete.point_du_corps(Vector3(2.5, 0.8, 0.5)))
	await _images(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_dossier.path_join("bete_couchee.jpg"), 0.88)
	print("BETE fini")
	quit()


# La caméra la suit de trois quarts avant, à cette distance.
func _suivre(loin: float, n: int) -> Dictionary:
	var somme := {}
	var vues := {
		"triangles_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"appels_vus": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
	}
	for i in n + 20:
		var sens: Vector3 = _bete.avant().rotated(Vector3.UP, deg_to_rad(40.0))
		var centre: Vector3 = _bete.point_du_corps(Vector3(0.0, 2.6, 0.5))
		_cam.look_at_from_position(centre + sens * loin + Vector3.UP * (0.25 * loin + 4.0), centre)
		await process_frame
		if i < 20:
			continue
		for k: String in vues:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(vues[k][0], vues[k][1])
	var m := {}
	for k: String in somme:
		m[k] = roundi(somme[k] / n)
	return m


# Le temps de ses scripts, appelés à la main à chaque image de physique. Ses gestes : de près, le
# lecteur avance ici, à la main ; de loin, la bête le fait elle-même (compté avec elle).
func _couts(n: int) -> Dictionary:
	var autres: Array[Node] = [_bete.corde]
	autres.append_array(_bete.lances)
	autres.append_array(_bete.get_children().filter(func(x: Node) -> bool: return x.get_script() == VUE))
	var lecteur: AnimationPlayer = _bete._lecteur
	var temps := {"bete_us": 0, "corde_lances_vue_us": 0, "gestes_us": 0}
	var loin := 0
	_bete.set_physics_process(false)
	for noeud in autres:
		noeud.set_physics_process(false)
		noeud.set_process(false)
	for i in n:
		await physics_frame
		var debut := Time.get_ticks_usec()
		_bete._physics_process(1.0 / 60.0)
		var milieu := Time.get_ticks_usec()
		for noeud in autres:
			if noeud.has_method("_physics_process"):
				noeud._physics_process(1.0 / 60.0)
			if noeud.has_method("_process"):
				noeud._process(1.0 / 60.0)
		var fin := Time.get_ticks_usec()
		if _bete.get("loin") != true:
			lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			lecteur.advance(1.0 / 60.0)
		temps["gestes_us"] += Time.get_ticks_usec() - fin
		temps["bete_us"] += milieu - debut
		temps["corde_lances_vue_us"] += fin - milieu
		loin += int(_bete.get("loin") == true)
	if _bete.get("loin") != true:
		lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_bete.set_physics_process(true)
	for noeud in autres:
		noeud.set_physics_process(true)
		noeud.set_process(true)
	var m := {"images_de_loin": loin, "autres": autres.size()}
	for k: String in temps:
		m[k] = roundi(temps[k] / float(n))
	return m


func _images(n: int) -> void:
	for i in n:
		await process_frame
