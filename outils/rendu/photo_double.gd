extends SceneTree
## =============================================================================
## photo_double.gd — L'herbe d'avant et la nouvelle, dans la même image du jeu
## =============================================================================
##   godot --path . --resolution 640x338 --rendering-method gl_compatibility \
##         -s res://outils/rendu/photo_double.gd -- <dossier> [herbe|sol]
## « sol » : le sol de la lande doublé de même, d'avant (une_lecture faux, simple_m 0) et d'après.
## L'herbe bouge au vent (TIME) : deux photos l'une après l'autre ne sont jamais pareilles. Ici,
## chaque tapis d'herbe est doublé : l'original avec la matière d'avant (herbe_avant.gdshader,
## celle de main, ordre de dessin 0), la copie avec la nouvelle, chacun sur son calque. Deux
## caméras, chacune dans sa fenêtre, regardent le même monde dans la même image : seule l'herbe
## change. Un témoin d'abord : les deux fenêtres avec la même herbe (écart attendu : 0).
## Vues : départ, église, porte du nord, l'herbe à un mètre ; de jour, puis de nuit.
## Une ligne « HERBE » par vue : écart moyen et le plus grand (sur 255), part des pixels à plus de 2.

const CARTE := "res://scenes/essai.tscn"
const AVANT := "res://outils/rendu/herbe_avant.gdshader"
const CALQUE_AVANT := 1 << 18
const CALQUE_APRES := 1 << 19
const TAILLE := Vector2i(640, 338)

var _fenetres: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _dossier := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else "/tmp/photo_herbe"
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	for i in 120:
		await process_frame
	var carte := current_scene as Node3D
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var sol := mots.size() > 1 and mots[1] == "sol"
	var seulement := mots[2].split(",") if mots.size() > 2 else PackedStringArray()  # « porte_nord_nuit,… »
	var nouvelle: Shader = load("res://scripts/sol_lande.gdshader" if sol else "res://scripts/herbe_lande.gdshader")
	for g: GeometryInstance3D in carte.find_children("*", "GeometryInstance3D", true, false):
		var m := g.get("material_override") as ShaderMaterial
		if m == null or m.shader != nouvelle:
			continue
		var copie := g.duplicate() as GeometryInstance3D
		var ancienne := m.duplicate() as ShaderMaterial
		if sol:
			ancienne.set_shader_parameter("une_lecture", false)
			ancienne.set_shader_parameter("simple_m", 0.0)
		else:
			ancienne.shader = load(AVANT)
			ancienne.render_priority = 0
		g.set("material_override", ancienne)  # l'original : celle d'avant ; il garde sa place et ses mises à jour
		g.layers = CALQUE_AVANT
		copie.set("material_override", m)     # même matière que le jeu met à jour (l'œil, les marques)
		copie.layers = CALQUE_APRES
		g.add_sibling(copie)
		# sol_lande.gd ne met à jour que la matière du jeu (l'œil, les marques) : l'ancienne la suit.
		process_frame.connect(func() -> void:
			for cle: String in ["oeil", "marques", "nombre_marques", "masque"]:
				ancienne.set_shader_parameter(cle, m.get_shader_parameter(cle)))
		print("HERBE tapis doublé : %s, ordre de dessin d'après : %d" % [g.name, m.render_priority])
	var jeu_cam := root.get_camera_3d()
	for k in 2:
		var f := SubViewport.new()
		f.size = TAILLE
		f.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var c := Camera3D.new()
		if jeu_cam != null:
			c.fov = jeu_cam.fov
			c.far = jeu_cam.far
		f.add_child(c)
		root.add_child(f)
		_fenetres.append(f)
		_cams.append(c)
	var joueur: Node3D = carte.get_node("Player")
	var depart := joueur.global_position
	var vues := {
		"depart": [depart + Vector3(0, 3.2, 6), depart + Vector3(0, 1.2, -10)],
		"eglise": [Vector3(36, 4, -162), Vector3(52, 3, -168)],
		"porte_nord": [Vector3(-75, 5.0, -180), Vector3(-75, 4.0, -215)],
		"herbe_1m": [depart + Vector3(1.5, 1.0, 1.5), depart + Vector3(-1.5, 0.0, -1.5)],
	}
	var temoin := true
	for moment: String in ["jour", "nuit"]:
		if moment == "nuit":
			_nuit()
		for nom: String in vues:
			if not seulement.is_empty() and not "%s_%s" % [nom, moment] in seulement:
				continue
			var de: Vector3 = vues[nom][0]
			var vers: Vector3 = vues[nom][1]
			if nom in ["depart", "herbe_1m", "eglise"]:  # l’église est sur une butte : à 4 m fixes, on est dessous
				de.y += _hauteur(de)
				vers.y += _hauteur(vers)
			joueur.global_position = vers + Vector3.UP * 0.3 if nom != "herbe_1m" else vers + Vector3(-4, 0.3, -4)
			if nom == "porte_nord":  # en deçà de la porte, comme le banc : au-delà, le pays se pose
				joueur.global_position = Vector3(-75, 0.3, -186)
			for c in _cams:
				c.look_at_from_position(de, vers)
			for i in 40:
				await process_frame
			if temoin:  # les deux fenêtres avec la même herbe d'avant
				_masques(CALQUE_APRES, CALQUE_APRES)
				var t := await _photos()
				print("HERBE témoin (même herbe des deux côtés) : %s" % _ecart(t[0], t[1]))
				temoin = false
			_masques(CALQUE_APRES, CALQUE_AVANT)  # fenêtre 0 : l'herbe d'avant ; 1 : la nouvelle
			var p := await _photos()
			p[0].save_png(_dossier.path_join("%s_%s_avant.png" % [nom, moment]))
			p[1].save_png(_dossier.path_join("%s_%s_apres.png" % [nom, moment]))
			print("HERBE %s %s : %s" % [nom, moment, _ecart(p[0], p[1])])
	print("HERBE fini")
	quit()


# Ce que chaque caméra ne voit pas.
func _masques(cache_0: int, cache_1: int) -> void:
	_cams[0].cull_mask = 0xFFFFF & ~cache_0
	_cams[1].cull_mask = 0xFFFFF & ~cache_1


func _photos() -> Array[Image]:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return [_fenetres[0].get_texture().get_image(), _fenetres[1].get_texture().get_image()]


func _ecart(a: Image, b: Image) -> String:
	var somme := 0.0
	var plus := 0.0
	var bougent := 0
	for y in a.get_height():
		for x in a.get_width():
			var c1 := a.get_pixel(x, y)
			var c2 := b.get_pixel(x, y)
			var d := maxf(absf(c1.r - c2.r), maxf(absf(c1.g - c2.g), absf(c1.b - c2.b))) * 255.0
			somme += d
			plus = maxf(plus, d)
			bougent += int(d > 2.0)
	var n := a.get_width() * a.get_height()
	return "moyen %.3f, plus grand %.0f, pixels à plus de 2 : %.3f %%" % [somme / n, plus, 100.0 * bougent / n]


func _nuit() -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.08
	for ciel: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		ciel.environment = ciel.environment.duplicate()
		ciel.environment.background_energy_multiplier *= 0.06
		ciel.environment.ambient_light_energy *= 0.15
		ciel.environment.fog_light_energy *= 0.1


func _hauteur(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 80, p.z), Vector3(p.x, -40, p.z))
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"].y if h else 0.0
