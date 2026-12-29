extends Node3D
## Le halo d'un objet divin tombé par terre : une couronne d'or en relief, posée sur la pente
## du sol, un anneau blanc qui flotte au-dessus, et des étincelles qui montent. Du métal qui
## prend la lumière, jamais une tache plate. Créé par objet_au_sol.gd.

const Calques := preload("res://scripts/calques.gd")

const OR := Color("f2b632")
const BLANC := Color("fff6dc")
const RAYON := 0.62       # m, sous un objet couché
const RAYONS := 12        # pointes de la couronne, une longue sur deux
const FLOTTE := 0.16      # m au-dessus du sol
const TOUR_S := 14.0      # l'anneau blanc fait un tour

var _anneau: Node3D


func _ready() -> void:
	var dorure := _metal(OR, 0.5)
	add_child(_tore(RAYON, 0.045, dorure, 0.03))
	add_child(_couronne(dorure))
	_anneau = _tore(RAYON * 0.8, 0.014, _metal(BLANC, 1.1), FLOTTE)
	_anneau.rotation.x = 0.12  # penché : on le voit tourner
	add_child(_anneau)
	add_child(_etincelles())
	var lueur := OmniLight3D.new()
	lueur.light_color = Color(1.0, 0.86, 0.55)
	lueur.light_energy = 1.2
	lueur.omni_range = 2.5
	lueur.position.y = 0.6
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = 20.0
	lueur.distance_fade_length = 8.0
	add_child(lueur)


func _process(delta: float) -> void:
	if visible:
		_anneau.rotation.y = fmod(_anneau.rotation.y + delta * TAU / TOUR_S, TAU)


## L'objet est arrivé : le halo se couche sur la pente et se montre.
func poser() -> void:
	var ici := global_position
	var touche := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 0.5, ici + Vector3.DOWN * 0.5, Calques.DECOR))
	if not touche.is_empty():
		quaternion = Quaternion(Vector3.UP, touche["normal"])
	visible = true


func _metal(couleur: Color, eclat: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.metallic = 0.7
	matiere.roughness = 0.3
	matiere.emission_enabled = true
	matiere.emission = couleur
	matiere.emission_energy_multiplier = eclat
	return matiere


func _tore(rayon: float, epaisseur: float, matiere: Material, haut: float) -> MeshInstance3D:
	var forme := TorusMesh.new()
	forme.inner_radius = rayon - epaisseur
	forme.outer_radius = rayon + epaisseur
	forme.rings = 48
	forme.ring_segments = 8
	forme.material = matiere
	var vue := MeshInstance3D.new()
	vue.mesh = forme
	vue.position.y = haut
	return vue


# Des pointes couchées vers le dehors, à deux pans : un soleil forgé.
func _couronne(matiere: Material) -> MultiMeshInstance3D:
	var pointe := PrismMesh.new()
	pointe.size = Vector3(0.13, 0.3, 0.07)
	pointe.material = matiere
	var toutes := MultiMesh.new()
	toutes.transform_format = MultiMesh.TRANSFORM_3D
	toutes.mesh = pointe
	toutes.instance_count = RAYONS
	for i in RAYONS:
		var longueur := 1.0 if i % 2 == 0 else 0.6
		var couchee := Basis(Vector3.RIGHT, PI / 2.0).scaled_local(Vector3(1.0, longueur, 1.0))
		var place := Transform3D(couchee, Vector3(0.0, 0.035, RAYON + 0.05 + 0.15 * longueur))
		toutes.set_instance_transform(i, Transform3D(Basis(Vector3.UP, TAU * i / RAYONS), Vector3.ZERO) * place)
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = toutes
	return vue


func _etincelles() -> CPUParticles3D:
	var grain := SphereMesh.new()
	grain.radius = 0.012
	grain.height = 0.024
	grain.radial_segments = 6
	grain.rings = 3
	grain.material = _metal(BLANC, 2.0)
	var taille := Curve.new()
	for point: Vector2 in [Vector2(0.0, 0.0), Vector2(0.2, 1.0), Vector2(1.0, 0.0)]:
		taille.add_point(point)
	var effet := CPUParticles3D.new()
	effet.mesh = grain
	effet.amount = 14
	effet.lifetime = 2.2
	effet.preprocess = 2.2
	effet.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	effet.emission_ring_axis = Vector3.UP
	effet.emission_ring_radius = RAYON
	effet.emission_ring_inner_radius = RAYON * 0.7
	effet.emission_ring_height = 0.02
	effet.direction = Vector3.UP
	effet.spread = 6.0
	effet.gravity = Vector3.ZERO
	effet.initial_velocity_min = 0.2
	effet.initial_velocity_max = 0.45
	effet.scale_amount_curve = taille
	effet.visibility_range_end = 40.0
	return effet
