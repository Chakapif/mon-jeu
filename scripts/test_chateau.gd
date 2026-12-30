extends SceneTree
## Le château : on s'arrête contre ce que l'on voit, et l'on passe toujours.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chateau.gd
## Code de sortie 1 si un test échoue.

const COUCHE_VU := 1 << 19   # couche libre : le château tel qu'on le voit
const ECART_MAXI := 0.5
const COFFRE := Vector3(85, 0, -24)

var _scene: Node
var _joueur: CharacterBody3D
var _navigation: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du château ===")
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	# On mesure les murs : sans les squelettes, qui peuvent boucher la porte.
	# La bulle en ferait revenir, et le héros mort repartirait ailleurs.
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Joueur").personnage.invulnerable = true
	for squelette: Node in _scene.get_node("Ennemis").get_children():
		squelette.free()
	var chateau: Node3D = _scene.get_node("Chateau")
	for i in 30:
		await physics_frame
	_navigation = _scene.get_node("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while not _navigation.est_prete() and Time.get_ticks_msec() - debut < 60000:
		await process_frame
	_tester_chemins()
	await _tester_marche("entre par la porte", Vector3(52, 0, -10), Vector3(72, 0, -10))
	await _tester_marche("ressort par la porte", Vector3(72, 0, -10), Vector3(52, 0, -10))
	await _tester_marche("va au coffre depuis la porte", Vector3(63, 0, -10), COFFRE)
	await _tester_ecarts(chateau)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Les chemins des squelettes et des PNJ : de dehors jusqu'au coffre et aux
## habitants de la cour.
func _tester_chemins() -> void:
	var buts := [COFFRE]
	for pnj: Node3D in get_nodes_in_group("pnj_amicaux"):
		var p := pnj.global_position
		if p.x > 61.0 and p.x < 119.0 and absf(p.z) < 29.0:
			buts.append(p)
	var rates: Array = []
	for but: Vector3 in buts:
		var chemin: PackedVector3Array = _navigation.chemin(Vector3(45, 0, -10), but)
		var fin := chemin[-1] if not chemin.is_empty() else Vector3.INF
		if Vector2(fin.x - but.x, fin.z - but.z).length() > 1.5:
			rates.append(but)
	_verifier(rates.is_empty(), "chemins de dehors vers le coffre et %d habitants %s" % [buts.size() - 1, rates])


## Le joueur suit le chemin, touche "avancer" tenue.
func _tester_marche(nom: String, depart: Vector3, arrivee: Vector3) -> void:
	_joueur.global_position = depart + Vector3.UP * 0.5
	var chemin: PackedVector3Array = _navigation.chemin(depart, arrivee)
	var etape := 1
	Input.action_press("avancer")
	for i in 900:
		if etape >= chemin.size():
			break
		var ecart := (chemin[etape] - _joueur.global_position) * Vector3(1, 0, 1)
		if ecart.length() < 0.5:
			etape += 1
			continue
		_joueur.cap = atan2(ecart.x, ecart.z)
		await physics_frame
	Input.action_release("avancer")
	var reste := (arrivee - _joueur.global_position) * Vector3(1, 0, 1)
	_verifier(reste.length() < 1.5, "le joueur %s (reste %.1f m)" % [nom, reste.length()])
	if reste.length() >= 1.5:
		for k in _joueur.get_slide_collision_count():
			var contact := _joueur.get_slide_collision(k)
			print("  bloqué en ", _joueur.global_position, " par ", contact.get_collider().get_path(), " ", contact.get_position())


## Une capsule de la taille du héros avance vers le château depuis des points
## tous les 0,5 m, dehors comme dedans : elle ne doit pas s'arrêter à plus de
## ECART_MAXI de l'endroit où le modèle visible l'arrêterait.
func _tester_ecarts(chateau: Node3D) -> void:
	for maille: MeshInstance3D in chateau.find_children("*", "MeshInstance3D", true, false):
		var forme: ConcavePolygonShape3D = maille.mesh.create_trimesh_shape()
		forme.backface_collision = true
		var corps := StaticBody3D.new()
		corps.collision_layer = COUCHE_VU
		corps.collision_mask = 0
		var collision := CollisionShape3D.new()
		collision.shape = forme
		corps.add_child(collision)
		_scene.add_child(corps)
		corps.global_transform = maille.global_transform
	for i in 3:
		await physics_frame
	var espace := root.world_3d.direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	var sol: CollisionObject3D = _scene.get_node("Terrain/Sol")
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = capsule
	requete.exclude = [sol.get_rid(), _joueur.get_rid()]
	var pire := 0.0
	var lieu := Vector3.ZERO
	var trop := 0
	var mesures := 0
	for i in 177:
		for j in 177:
			var p := Vector3(46.0 + i * 0.5, 0.92, -44.0 + j * 0.5)
			requete.transform = Transform3D(Basis.IDENTITY, p)
			for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				requete.motion = d * 8.0
				requete.collision_mask = 1 | COUCHE_VU
				if not espace.intersect_shape(requete, 1).is_empty():
					continue
				requete.collision_mask = 1
				var touche: float = espace.cast_motion(requete)[1] * 8.0
				if touche > 7.99:
					continue
				requete.collision_mask = COUCHE_VU
				var vu: float = espace.cast_motion(requete)[1] * 8.0
				# Un autre décor que le château arrête ici : sans intérêt.
				requete.collision_mask = 1
				requete.transform.origin = p + d * (touche + 0.02)
				var contre := espace.intersect_shape(requete, 1)
				requete.transform.origin = p
				if contre.is_empty() or not chateau.is_ancestor_of(contre[0].collider):
					continue
				mesures += 1
				if vu - touche > ECART_MAXI:
					trop += 1
				if vu - touche > pire:
					pire = vu - touche
					lieu = p + d * touche
	_verifier(mesures > 1000 and trop == 0, "%d mesures, écart maxi %.2f m en (%.1f, %.1f), %d au-delà de %.1f m" % [
		mesures, pire, lieu.x, lieu.z, trop, ECART_MAXI])
