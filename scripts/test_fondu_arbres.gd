extends SceneTree
## =============================================================================
## test_fondu_arbres.gd — Aucun arbre ne bouche la vue sur le joueur
## =============================================================================
##   godot --headless --path . -s res://scripts/test_fondu_arbres.gd
##
## Sans écran, on ne regarde pas l'image : on tire des rayons de la caméra à
## travers l'écran (et vers le chevalier), on relève à quelle profondeur ils
## coupent les maillages des arbres, et on vérifie que le matériau touché y est
## effacé.

const HAUTEURS := [0.2, 0.9, 1.5]  # pieds, buste, tête du chevalier (m)

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du fondu des arbres ===")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images()
	var joueur: Node3D = scene.get_node("Player")
	var camera: Camera3D = joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	var bras: SpringArm3D = camera.get_parent()

	# Au point de départ, en tournant la caméra d'un tour complet.
	var rig: Node3D = joueur.get_node("CameraPivot")
	var lacet_initial := rig.rotation.y
	for zoom in [5.0, 8.0]:
		bras.spring_length = zoom
		var pire_pris := 0.0
		var pire_visible := 0.0
		var arbres := {}
		for i in 16:
			rig.rotation.y = lacet_initial + i * TAU / 16.0
			await _images()
			var releve := _relever(scene, camera, _rayons_ecran(camera, joueur))
			pire_pris = maxf(pire_pris, releve.pris)
			pire_visible = maxf(pire_visible, releve.visible)
			for nom in releve.arbres:
				arbres[nom] = true
			if i == 0:
				print("  zoom %.0f, regard de départ : %.1f %% de l'écran pris devant le joueur, %.1f %% bouché"
					% [zoom, releve.pris, releve.visible])
		_verifier(arbres.has("Tree_25"),
			"zoom %.0f : en tournant, jusqu'à %.0f %% de l'écran pris par %s" % [zoom, pire_pris, arbres.keys()])
		_verifier(pire_visible == 0.0, "zoom %.0f : au pire %.1f %% de l'écran bouché" % [zoom, pire_visible])
	rig.rotation.y = lacet_initial
	bras.spring_length = 5.0
	await _images()

	# Un tronc entre la caméra et le chevalier.
	joueur.set_physics_process(false)
	var arbre: Node3D = scene.find_child("Tree_25", true, false)
	joueur.global_position = arbre.global_position + Vector3(0, 0, -2.5)
	await _images()
	var cibles: Array = HAUTEURS.map(func(h): return joueur.global_position + Vector3.UP * h)
	var derriere := _relever(scene, camera, cibles)
	_verifier(derriere.pris > 0.0, "tronc entre la caméra et le chevalier : %.0f %% de ses points" % derriere.pris)
	_verifier(derriere.visible == 0.0, "chevalier derrière un tronc : %.0f %% de ses points bouchés" % derriere.visible)

	var fondu: Node = joueur.get_node_or_null("FonduArbres")
	var materiaux: Array = fondu.materiaux if fondu != null else []
	_verifier(materiaux.size() >= 6, "%d matériaux d'arbres réglés" % materiaux.size())
	var rochers: Array = scene.find_children("Rochers_*", "MultiMeshInstance3D", true, false)
	rochers.append_array(scene.find_children("Buissons_*", "MultiMeshInstance3D", true, false))
	var touches := rochers.filter(func(paquet): return paquet.multimesh.mesh.surface_get_material(0) in materiaux)
	_verifier(not rochers.is_empty() and touches.is_empty(), "rochers et buissons ne s'effacent pas")

	for longueur in [2.0, 8.0]:
		bras.spring_length = longueur
		await _images()
		var fin: float = materiaux[0].distance_fade_max_distance if materiaux.size() > 0 else -1.0
		_verifier(absf(fin - (bras.get_hit_length() - 0.3)) < 0.06,
			"zoom %.0f : effacement jusqu'à %.2f m (bras %.2f m)" % [longueur, fin, bras.get_hit_length()])

	print("RESUME : %d tests, %d échecs" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


## Points visés, juste devant le corps du joueur, qui couvrent l'écran (16:9).
func _rayons_ecran(camera: Camera3D, joueur: Node3D) -> Array:
	var base := camera.global_basis
	var profondeur := _devant_le_joueur(camera)
	var demi := tan(deg_to_rad(camera.fov) / 2.0) * profondeur
	var points := []
	for colonne in 32:
		for ligne in 18:
			var u := (colonne + 0.5) / 16.0 - 1.0
			var v := (ligne + 0.5) / 9.0 - 1.0
			points.append(camera.global_position - base.z * profondeur
				+ base.x * u * demi * 16.0 / 9.0 + base.y * v * demi)
	return points


## Profondeur de l'avant du corps du joueur : le bout du bras moins sa capsule.
func _devant_le_joueur(camera: Camera3D) -> float:
	return (camera.get_parent() as SpringArm3D).get_hit_length() - 0.35


## Part des segments caméra -> cible coupés par un arbre ("pris"), et part de
## ceux dont une coupure reste entièrement affichée ("visible"), en %.
func _relever(scene: Node, camera: Camera3D, cibles: Array) -> Dictionary:
	var oeil := camera.global_position
	var avant := -camera.global_basis.z
	var pris := {}
	var visibles := {}
	var arbres := {}
	for maillage: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var corps: Node = maillage.get_parent()
		while corps != null and not corps is StaticBody3D:
			corps = corps.get_parent()
		if corps == null or not String(corps.name).begins_with("Tree"):
			continue
		var triangles := maillage.mesh.generate_triangle_mesh()
		var inverse := maillage.global_transform.affine_inverse()
		var materiau: BaseMaterial3D = maillage.mesh.surface_get_material(0)
		for i in cibles.size():
			# On s'arrête devant le corps : ce qui est derrière ne bouche rien.
			var vers: Vector3 = cibles[i] - oeil
			var cible := oeil + vers * minf(1.0, _devant_le_joueur(camera) / vers.dot(avant))
			var depart := oeil
			# Toutes les faces traversées, pas seulement la première.
			for essai in 16:
				var touche := triangles.intersect_segment(inverse * depart, inverse * cible)
				if touche.is_empty():
					break
				var lieu: Vector3 = maillage.global_transform * touche.position
				pris[i] = true
				arbres[String(corps.name)] = true
				var fondu := materiau.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
				if not fondu or (lieu - oeil).dot(avant) >= materiau.distance_fade_max_distance:
					visibles[i] = true
				depart = lieu + (cible - oeil).normalized() * 0.01
	return {
		"pris": 100.0 * pris.size() / cibles.size(),
		"visible": 100.0 * visibles.size() / cibles.size(),
		"arbres": arbres.keys(),
	}


func _images() -> void:
	for i in 4:
		await physics_frame
	await process_frame
	await process_frame  # le signal précède les _process des nœuds


func _verifier(condition: bool, message: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("  [%s] %s" % ["OK" if condition else "ECHEC", message])
