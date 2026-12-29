extends Node3D
## =============================================================================
## feu_de_camp.gd — Un feu de camp : pierres, bûches noircies et vraies flammes
## =============================================================================
## Les flammes viennent de Pyrolux (assets/effets/pyrolux_fx). Les pierres et les bûches
## sont des formes de Godot, dans les matières du décor. Groupe « feux » : ce qui a besoin
## de chaleur (oeuf_de_la_carte.gd) les trouve là. On ne se cogne pas dedans.

const GROUPE := "feux"
const FLAMMES := "res://assets/effets/pyrolux_fx/presets/3d/fire_campfire.tscn"
const PIERRES := 11
const RAYON_M := 0.62
const BUCHES := 4


func _ready() -> void:
	add_to_group(GROUPE)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(global_position.snappedf(0.1))
	_poser_les_pierres(hasard)
	_poser_les_buches(hasard)
	add_child((load(FLAMMES) as PackedScene).instantiate())


func _poser_les_pierres(hasard: RandomNumberGenerator) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = load("res://assets/matieres/roche.webp")
	matiere.normal_enabled = true
	matiere.normal_texture = load("res://assets/matieres/roche_relief.webp")
	matiere.albedo_color = Color(0.55, 0.52, 0.5)  # la suie
	matiere.uv1_triplanar = true
	matiere.uv1_world_triplanar = true
	matiere.uv1_scale = Vector3.ONE * 1.3
	var forme := SphereMesh.new()
	forme.radius = 0.5
	forme.height = 1.0
	forme.radial_segments = 7  # peu de côtés : une pierre, pas une bille
	forme.rings = 4
	for i in PIERRES:
		var pierre := MeshInstance3D.new()
		pierre.mesh = forme
		pierre.material_override = matiere
		var a := TAU * (i + hasard.randf_range(-0.2, 0.2)) / PIERRES
		pierre.position = Vector3(sin(a), 0.0, cos(a)) * RAYON_M * hasard.randf_range(0.95, 1.1) + Vector3.UP * 0.05
		pierre.scale = Vector3(hasard.randf_range(0.28, 0.42), hasard.randf_range(0.18, 0.3), hasard.randf_range(0.24, 0.34))
		pierre.rotation = Vector3(hasard.randf_range(-0.3, 0.3), a + hasard.randf_range(-0.5, 0.5), hasard.randf_range(-0.3, 0.3))
		add_child(pierre)


func _poser_les_buches(hasard: RandomNumberGenerator) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = load("res://assets/matieres/terre.webp")
	matiere.normal_enabled = true
	matiere.normal_texture = load("res://assets/matieres/terre_relief.webp")
	matiere.albedo_color = Color(0.16, 0.12, 0.1)  # le bois brûlé
	matiere.uv1_scale = Vector3(1.0, 3.0, 1.0)
	matiere.roughness = 1.0
	for i in BUCHES:
		var buche := MeshInstance3D.new()
		var forme := CylinderMesh.new()
		forme.top_radius = hasard.randf_range(0.05, 0.07)
		forme.bottom_radius = forme.top_radius * 1.2
		forme.height = hasard.randf_range(0.75, 0.95)
		forme.radial_segments = 9
		buche.mesh = forme
		buche.material_override = matiere
		var a := TAU * (i + hasard.randf_range(-0.15, 0.15)) / BUCHES
		buche.position = Vector3(sin(a), 0.0, cos(a)) * 0.2 + Vector3.UP * 0.2
		# Couchées vers le centre, l'une contre l'autre.
		buche.basis = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -1.05)
		add_child(buche)
