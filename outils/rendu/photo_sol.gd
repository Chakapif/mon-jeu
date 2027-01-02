extends SceneTree
## =============================================================================
## photo_sol.gd — Le sol de la lande, d'avant puis allégé : mêmes vues, même instant
## =============================================================================
##   godot --path . --resolution 640x338 --rendering-method gl_compatibility \
##         -s res://outils/rendu/photo_sol.gd -- <dossier>
## Carte d'essai. Quatre vues (départ, église, porte du nord, le sol à un mètre), de jour
## (la lumière de la carte) et de nuit (soleil, ciel et ambiance baissés comme pour les photos
## de l'histoire). Pour chacune, sans rien bouger : une photo d'avant, une deuxième d'avant
## (ce qui bouge tout seul : le bruit), une d'après (sol_lande.gdshader : une_lecture,
## simple_m). Une ligne « SOL » par vue : l'écart moyen et le plus grand, d'avant à avant et
## d'avant à après, sur 255. Photos <vue>_<moment>_avant.png et _apres.png dans <dossier>.
## La pluie et les particules sont cachées : elles ne tombent jamais deux fois pareil.

const CARTE := "res://scenes/essai.tscn"
const AVANT := {"une_lecture": false, "simple_m": 0.0}

var _cam: Camera3D
var _dossier := ""
var _sols: Array[ShaderMaterial] = []  # la lande et les terres du Nord
var _apres := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else "/tmp/photo_sol"
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	RenderingServer.render_loop_enabled = false
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	for i in 120:
		await process_frame
	var carte := current_scene as Node3D
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var ombre := load("res://scripts/sol_lande.gdshader")
	for m: MeshInstance3D in carte.find_children("*", "MeshInstance3D", true, false):
		var matiere := m.material_override as ShaderMaterial
		if matiere != null and matiere.shader == ombre and not matiere in _sols:
			_sols.append(matiere)
	for cle: String in AVANT:
		_apres[cle] = _sols[0].get_shader_parameter(cle)
	print("SOL %d matières de sol, réglages d'après : %s" % [_sols.size(), JSON.stringify(_apres)])
	var joueur: Node3D = carte.get_node("Player")
	var depart := joueur.global_position
	_cam = Camera3D.new()
	var jeu_cam := root.get_camera_3d()
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
	carte.add_child(_cam)
	_cam.make_current()
	var vues := {
		"depart": [depart + Vector3(0, 3.2, 6), depart + Vector3(0, 1.2, -10)],
		"eglise": [Vector3(36, 4, -162), Vector3(52, 3, -168)],
		"sol_1m": [depart + Vector3(1.5, 1.0, 1.5), depart + Vector3(-1.5, 0.0, -1.5)],
	}
	vues["porte_nord"] = [Vector3(-75, 5.0, -180), Vector3(-75, 4.0, -215)]  # là où le banc d'image regarde
	for moment: String in ["jour", "nuit"]:
		if moment == "nuit":
			_nuit()
		for nom: String in vues:
			var de: Vector3 = vues[nom][0]
			var vers: Vector3 = vues[nom][1]
			if nom in ["depart", "sol_1m"]:
				de.y += _hauteur(de)
				vers.y += _hauteur(vers)
			joueur.global_position = vers + Vector3.UP * 0.3 if nom != "sol_1m" else vers + Vector3(-4, 0.3, -4)
			_cam.look_at_from_position(de, vers)
			await _attendre(60)
			_cacher_ce_qui_bouge()
			_regler(AVANT)
			var a1 := await _photo()
			var a2 := await _photo()
			_regler(_apres)
			var b := await _photo()
			a1.save_png(_dossier.path_join("%s_%s_avant.png" % [nom, moment]))
			b.save_png(_dossier.path_join("%s_%s_apres.png" % [nom, moment]))
			print("SOL %s %s : bruit (avant/avant) %s ; avant/après %s ; sur les pixels immobiles %s" % [nom, moment,
				_ecart(a1, a2), _ecart(a2, b), _ecart(a2, b, a1)])
	print("SOL fini")
	quit()


func _regler(r: Dictionary) -> void:
	for matiere in _sols:
		for cle: String in r:
			matiere.set_shader_parameter(cle, r[cle])


func _photo() -> Image:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	return image


# Moyenne et plus grand écart d'une composante (sur 255), et la part des pixels qui bougent de plus de 2.
# [param immobile] : seulement les pixels qui ne bougent pas d'eux-mêmes (pareils dans a et lui).
func _ecart(a: Image, b: Image, immobile: Image = null) -> String:
	var somme := 0.0
	var plus := 0.0
	var bougent := 0
	var comptes := 0
	for y in a.get_height():
		for x in a.get_width():
			var c1 := a.get_pixel(x, y)
			var c2 := b.get_pixel(x, y)
			if immobile != null:
				var c0 := immobile.get_pixel(x, y)
				if maxf(absf(c0.r - c1.r), maxf(absf(c0.g - c1.g), absf(c0.b - c1.b))) * 255.0 > 2.0:
					continue
			comptes += 1
			var d := maxf(absf(c1.r - c2.r), maxf(absf(c1.g - c2.g), absf(c1.b - c2.b))) * 255.0
			somme += d
			plus = maxf(plus, d)
			bougent += int(d > 2.0)
	var n := maxi(comptes, 1)
	return "moyen %.2f, plus grand %.0f, pixels à plus de 2 : %.2f %% (sur %.0f %% de l'image)" % [somme / n, plus,
		100.0 * bougent / n, 100.0 * comptes / (a.get_width() * a.get_height())]


func _cacher_ce_qui_bouge() -> void:
	for p: Node in root.find_children("*", "GPUParticles3D", true, false) + root.find_children("*", "CPUParticles3D", true, false):
		(p as Node3D).visible = false
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	paused = true


func _nuit() -> void:
	paused = false
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.08
	for ciel: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		ciel.environment = ciel.environment.duplicate()
		ciel.environment.background_energy_multiplier *= 0.06
		ciel.environment.ambient_light_energy *= 0.15
		ciel.environment.fog_light_energy *= 0.1


func _attendre(images: int) -> void:
	paused = false
	for i in images:
		await process_frame


func _hauteur(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 80, p.z), Vector3(p.x, -40, p.z))
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"].y if h else 0.0


func _par_script(carte: Node, fin: String) -> Node3D:
	for n in carte.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path.ends_with(fin):
			return n
	return null
