extends SceneTree
## Vérifie la découpe du décor (bulle_decor.gd) dans la vraie scène.
##   godot --headless --path . -s res://scripts/test_bulle_decor.gd
## Code de sortie 1 si un test échoue. Affiche aussi des mesures.

var _scene: Node
var _joueur: CharacterBody3D
var _bulle: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la bulle du décor ===")
	var debut := Time.get_ticks_msec()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	print("chargement de la scène : %d ms" % (Time.get_ticks_msec() - debut))
	_joueur = _scene.get_node("Player")
	_bulle = _scene.get_node("BulleDecor")
	# Des squelettes qui frappent fausseraient les trajectoires.
	_scene.get_node("Ennemis").process_mode = Node.PROCESS_MODE_DISABLED
	for i in 5:
		await physics_frame

	_tester_decoupe()
	_tester_distances()
	_tester_brouillard()
	_tester_collisions()
	await _tester_course_en_foret()
	await _tester_tour_de_carte()
	debut = Time.get_ticks_usec()
	_bulle.construire()
	print("découpe du décor : %.1f ms" % ((Time.get_ticks_usec() - debut) / 1000.0))
	_tester_decoupe()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Position au monde de chaque instance d'un MultiMesh.
func _instances(paquet: MultiMeshInstance3D) -> Array[Transform3D]:
	var liste: Array[Transform3D] = []
	var b := paquet.multimesh.buffer
	@warning_ignore("integer_division")
	var pas := b.size() / paquet.multimesh.instance_count
	for i in paquet.multimesh.instance_count:
		var o := i * pas
		liste.append(paquet.global_transform * Transform3D(
			Basis(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]),
				Vector3(b[o + 2], b[o + 6], b[o + 10])),
			Vector3(b[o + 3], b[o + 7], b[o + 11])))
	return liste


func _cases(groupe: Node) -> Array:
	for enfant in groupe.get_children(true):
		if enfant.name == "CasesBulle":
			return enfant.get_children()
	return []


func _empreintes(paquets: Array) -> Array:
	var liste := []
	for p: MultiMeshInstance3D in paquets:
		for t in _instances(p):
			liste.append("%s %s" % [p.multimesh.mesh.get_instance_id(), t])
	liste.sort()
	return liste


func _tester_decoupe() -> void:
	for nom in ["ForestFar", "DecorsCollines"]:
		var groupe := _scene.get_node(nom)
		var originaux := groupe.find_children("*", "MultiMeshInstance3D", false, false)
		var cases := _cases(groupe)
		_verifier(not cases.is_empty() and _empreintes(originaux) == _empreintes(cases),
			"%s : %d paquets découpés en %d, mêmes objets aux mêmes places" % [nom, originaux.size(), cases.size()])
		_verifier(originaux.all(func(p): return not p.visible), "%s : paquets d'origine masqués" % nom)


## Rien de proche ne doit disparaître, et rien du décor ne reste sans limite.
func _tester_distances() -> void:
	var trop_court := 0
	var sans_limite := 0
	var total := 0
	for nom in ["ForestFar", "DecorsCollines"]:
		for case: MultiMeshInstance3D in _cases(_scene.get_node(nom)):
			var places := _instances(case)
			var boite := places[0] * case.multimesh.mesh.get_aabb()
			for t in places:
				boite = boite.merge(t * case.multimesh.mesh.get_aabb())
			var voulu: float = _bulle.distance_arbres if nom == "ForestFar" else _bulle.rayon_details
			if case.visibility_range_end <= 0.0:
				sans_limite += 1
			for t in places:
				total += 1
				# Pire cas : caméra à 8 m derrière un joueur situé à « voulu » mètres.
				var ecart := Vector2(t.origin.x - boite.get_center().x, t.origin.z - boite.get_center().z).length()
				if ecart + voulu + 8.0 > case.visibility_range_end - case.visibility_range_end_margin + 0.001:
					trop_court += 1
	_verifier(trop_court == 0 and sans_limite == 0,
		"%d objets : aucun ne s'efface à moins de %.0f m (détails) ou %.0f m (arbres)" % [
			total, _bulle.rayon_details, _bulle.distance_arbres])
	for nom in ["Terrain", "Chateau"]:
		var bornes := _scene.get_node(nom).find_children("*", "GeometryInstance3D", true, false).filter(
			func(g): return g.visibility_range_end > 0.0)
		_verifier(bornes.is_empty(), "%s reste visible de loin" % nom)


## Le brouillard ne doit rien voiler à portée de combat.
func _tester_brouillard() -> void:
	var env: Environment = _scene.get_node("WorldEnvironment").environment
	var portee_max := 0.0
	for sort in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/sorts.json")):
		portee_max = maxf(portee_max, sort.portee)
	_verifier(env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH
		and env.fog_depth_begin >= portee_max + 8.0 and env.fog_density < 1.0,
		"brouillard léger, nul jusqu'à %.0f m de la caméra (plus longue portée %.1f m + 8 m)" % [
			env.fog_depth_begin, portee_max])


