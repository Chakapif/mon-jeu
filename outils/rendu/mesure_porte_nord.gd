extends SceneTree
## =============================================================================
## mesure_porte_nord.gd — Ce qui tourne à la porte du nord quand on n'est pas dans le pays
## =============================================================================
##   godot --path . --resolution 160x85 --rendering-method gl_compatibility \
##         -s res://outils/rendu/mesure_porte_nord.gd -- <dossier>
## Avec un vrai rendu (sans écran, le moteur ne prépare aucun dessin et particules_hors_de_vue.gd
## ne fait rien : c'est ce que la mesure sans écran ne voyait pas). Le héros et la caméra là où
## le banc d'image les pose (porte_nord), le pays du nord posé. Le temps du processeur par image,
## image par image : préparation du dessin (RenderingServer, tri et envoi) et le reste (scripts,
## physique). Puis chaque chose cachée ou endormie à son tour. Une ligne « NORD » par mesure,
## et l'inventaire de ce qui tourne dans le pays : scripts, particules, animations.

const CARTE := "res://scenes/essai.tscn"
const JOUEUR := Vector3(-75, 0, -186)
const CAM := Vector3(-75, 5.0, -180)
const VISE := Vector3(-75, 4.0, -215)
const IMAGES := 20
const DANS_LE_PAYS := Vector3(-75, 0, -215)  # pour etre_pret(), qui ne pose que pour un héros là-bas

var _pays: Node3D
var _base := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(120)
	var carte := current_scene as Node3D
	root.get_node("Joueur").personnage.immortel = true
	var joueur: Node3D = carte.get_node("Player")
	joueur.global_position = _sol(JOUEUR) + Vector3.UP * 0.3
	var cam := Camera3D.new()
	var jeu_cam := root.get_camera_3d()
	if jeu_cam != null:
		cam.fov = jeu_cam.fov
		cam.far = jeu_cam.far
	carte.add_child(cam)
	cam.make_current()
	cam.look_at_from_position(CAM, VISE)
	_pays = get_first_node_in_group("pays_voisins") as Node3D
	var t := Time.get_ticks_msec()
	# Sur le serveur une image prend des secondes : poser par petits morceaux prendrait des heures.
	if _pays != null and not _pays.est_la():
		_pays.etre_pret(DANS_LE_PAYS)
	print("NORD pays : %s après %d s" % ["là" if _pays != null and _pays.est_la() else "ABSENT", (Time.get_ticks_msec() - t) / 1000])
	await _images(60)
	joueur.process_mode = Node.PROCESS_MODE_DISABLED
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await _images(5)
	_inventaire()
	_base = await _mesurer()
	print("NORD tout : %s" % JSON.stringify(_base))
	var essais := {}
	if _pays != null:
		essais["pays caché"] = [[_pays, "visible", false]]
		for enfant: Node in _pays.get_children():
			if enfant is Node3D and (enfant as Node3D).visible:
				essais["pays : %s caché" % enfant.name] = [[enfant, "visible", false]]
		essais["pays endormi (scripts)"] = _endormir(_pays)
	var particules := _tous("GPUParticles3D") + _tous("CPUParticles3D")
	essais["particules cachées (toutes, %d)" % particules.size()] = particules.map(func(p: Node) -> Array: return [p, "visible", false])
	if _pays != null:
		var du_pays := particules.filter(func(p: Node) -> bool: return _pays.is_ancestor_of(p))
		essais["particules du pays cachées (%d)" % du_pays.size()] = du_pays.map(func(p: Node) -> Array: return [p, "visible", false])
	var ennemis := get_nodes_in_group("ennemis")
	essais["ennemis endormis (%d)" % ennemis.size()] = ennemis.map(func(e: Node) -> Array: return [e, "process_mode", Node.PROCESS_MODE_DISABLED])
	var brume := RegEx.create_from_string("(?i)(brume|brouillard|fumee|fumée|nuee|nuée|fog|mist)")
	var nappes := _tous("Node3D").filter(func(n: Node) -> bool: return brume.search(n.name) != null) + _tous("FogVolume")
	essais["brumes cachées (%d)" % nappes.size()] = nappes.map(func(n: Node) -> Array: return [n, "visible", false])
	for nom: String in essais:
		var avant := []
		for c: Array in essais[nom]:
			if is_instance_valid(c[0]):
				avant.append([c[0], c[1], c[0].get(c[1])])
				c[0].set(c[1], c[2])
		await _images(5)
		var m := await _mesurer()
		for c: Array in avant:
			if is_instance_valid(c[0]):
				c[0].set(c[1], c[2])
		await _images(5)
		print("NORD %s : %s ; gagné : préparation %.2f ms, reste %.2f ms" % [nom, JSON.stringify(m),
			_base["preparation_ms"] - m["preparation_ms"], _base["reste_ms"] - m["reste_ms"]])
	print("NORD fini")
	quit()


