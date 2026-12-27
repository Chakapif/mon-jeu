extends SceneTree
## Entre deux murs du château, le héros ressort toujours ; le dos au mur, la
## caméra reste du bon côté. Joueur réel, sur la carte de jeu.
##   godot --headless --path . -s res://scripts/test_chateau_murs.gd
## Code de sortie 1 si un test échoue.

const COUCHE_VU := 1 << 19   # couche libre : le château tel qu'on le voit
const PROCHE := 1.6          # un mur à moins que cela de part et d'autre

var _scene: Node
var _joueur: CharacterBody3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Château : entre deux murs, et dos au mur ===")
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	root.get_node("Joueur").personnage.invulnerable = true
	var chateau: Node3D = _scene.get_node("Chateau")
	for i in 30:
		await physics_frame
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
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = capsule
	requete.collision_mask = 1
	requete.exclude = [_scene.get_node("Terrain/Sol").get_rid(), _joueur.get_rid()]
	var entre: Array[Vector3] = []     # places serrées entre deux obstacles
	var adosses: Array = []            # [place, direction du mur]
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3(1, 0, 1).normalized(), Vector3(1, 0, -1).normalized()]
	for i in 177:
		for j in 177:
			var p := Vector3(46.0 + i * 0.5, 0.92, -44.0 + j * 0.5)
			requete.transform = Transform3D(Basis.IDENTITY, p)
			requete.motion = Vector3.ZERO
			if not espace.intersect_shape(requete, 1).is_empty():
				continue
			for axe: Vector3 in axes:
				var cotes := 0
				for sens: float in [1.0, -1.0]:
					var rayon := PhysicsRayQueryParameters3D.create(p, p + axe * sens * PROCHE, 1)
					var touche := espace.intersect_ray(rayon)
					if touche.is_empty() or not chateau.is_ancestor_of(touche.collider):
						continue
					cotes += 1
					if (i + j * 7) % 11 == 0:
						adosses.append([p, axe * sens])
				if cotes == 2:
					entre.append(p)
					break

	# Entre deux murs : une des huit directions doit mener à 1 m.
	var coinces: Array[Vector3] = []
	var pas := maxi(1, entre.size() / 80)
	var essais := 0
	for k in range(0, entre.size(), pas):
		var p := entre[k]
		essais += 1
		var sorti := false
		for d in 8:
			_joueur.global_position = Vector3(p.x, 0.05, p.z)
			_joueur.velocity = Vector3.ZERO
			_joueur.cap = d * TAU / 8.0
			Input.action_press("avancer")
			for f in 30:
				await physics_frame
			Input.action_release("avancer")
			var ecart := (_joueur.global_position - p) * Vector3(1, 0, 1)
			if ecart.length() >= 1.0:
				sorti = true
				break
		if not sorti:
			coinces.append(p)
	_verifier(essais > 0 and coinces.is_empty(), "%d places entre deux murs essayées (%d trouvées), coincé : %d %s" % [
		essais, entre.size(), coinces.size(), coinces.slice(0, 6)])

	# Dos au mur : rien de visible entre la tête du héros et la caméra.
	var rig: Node3D = _joueur.get_node("CameraPivot")
	var camera: Camera3D = rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	var caches: Array[Vector3] = []
	var vus := 0
	var saut := maxi(1, adosses.size() / 200)
	for k in range(0, adosses.size(), saut):
		var p: Vector3 = adosses[k][0]
		var mur: Vector3 = adosses[k][1]
		_joueur.global_position = Vector3(p.x, 0.05, p.z)
		_joueur.velocity = Vector3.ZERO
		rig.rotation.y = atan2(mur.x, mur.z)
		_joueur.cap = rig.rotation.y + PI
		for f in 6:
			await physics_frame
		await process_frame
		vus += 1
		var rayon := PhysicsRayQueryParameters3D.create(
				rig.global_position, camera.global_position, COUCHE_VU)
		if not espace.intersect_ray(rayon).is_empty():
			caches.append(p)
	_verifier(vus > 50 and caches.is_empty(), "%d places dos au mur, caméra derrière un mur visible : %d %s" % [
		vus, caches.size(), caches.slice(0, 6)])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
