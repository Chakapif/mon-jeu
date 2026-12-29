extends Node3D
## =============================================================================
## oeuf_dragon.gd — L'œuf : des écailles sombres qui rougeoient quand il chauffe
## =============================================================================
## Purement visuel, fait par Godot : un profil d'œuf tourné sur lui-même et un bruit
## cellulaire pour les écailles. « chaleur », de 0 à 1 : la lueur entre les écailles ;
## près de 1, il bouge. eclore() le fait éclater, puis le retire.

const MATIERE := preload("res://scripts/oeuf_dragon.gdshader")
const TOURS := 28
const ETAGES := 18
const MORCEAUX := 16

static var _forme: ArrayMesh
static var _images: Array[NoiseTexture2D] = []

var chaleur := 0.0:
	set(valeur):
		chaleur = clampf(valeur, 0.0, 1.0)
		_matiere.set_shader_parameter("chaleur", chaleur)
var hauteur := 0.75

var _matiere := ShaderMaterial.new()
var _corps := MeshInstance3D.new()


func _init(haut := 0.75) -> void:
	hauteur = haut
	_matiere.shader = MATIERE


func _ready() -> void:
	_matiere.set_shader_parameter("ecailles", _bruit(false))
	_matiere.set_shader_parameter("relief", _bruit(true))
	_corps.mesh = _tourner_le_profil()
	_corps.scale = Vector3.ONE * hauteur
	_corps.material_override = _matiere
	_corps.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # il tremble à l'image
	add_child(_corps)


func _process(_delta: float) -> void:
	# Il ne tremble que sur la fin, par à-coups.
	var t := Time.get_ticks_msec() / 1000.0
	var force := smoothstep(0.7, 1.0, chaleur) * maxf(sin(t * 1.7), 0.0)
	_corps.rotation = Vector3(sin(t * 23.0), 0.0, cos(t * 19.0)) * 0.05 * force


## Des éclats de coquille, un peu de fumée, et il n'est plus là.
func eclore() -> void:
	_corps.visible = false
	var eclats := CPUParticles3D.new()
	var morceau := PrismMesh.new()
	morceau.size = Vector3(0.16, 0.18, 0.03) * hauteur * 1.4
	morceau.material = _matiere
	eclats.mesh = morceau
	eclats.amount = MORCEAUX
	eclats.one_shot = true
	eclats.explosiveness = 1.0
	eclats.lifetime = 1.6
	eclats.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	eclats.emission_sphere_radius = hauteur * 0.3
	eclats.position.y = hauteur * 0.5
	eclats.direction = Vector3.UP
	eclats.spread = 75.0
	eclats.initial_velocity_min = 1.5
	eclats.initial_velocity_max = 3.6
	eclats.angular_velocity_min = -420.0
	eclats.angular_velocity_max = 420.0
	eclats.gravity = Vector3(0.0, -9.0, 0.0)
	add_child(eclats)
	eclats.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(queue_free)


# Gros en bas, plus étroit en haut ; une hauteur de 1 m, posé sur le sol.
static func _tourner_le_profil() -> ArrayMesh:
	if _forme != null:
		return _forme
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for etage in ETAGES + 1:
		var part := float(etage) / ETAGES
		var angle := PI * part
		var large := sin(angle) * 0.36 * (1.0 + 0.2 * cos(angle))
		for tour in TOURS + 1:
			var a := TAU * tour / TOURS
			outil.set_uv(Vector2(3.0 * tour / TOURS, 2.4 * part))
			outil.add_vertex(Vector3(sin(a) * large, 0.5 - 0.5 * cos(angle), cos(a) * large))
	for etage in ETAGES:
		for tour in TOURS:
			var i := etage * (TOURS + 1) + tour
			for coin: int in [i, i + TOURS + 1, i + 1, i + 1, i + TOURS + 1, i + TOURS + 2]:
				outil.add_index(coin)
	outil.generate_normals()
	outil.generate_tangents()
	_forme = outil.commit()
	return _forme


# Les cellules du bruit de Godot, étirées, font les écailles ; la même en relief.
static func _bruit(en_relief: bool) -> NoiseTexture2D:
	if _images.is_empty():
		for relief in [false, true]:
			var bruit := FastNoiseLite.new()
			bruit.noise_type = FastNoiseLite.TYPE_CELLULAR
			bruit.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			bruit.cellular_jitter = 0.7
			bruit.frequency = 0.045
			bruit.fractal_type = FastNoiseLite.FRACTAL_NONE
			var image := NoiseTexture2D.new()
			image.width = 256
			image.height = 256
			image.seamless = true
			image.generate_mipmaps = true
			image.as_normal_map = relief
			image.bump_strength = 6.0
			image.noise = bruit
			_images.append(image)
	return _images[1 if en_relief else 0]