func _endormir(racine: Node) -> Array:
	var r := []
	for c: Node in racine.find_children("*", "", true, false):
		if c.is_processing() or c.is_physics_processing():
			r.append([c, "process_mode", Node.PROCESS_MODE_DISABLED])
	return r


## Ce qui tourne : scripts par fichier, particules et animations, dans le pays et autour.
func _inventaire() -> void:
	var scripts := {}
	for n: Node in current_scene.find_children("*", "", true, false):
		if not (n.is_processing() or n.is_physics_processing()) or n.get_script() == null:
			continue
		var ou := "pays" if _pays != null and _pays.is_ancestor_of(n) else "carte"
		var cle := "%s %s" % [ou, (n.get_script() as Script).resource_path.get_file()]
		scripts[cle] = scripts.get(cle, 0) + 1
	var tri := scripts.keys()
	tri.sort_custom(func(a, b) -> bool: return scripts[a] > scripts[b])
	print("NORD scripts qui tournent : %s" % ", ".join(tri.slice(0, 40).map(func(k: String) -> String: return "%s ×%d" % [k, scripts[k]])))
	var vues := []
	for p: Node in _tous("GPUParticles3D") + _tous("CPUParticles3D"):
		var g := p as GeometryInstance3D
		if g.is_visible_in_tree() and g.get("emitting"):
			vues.append("%s %s à %.0f m" % [p.get_class(), str(current_scene.get_path_to(p)).get_slice("/", 0) + "/…/" + p.name,
				g.global_position.distance_to(CAM)])
	print("NORD particules visibles et allumées (%d) : %s" % [vues.size(), "; ".join(vues.slice(0, 40))])
	var anims := 0
	for a: Node in _tous("AnimationPlayer") + _tous("AnimationTree"):
		if a.get("active") != false and (not a is AnimationPlayer or (a as AnimationPlayer).is_playing()):
			anims += 1
	print("NORD animations qui jouent : %d ; nœuds : %d ; objets dessinables visibles : %d" % [anims,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		_tous("GeometryInstance3D").filter(func(g: Node) -> bool: return (g as Node3D).is_visible_in_tree()).size()])


## Par image : « preparation_ms », le temps du processeur pour préparer et envoyer le dessin ;
## « reste_ms », le reste de l'image (scripts, physique, attente de la carte comprise).
func _mesurer() -> Dictionary:
	var vp := root.get_viewport_rid()
	var prep := 0.0
	var image := 0.0
	var appels := 0.0
	await process_frame
	var avant := Time.get_ticks_usec()
	for i in IMAGES:
		await process_frame
		var t := Time.get_ticks_usec()
		image += (t - avant) / 1000.0
		avant = t
		prep += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		appels += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	return {"image_ms": snappedf(image / IMAGES, 0.01), "preparation_ms": snappedf(prep / IMAGES, 0.01),
		"reste_ms": snappedf((image - prep) / IMAGES, 0.01), "appels": roundi(appels / IMAGES)}


func _tous(classe: String) -> Array:
	return current_scene.find_children("*", classe, true, false)


func _sol(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60, p + Vector3.DOWN * 60)
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if h else p


func _images(n: int) -> void:
	for i in n:
		await process_frame
