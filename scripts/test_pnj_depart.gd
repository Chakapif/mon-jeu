extends SceneTree
## =============================================================================
## test_pnj_depart.gd — Le donneur de quête se voit dès le lancement
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pnj_depart.gd
##
## Sans fenêtre, on ne regarde pas l'image : on vérifie la géométrie vue par la
## caméra de départ (champ, distance, décors sur la ligne de vue) et la minimap.

const Calques := preload("res://scripts/calques.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le PNJ de quête vu du départ ===")
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	for i in 30:
		await physics_frame
	await process_frame

	var camera := root.get_camera_3d()
	var joueur: CharacterBody3D = scene.get_node("Player")
	var pnj: Node3D = scene.get_node("Pnjs/Maelle")
	var marque: Label3D = pnj.get_node("Marque")

	var distance := joueur.global_position.distance_to(pnj.global_position)
	_verifier(distance < 10.0, "à quelques mètres du départ : %.1f m" % distance)
	_verifier(pnj.is_visible_in_tree() and marque.is_visible_in_tree() and marque.text == "!",
		"« ! » au-dessus de sa tête")

	var points := {
		"pieds": pnj.global_position + Vector3(0.0, 0.2, 0.0),
		"buste": pnj.global_position + Vector3(0.0, 1.2, 0.0),
		"tête": pnj.global_position + Vector3(0.0, 1.9, 0.0),
		"« ! »": marque.global_position,
	}
	var ecran := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(-40.0)
	for nom in points:
		var p: Vector3 = points[nom]
		_verifier(not camera.is_position_behind(p) and ecran.has_point(camera.unproject_position(p)),
			"%s dans l'image : %s" % [nom, camera.unproject_position(p).round()])

	# Le joueur, au premier plan, ne doit pas la couvrir.
	var ecart := absf(camera.unproject_position(points["buste"]).x
		- camera.unproject_position(joueur.global_position + Vector3(0.0, 1.0, 0.0)).x)
	_verifier(ecart > 80.0, "à côté du joueur : %d pixels d'écart" % ecart)

	# Les décors sans collision cachent aussi : on teste les triangles des
	# maillages (la boîte d'un grand arbre englobe la caméra sans rien cacher).
	var caches: Array[String] = []
	for visuel: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if pnj.is_ancestor_of(visuel) or joueur.is_ancestor_of(visuel) or visuel.mesh == null \
				or not visuel.is_visible_in_tree() or scene.get_node("Terrain").is_ancestor_of(visuel):
			continue
		var boite: AABB = visuel.global_transform * visuel.get_aabb()
		var faces := PackedVector3Array()
		for nom in points:
			if boite.intersects_segment(camera.global_position, points[nom]) == null:
				continue
			if faces.is_empty():
				faces = visuel.mesh.get_faces()
			if _coupe(faces, visuel.global_transform.affine_inverse(),
					camera.global_position, points[nom]):
				caches.append("%s devant %s" % [scene.get_path_to(visuel), nom])
	_verifier(caches.is_empty(), "aucun décor entre la caméra et le PNJ : %s" % str(caches))

	# Et le relief ou un mur : rayon de physique.
	for nom in points:
		var rayon := PhysicsRayQueryParameters3D.create(camera.global_position, points[nom], Calques.OBSTACLES,
			[joueur.get_rid(), pnj.get_rid()] if pnj is CollisionObject3D else [joueur.get_rid()])
		var touche := camera.get_world_3d().direct_space_state.intersect_ray(rayon)
		_verifier(touche.is_empty() or touche.collider == pnj or pnj.is_ancestor_of(touche.collider),
			"ligne de vue libre vers %s" % nom)

	var vue: Control = scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	var points_verts: Array = vue.reperes().filter(func(r): return r.genre == "pnj")
	_verifier(points_verts.size() == 1 and points_verts[0].symbole == "!",
		"point vert avec « ! » sur la minimap")

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Le segment [param de]-[param vers] (monde) traverse-t-il ces triangles ?
func _coupe(faces: PackedVector3Array, vers_local: Transform3D, de: Vector3, vers: Vector3) -> bool:
	var a := vers_local * de
	var b := vers_local * vers
	for i in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
