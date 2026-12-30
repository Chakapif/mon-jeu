extends Node3D
## Une plaie qui brûle sur un corps : le feu colle à la peau, fume et laisse tomber des braises.
## Elle suit le corps, faiblit, puis s'éteint. Purement visuel. Voir EffetsDragons.plaie().

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const NAIT_S := 0.25
const MEURT_S := 1.2

var _corps: Node3D
var _ou := Vector3.ZERO
var _duree := 6.0
var _temps := 0.0
var _nuees: Array[MultiMeshInstance3D] = []


func _init() -> void:
	top_level = true  # les nuées ne supportent aucune rotation
	add_to_group("effets_dragons")


## [param ou] : sur le corps, dans son repère à lui.
func bruler(corps: Node3D, matiere: Dictionary, ou: Vector3, rayon: float, duree: float) -> void:
	_corps = corps
	_ou = ou
	_duree = duree
	var feu := PackedFloat32Array()
	var fumee := PackedFloat32Array()
	var braises := PackedFloat32Array()
	for i in 12:
		Nuees.grain(feu, _alea() * rayon * 0.6, Vector3(randf_range(-0.4, 0.4), randf_range(1.0, 2.6), randf_range(-0.4, 0.4)), -randf(), randf_range(0.45, 0.75),
			rayon * randf_range(0.9, 1.6), Vector3(0, 0.5, randf_range(-2, 2)), randf(), 0.1, randf())
	for i in 8:
		Nuees.grain(fumee, _alea() * rayon * 0.4 + Vector3.UP * rayon * 0.5, Vector3(randf_range(-0.4, 0.4), randf_range(1.4, 2.4), randf_range(-0.4, 0.4)), -randf() * 1.8,
			randf_range(1.2, 1.8), rayon * randf_range(1.0, 1.7), Vector3(0, 0.3, randf_range(-0.6, 0.6)), randf(), 0.9)
	for i in 18:
		Nuees.grain(braises, _alea() * rayon * 0.6, Vector3(randf_range(-1.2, 1.2), randf_range(-0.5, 1.5), randf_range(-1.2, 1.2)), -randf(), randf_range(0.6, 1.1),
			randf_range(0.05, 0.11), Vector3(6.0, 0.3, 1.0), randf(), 0.0, 0.0, 1.5)
	var teintes := {"teinte": Color(matiere["feu"]), "coeur": Color(matiere["coeur"])}
	_nuees = [
		Nuees.nuee(self, Nuees.FUMEE, Nuees.carre(), fumee, {"teinte": Color(matiere["fumee"]), "lueur": Color(matiere["feu"]), "braise": 0.8, "boucle_s": 1.8, "opacite": 0.5}),
		Nuees.nuee(self, Nuees.FEU, Nuees.carre(), feu, teintes.merged({"teinter": matiere["teinter"], "boucle_s": 0.75, "image_0": 2.0, "image_1": 12.0})),
		Nuees.nuee(self, Nuees.ETINCELLES, Nuees.carre(), braises, teintes.merged({"boucle_s": 1.1}))]
	_suivre()


func _process(delta: float) -> void:
	_temps += delta
	if _temps > _duree + MEURT_S or not is_instance_valid(_corps):
		queue_free()
		return
	_suivre()


func _suivre() -> void:
	global_position = _corps.to_global(_ou)
	var force := smoothstep(0.0, NAIT_S, _temps) * (1.0 - smoothstep(_duree, _duree + MEURT_S, _temps))
	for nuage in _nuees:
		nuage.material_override.set_shader_parameter("temps", _temps)
		nuage.material_override.set_shader_parameter("force", force)


func _alea() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
