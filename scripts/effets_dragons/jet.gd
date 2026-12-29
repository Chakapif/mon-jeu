extends Node3D
## Le feu qui tombe de la gueule du dragon volant pendant qu'il survole son mur. On sait
## d'avance où sera la gueule à chaque instant : tout est semé d'un coup, rien ne suit.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const Rayon := preload("res://scripts/effets_dragons/rayon.gd")
const CHUTE_S := 0.42

var temps := 0.0
var _duree := 1.0
var _nuees: Array[MultiMeshInstance3D] = []
var _rayon: Rayon
var _gueules: PackedVector3Array
var _sols: PackedVector3Array
var _fin := 1.0   # il cesse de cracher à ce moment


func _init() -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("effets_dragons")


## [param gueules] et [param sols] : les places successives, à intervalles égaux ; [param rayon] :
## les rayons du cœur (rayon.gd).
func cracher(matiere: Dictionary, combien: int, rayon: Dictionary, gueules: PackedVector3Array, sols: PackedVector3Array, duree: float) -> void:
	_duree = duree
	_fin = duree
	_gueules = gueules
	_sols = sols
	global_transform = Transform3D(Basis.IDENTITY, gueules[0])
	var feu := PackedFloat32Array()
	var braises := PackedFloat32Array()
	for i in combien:
		var ou := (i + randf()) / combien * (gueules.size() - 1)
		var a := mini(int(ou), gueules.size() - 2)
		var depart := gueules[a].lerp(gueules[a + 1], ou - a) - gueules[0]
		var vise := sols[a].lerp(sols[a + 1], ou - a) - gueules[0] + Vector3(randf_range(-1.6, 1.6), 0.6, randf_range(-1.6, 1.6))
		var naissance := duree * ou / (gueules.size() - 1)
		Nuees.grain(feu, depart, (vise - depart) / CHUTE_S, naissance, CHUTE_S * 1.1, randf_range(2.4, 4.4), Vector3(0, 0, randf_range(-3, 3)), randf(), 0.3, randf())
		if i % 2 == 0:
			Nuees.grain(braises, depart, (vise - depart) / CHUTE_S * randf_range(0.5, 0.9) + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), naissance,
				randf_range(0.7, 1.3), randf_range(0.06, 0.13), Vector3(3.0, 0.5, 1.0), randf(), 0.0, 0.0, 2.2)
	var teintes := {"teinte": Color(matiere["feu"]), "coeur": Color(matiere["coeur"])}
	_nuees = [Nuees.nuee(self, Nuees.FEU, Nuees.carre(), feu, teintes.merged({"teinter": matiere["teinter"], "image_0": 1.0, "image_1": 11.0, "etire": Nuees.JET, "clair": 1.0})),
		Nuees.nuee(self, Nuees.ETINCELLES, Nuees.carre(), braises, teintes)]
	_rayon = Rayon.new()
	add_child(_rayon)
	_rayon.allumer(rayon, teintes)
	get_node("/root/Debug").noter("combat", "rayon de feu du dragon volant : %.1f s, tombe de %.0f m" % [duree, gueules[0].y - sols[0].y])


## Il s'arrête de cracher : ce qui est déjà parti finit sa chute.
func couper() -> void:
	if temps < _fin:
		get_node("/root/Debug").noter("combat", "rayon de feu du dragon volant coupé à %.1f s" % temps)
	_fin = minf(_fin, temps)
	for nuage in _nuees:
		nuage.multimesh.visible_instance_count = int(nuage.multimesh.instance_count * clampf(temps / _duree, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	temps += delta
	for nuage in _nuees:
		nuage.material_override.set_shader_parameter("temps", temps)
	# Le feu qui touche le sol est parti il y a CHUTE_S : le rayon penche derrière le dragon.
	_rayon.tendre(_place(_gueules, temps), _place(_sols, temps - CHUTE_S), temps, temps / CHUTE_S, (temps - _fin) / CHUTE_S)
	if temps > _duree + 2.0:
		queue_free()


# Où en est ce trajet à cet instant ; avant et après, il continue tout droit.
func _place(points: PackedVector3Array, quand: float) -> Vector3:
	var ou := quand / _duree * (points.size() - 1)
	var a := clampi(int(ou), 0, points.size() - 2)
	return points[a] + (points[a + 1] - points[a]) * (ou - a) - _gueules[0]
