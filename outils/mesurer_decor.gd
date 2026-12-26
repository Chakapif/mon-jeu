extends SceneTree
## =============================================================================
## mesurer_decor.gd — ce que le décor coûte à dessiner, avec et sans découpe
## =============================================================================
## Ouvre UNE fenêtre (les compteurs de rendu valent zéro en --headless) et se
## ferme seul. Aucune image par seconde : seulement des comptes.
##
## Usage :
##   godot --path . --script res://outils/mesurer_decor.gd
##
## Colonnes :
##   dessins, primitives : compteurs de Godot (image + ombres). ATTENTION : un
##     MultiMesh ne compte ses triangles que pour UN exemplaire.
##   arbres : arbres, rochers et buissons des MultiMesh réellement envoyés
##     (champ de la caméra + distance), calculés ici.
##   tri_reels : leurs triangles, au niveau de détail maximal.

const TITRE := "mesure-bulle-decor"
const LIEUX := {"depart": Vector2(0, 0), "foret": Vector2(-36, 32), "chateau": Vector2(47, -9)}
## Rotation de la caméra : direction regardée (le château est vers l'est).
const DIRECTIONS := {"nord": 0.0, "ouest": 90.0, "sud": 180.0, "est": 270.0}
## Côté des cases en mètres ; 0 = sans découpe.
const VARIANTES := [0, 40, 80]


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_mesurer()


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _mesurer() -> void:
	root.size = Vector2i(1280, 720)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	DisplayServer.window_set_title(TITRE)
	# Scène figée : mêmes images d'une variante à l'autre.
	var joueur: Node3D = main.get_node("Player")
	joueur.set_physics_process(false)
	main.get_node("Ennemis").process_mode = Node.PROCESS_MODE_DISABLED
	var pivot: Node3D = joueur.get_node("CameraPivot")
	var camera: Camera3D = pivot.get_node("PitchPivot/SpringArm3D/Camera3D")
	var bulle: Node = main.get_node("BulleDecor")
	await _images(10)

	print("cases;lieu;direction;dessins;primitives;arbres;tri_reels")
	for cote: int in VARIANTES:
		if cote == 0:
			bulle.defaire()
		else:
			bulle.taille_case = cote
			bulle.construire()
		var paquets := _paquets(main)
		for lieu in LIEUX:
			var p: Vector2 = LIEUX[lieu]
			joueur.global_position = Vector3(p.x, _sol(main, p), p.y)
			for direction in DIRECTIONS:
				pivot.rotation.y = deg_to_rad(DIRECTIONS[direction])
				for i in 3:
					await physics_frame
				await _images(3)
				var envoyes := _envoyes(paquets, camera)
				print("%d;%s;%s;%d;%d;%d;%d" % [cote, lieu, direction,
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
					envoyes.x, envoyes.y])
	quit()


func _sol(main: Node, p: Vector2) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.y), Vector3(p.x, -50, p.y), 1)
	var exclus: Array[RID] = []
	for i in 30:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if touche.collider == main.get_node("Terrain/Sol"):
			return touche.position.y
		exclus.append(touche.rid)
	return 0.0


## [nœud, boîte au monde, nombre d'exemplaires, triangles par exemplaire]
func _paquets(main: Node) -> Array:
	var liste := []
	# find_children parcourt aussi les enfants « internes » : les cases y sont.
	for n: MultiMeshInstance3D in main.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := n.multimesh
		if not n.is_visible_in_tree():
			continue
		liste.append([n, n.global_transform * n.get_aabb(), mm.instance_count,
			mm.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3])
	return liste


func _envoyes(paquets: Array, camera: Camera3D) -> Vector2i:
	var total := Vector2i.ZERO
	var plans := camera.get_frustum()
	for p in paquets:
		var noeud: MultiMeshInstance3D = p[0]
		var boite: AABB = p[1]
		var limite := noeud.visibility_range_end
		if limite > 0.0 and camera.global_position.distance_to(boite.get_center()) > limite:
			continue
		var dehors := false
		for plan: Plane in plans:
			var coins := range(8).filter(func(c): return not plan.is_point_over(boite.get_endpoint(c)))
			dehors = dehors or coins.is_empty()
		if not dehors:
			total += Vector2i(p[2], p[2] * p[3])
	return total