func _troncs() -> Array:
	return _scene.get_node("ForestFar").find_children("*", "CollisionShape3D", true, false)


## La découpe ne touche pas à la physique : caméra, squelettes et projectiles
## rencontrent les mêmes obstacles que le joueur, près comme loin.
func _tester_collisions() -> void:
	var inactifs := _troncs().filter(func(f): return f.disabled).size()
	var rates := 0
	for forme: CollisionShape3D in _troncs():
		var p := forme.global_position
		var rayon := PhysicsRayQueryParameters3D.create(p + Vector3(6, 0, 0), p, 1)
		if root.world_3d.direct_space_state.intersect_ray(rayon).is_empty():
			rates += 1
	_verifier(inactifs == 0 and rates == 0,
		"%d troncs de la forêt lointaine : tous solides (%d inactifs, %d traversés par un rayon)" % [
			_troncs().size(), inactifs, rates])


func _sol(p: Vector3) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 100, p.z), Vector3(p.x, -50, p.z), 1)
	var exclus: Array[RID] = []
	for i in 20:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if touche.collider == _scene.get_node("Terrain/Sol"):
			return touche.position.y
		exclus.append(touche.rid)
	return 0.0


## Le joueur fonce sur des troncs de la forêt dense : il ne doit jamais entrer dedans.
func _tester_course_en_foret() -> void:
	var troncs := _troncs()
	var pivot: Node3D = _joueur.get_node("CameraPivot")
	var rayon_joueur: float = (_joueur.find_children("*", "CollisionShape3D", false, false)[0].shape as CapsuleShape3D).radius
	var centre := Vector3(-36, 0, 32)
	var proches := troncs.filter(func(f): return Vector2(f.global_position.x - centre.x, f.global_position.z - centre.z).length() < 30.0)
	var pire := INF
	var heurts := 0
	Input.action_press("avancer")
	for i in mini(12, proches.size()):
		var cible: Vector3 = proches[i].global_position
		var direction := Vector3(sin(i), 0, cos(i))
		var depart := cible - direction * 8.0
		_joueur.global_position = Vector3(depart.x, _sol(depart) + 0.3, depart.z)
		_joueur.velocity = Vector3.ZERO
		# La caméra regarde vers -Z quand le pivot est à 0.
		pivot.rotation.y = atan2(-direction.x, -direction.z)
		var touche := false
		for image in 120:
			await physics_frame
			for forme: CollisionShape3D in proches:
				var ecart := Vector2(_joueur.global_position.x - forme.global_position.x,
					_joueur.global_position.z - forme.global_position.z).length()
				var libre: float = ecart - rayon_joueur \
					- (forme.shape as CapsuleShape3D).radius * forme.global_transform.basis.get_scale().x
				pire = minf(pire, libre)
				touche = touche or libre < 0.05
		heurts += int(touche)
	Input.action_release("avancer")
	_verifier(pire > -0.1, "course en forêt : aucun tronc traversé (%d troncs heurtés, recouvrement au pire %.3f m)" % [
		heurts, maxf(-pire, 0.0)])
	_verifier(heurts >= 6, "course en forêt : le test atteint bien des troncs (%d)" % heurts)


## Les squelettes apparaissent et disparaissent selon la distance : on ne compte
## que le décor (enfants internes compris).
func _noeuds_decor() -> int:
	var total := 0
	for nom in ["Decors", "DecorsForest", "ForestFar", "DecorsCollines"]:
		var pile: Array[Node] = [_scene.get_node(nom)]
		while not pile.is_empty():
			var noeud: Node = pile.pop_back()
			total += 1
			pile.append_array(noeud.get_children(true))
	return total


func _tester_tour_de_carte() -> void:
	_joueur.set_physics_process(false)
	var avant := _noeuds_decor()
	var pire_script := 0.0
	var pire_physique := 0.0
	for i in 144:
		var angle := TAU * i / 144.0
		var p := Vector3(cos(angle) * 200.0, 0, sin(angle) * 200.0)
		_joueur.global_position = Vector3(p.x, _sol(p), p.z)
		await process_frame
		await physics_frame
		pire_script = maxf(pire_script, Performance.get_monitor(Performance.TIME_PROCESS))
		pire_physique = maxf(pire_physique, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
	var apres := _noeuds_decor()
	_verifier(avant == apres, "tour de la carte : nombre de nœuds du décor stable (%d puis %d)" % [avant, apres])
	print("pire image du tour : scripts %.2f ms, physique %.2f ms (indicatif)" % [pire_script * 1000.0, pire_physique * 1000.0])
	_verifier(not _bulle.is_processing() and not _bulle.is_physics_processing(),
		"bulle_decor.gd n'exécute rien à chaque image")
