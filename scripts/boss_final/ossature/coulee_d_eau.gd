extends MeshInstance3D
## =============================================================================
## coulee_d_eau.gd — Une coulée d'eau noire bordée d'écume
## =============================================================================
## Un seul tube pour toutes ; sa matière le pose le long d'un trajet de POINTS points.
##     Coulee.new(0.4, fiche).suivre(points)               du plus récent au plus ancien
##     Coulee.jaillir(parent, 0.3, fiche, lieu, vitesse, 1.1)   un jet, qui retombe et s'efface

const EAU := preload("res://scripts/boss_final/ossature/coulee_d_eau.gdshader")
const BRUIT := preload("res://assets/boss_final/neant/bruit.png")
const POINTS := 16
const COTES := 10
const LONGUEUR_S := 0.34  # d'un bout à l'autre d'un jet
const CHUTE := 9.0

static var _tube: ArrayMesh

var _habit := ShaderMaterial.new()
var _lieu := Vector3.ZERO
var _vitesse := Vector3.ZERO
var _vie_s := 0.0
var _age := 0.0


## [param fiche] : ses couleurs, « noire » et « ecume ».
func _init(rayon: float, fiche: Dictionary) -> void:
	name = "Coulee"
	if _tube == null:
		_tube = _faire_le_tube()
	mesh = _tube
	_habit.shader = EAU
	_habit.set_shader_parameter("bruit", BRUIT)
	_habit.set_shader_parameter("rayon", rayon)
	_habit.set_shader_parameter("reste", 1.0)
	_habit.set_shader_parameter("eau", Color(fiche["noire"]))
	_habit.set_shader_parameter("ecume", Color(fiche["ecume"]))
	material_override = _habit
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)  # sa place, seule sa matière la connaît
	top_level = true


static func jaillir(parent: Node3D, rayon: float, fiche: Dictionary, lieu: Vector3, vitesse: Vector3, vie_s: float) -> void:
	var jet := new(rayon, fiche)
	jet._lieu = lieu
	jet._vitesse = vitesse
	jet._vie_s = vie_s
	parent.add_child(jet)
	jet._process(0.0)


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	set_process(_vie_s > 0.0)  # un jet avance seul ; les autres, on leur donne leur trajet


func suivre(points: PackedVector3Array) -> void:
	_habit.set_shader_parameter("trajet", points)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _vie_s:
		queue_free()
		return
	var points := PackedVector3Array()
	for i in POINTS:
		var t := lerpf(_age, maxf(_age - LONGUEUR_S, 0.0), float(i) / (POINTS - 1))
		points.append(_lieu + _vitesse * t + Vector3.DOWN * CHUTE * 0.5 * t * t)
	suivre(points)
	_habit.set_shader_parameter("reste", 1.0 - smoothstep(0.5, 1.0, _age / _vie_s))


static func _faire_le_tube() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ANNEAUX := POINTS * 2
	for i in ANNEAUX + 1:
		for k in COTES + 1:
			outil.set_uv(Vector2(float(k) / COTES, float(i) / ANNEAUX))
			outil.set_normal(Vector3.UP)
			outil.add_vertex(Vector3.ZERO)
	for i in ANNEAUX:
		for k in COTES:
			var a := i * (COTES + 1) + k
			for rang: int in [a, a + 1, a + COTES + 2, a, a + COTES + 2, a + COTES + 1]:
				outil.add_index(rang)
	return outil.commit()
