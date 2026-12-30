extends SceneTree
## =============================================================================
## vignettes_montreur.gd — Les petites images de la fenêtre du montreur
## =============================================================================
##   godot --path . --resolution 432x324 -s res://outils/vignettes_montreur.gd
## Une par modèle de data/montrer.json, dans assets/interface/montreur/. À refaire quand un
## modèle change ou s'ajoute ; il faut un écran, même virtuel. Puis `godot --headless --import`.

const Montrer := preload("res://scripts/montrer.gd")
const DOSSIER := "res://assets/interface/montreur/"
const TAILLE := Vector2i(144, 108)
const MARGE := 1.08          # autour de sa sphère : rien n'est coupé par le bord


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var scene := Node3D.new()
	root.add_child(scene)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("#2b2723")
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("#aebccb")
	air.environment.ambient_light_energy = 0.8
	scene.add_child(air)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	soleil.light_energy = 1.8
	scene.add_child(soleil)
	var camera := Camera3D.new()
	camera.fov = 30.0
	scene.add_child(camera)
	for fiche: Dictionary in Montrer.donnees()["modeles"]:
		var fait := Montrer.fabriquer(scene, fiche)
		if fait.is_empty():
			print("absent : ", fiche["id"])
			continue
		_cacher_la_pierre(fait["corps"])  # le même fond pour tous : l'objet seul, sans sa pierre
		for i in 6:
			await process_frame
		var boite := _boite(fait["corps"])
		var vise := boite.get_center()
		# Tout entier dans l'image, quel que soit son côté : sa sphère tient dans l'angle de vue.
		var recul := boite.size.length() / 2.0 / sin(deg_to_rad(camera.fov) / 2.0) * MARGE
		camera.look_at_from_position(vise + Vector3(0.45, 0.6 if fiche.has("objet") else 0.18, 0.9).normalized() * recul, vise)
		for i in 3:
			await process_frame
		var image := root.get_texture().get_image()
		image.resize(TAILLE.x, TAILLE.y, Image.INTERPOLATE_LANCZOS)
		image.save_webp(DOSSIER + fiche["id"] + ".webp", true, 0.82)
		fait["corps"].free()
	print("petites images faites : ", DirAccess.get_files_at(DOSSIER).size())
	quit()


# La pierre qui porte une arme dans l'arène (montrer.gd) : une boîte posée à côté de l'objet.
static func _cacher_la_pierre(corps: Node3D) -> void:
	for enfant in corps.get_children():
		if enfant is MeshInstance3D and enfant.mesh is BoxMesh:
			enfant.visible = false


# Sur les os s'il y en a : la maille d'un corps peut être dans une autre unité.
static func _boite(corps: Node3D) -> AABB:
	var points: Array[Vector3] = []
	for squelette: Skeleton3D in corps.find_children("*", "Skeleton3D", true, false):
		for os in squelette.get_bone_count():
			points.append(squelette.global_transform * squelette.get_bone_global_pose(os).origin)
	if points.is_empty():
		for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
			if not maille.is_visible_in_tree():
				continue
			for i in 8:
				points.append(maille.global_transform * maille.get_aabb().get_endpoint(i))
	var boite := AABB(points[0], Vector3.ZERO)
	for point in points:
		boite = boite.expand(point)
	# L'os le plus haut est au cou ou au front : de la place pour la tête.
	if not corps.find_children("*", "Skeleton3D", true, false).is_empty():
		boite = boite.expand(boite.end + Vector3.UP * boite.size.y * 0.22)
	return boite
