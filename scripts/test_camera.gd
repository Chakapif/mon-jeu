extends SceneTree
## =============================================================================
## test_camera.gd — Caméra : terrain, murs, arbres et fluidité
## =============================================================================
##   godot --headless --path . -s res://scripts/test_camera.gd

## [zoom, inclinaison en degrés] : les cinq réglages de l'issue #73.
const REGLAGES := [[5.0, -20.0], [5.0, 10.0], [8.0, 0.0], [8.0, 10.0], [8.0, 20.0]]
const COTE := 10        # grille de COTE × COTE caméras posées en même temps
const PASSES := 30      # décalages successifs de la grille
const ETENDUE := 60.0   # demi-côté de la zone parcourue (m)

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la caméra ===")
	await _tester_terrain()
	await _tester_obstacles()
	await _tester_fluidite()
	print("RESUME : %d tests, %d échecs" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


## Caméra sur tout le terrain, dans toutes les directions : jamais sous le sol.
func _tester_terrain() -> void:
	var terrain: Node3D = load("res://scenes/terrain.tscn").instantiate()
	root.add_child(terrain)
	var sol: CollisionObject3D = terrain.find_child("Sol", true, false)
	var modele: Node = load("res://scenes/player.tscn").instantiate()
	var pivot := modele.get_node("CameraPivot")
	var rigs: Array[Node3D] = []
	for i in COTE * COTE:
		var rig: Node3D = pivot.duplicate()
		root.add_child(rig)
		rigs.append(rig)
	modele.free()
	await _images_physiques(2)

	var hauteur_pivot := 1.3
	var pas := 2.0 * ETENDUE / COTE
	for reglage in REGLAGES:
		var releves := 0
		var sous_le_sol := 0
		var profondeur := 0.0
		var hasard := RandomNumberGenerator.new()
		hasard.seed = 73
		for passe in PASSES:
			for i in rigs.size():
				var x := -ETENDUE + (i % COTE + hasard.randf()) * pas
				var z := -ETENDUE + (floorf(float(i) / COTE) + hasard.randf()) * pas
				var y := _hauteur_sol(sol, x, z)
				rigs[i].global_position = Vector3(x, y + hauteur_pivot, z)
				rigs[i].rotation.y = hasard.randf() * TAU
				rigs[i].get_node("PitchPivot").rotation.x = deg_to_rad(reglage[1])
				rigs[i].get_node("PitchPivot/SpringArm3D").spring_length = reglage[0]
			await _images_physiques(2)
			for rig in rigs:
				var camera: Camera3D = rig.get_node("PitchPivot/SpringArm3D/Camera3D")
				var lieu := camera.global_position
				var y := _hauteur_sol(sol, lieu.x, lieu.z)
				releves += 1
				if lieu.y < y:
					sous_le_sol += 1
					profondeur = maxf(profondeur, y - lieu.y)
		_verifier(sous_le_sol == 0, "zoom %d, inclinaison %d : %d passages sous le sol sur %d (max %.2f m)"
			% [reglage[0], reglage[1], sous_le_sol, releves, profondeur])
	for rig in rigs:
		rig.free()
	terrain.free()


func _hauteur_sol(sol: CollisionObject3D, x: float, z: float) -> float:
	var exclus: Array[RID] = []
	while true:
		var requete := PhysicsRayQueryParameters3D.create(
			Vector3(x, 200.0, z), Vector3(x, -50.0, z), 1, exclus)
		var touche := root.world_3d.direct_space_state.intersect_ray(requete)
		if touche.is_empty():
			return -INF
		if touche.collider == sol:
			return touche.position.y
		exclus.append(touche.rid)
	return -INF


## La caméra traverse les arbres, mais pas les murs ; le reste les voit encore.
func _tester_obstacles() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var joueur: CharacterBody3D = scene.get_node("Player")
	var arbres := scene.find_children("Tree*", "StaticBody3D", true, false)
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	var tirs := load("res://scripts/projectile.gd")
	var oublis := 0
	for arbre: StaticBody3D in arbres:
		var calque := arbre.collision_layer
		if calque & joueur.collision_mask == 0 or calque & ennemi.collision_mask == 0 \
				or calque & tirs.MASQUE_JOUEUR == 0 or calque & tirs.MASQUE_ENNEMI == 0:
			oublis += 1
	ennemi.free()
	_verifier(arbres.size() >= 500 and oublis == 0,
		"%d arbres, %d ignorés par le joueur, les ennemis ou les projectiles" % [arbres.size(), oublis])
	var navigation: GDScript = load("res://scripts/navigation_ennemis.gd")
	var carte: Node = navigation.new()
	carte._racine = scene
	scene.add_child(carte)
	_verifier(carte._maillage.geometry_collision_mask & arbres[0].collision_layer != 0,
		"les chemins des ennemis contournent les arbres")

	joueur.set_physics_process(false)
	var rig: Node3D = joueur.get_node("CameraPivot")
	var bras: SpringArm3D = rig.get_node("PitchPivot/SpringArm3D")
	rig.get_node("PitchPivot").rotation.x = 0.0
	bras.spring_length = 5.0
	# Le bras part vers +Z : l'obstacle est 2,5 m derrière le joueur.
	var arbre: Node3D = arbres[0]
	await _placer(joueur, arbre.global_position + Vector3(0, 0, -2.5))
	_verifier(bras.get_hit_length() > 4.9, "arbre derrière : bras à %.2f m sur 5" % bras.get_hit_length())

	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(6.0, 6.0, 0.5)
	mur.add_child(forme)
	scene.add_child(mur)
	mur.global_position = Vector3(0.0, 61.0, 0.0)
	await _placer(joueur, Vector3(0.0, 60.0, -2.5))
	_verifier(bras.get_hit_length() < 2.5, "mur derrière : bras à %.2f m sur 5" % bras.get_hit_length())
	scene.free()


func _placer(joueur: Node3D, lieu: Vector3) -> void:
	joueur.global_position = lieu
	await _images_physiques(3)


## Entre deux images physiques, le joueur et la caméra doivent quand même
## avancer ; et une téléportation ne doit pas être « glissée ».
func _tester_fluidite() -> void:
	var cadence := Engine.physics_ticks_per_second
	# Peu d'images physiques : il y en a forcément entre elles, même sur une
	# machine chargée.
	Engine.physics_ticks_per_second = 10
	Engine.max_fps = 120
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var joueur: CharacterBody3D = scene.get_node("Player")
	var camera: Camera3D = joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	await _images_physiques(5)
	Input.action_press("avancer")
	await _images_physiques(3)
	var entre := 0
	var joueur_fixe := 0
	var camera_fixe := 0
	var image_physique := -1
	var avant_joueur := Vector3.ZERO
	var avant_camera := Vector3.ZERO
	for i in 2000:
		await process_frame
		var lieu_joueur := joueur.get_global_transform_interpolated().origin
		var lieu_camera := camera.get_camera_transform().origin
		if Engine.get_physics_frames() == image_physique:
			entre += 1
			joueur_fixe += int(lieu_joueur.distance_to(avant_joueur) < 0.0001)
			camera_fixe += int(lieu_camera.distance_to(avant_camera) < 0.0001)
		image_physique = Engine.get_physics_frames()
		avant_joueur = lieu_joueur
		avant_camera = lieu_camera
		if entre >= 40:
			break
	Input.action_release("avancer")
	_verifier(entre >= 40 and joueur_fixe == 0, "joueur immobile sur %d images intermédiaires sur %d" % [joueur_fixe, entre])
	_verifier(entre >= 40 and camera_fixe == 0, "caméra immobile sur %d images intermédiaires sur %d" % [camera_fixe, entre])

	# Retour au départ après une mort.
	var depart := joueur.global_position
	joueur.global_position = depart + Vector3(20.0, 0.0, 0.0)
	joueur.reset_physics_interpolation()
	await _images_physiques(2)
	root.get_node("Joueur").personnage.definir_pv(0)
	await process_frame
	await process_frame
	var ecart := joueur.get_global_transform_interpolated().origin.distance_to(joueur.global_position)
	_verifier(ecart < 0.01 and joueur.global_position.distance_to(scene.get_node("SpawnPoint").global_position) < 2.0,
		"retour au départ sans glissade (écart affiché : %.2f m)" % ecart)
	Engine.physics_ticks_per_second = cadence
	Engine.max_fps = 0
	scene.free()


func _images_physiques(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _verifier(condition: bool, message: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("  [%s] %s" % ["OK" if condition else "ECHEC", message])
