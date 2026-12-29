extends Node3D
## Une boule de feu en vol, la gueule qui rougeoie, ou l'éclat d'un choc. Se pose dans un
## nœud sans rotation. Le cœur a la taille de ce qui blesse ; la traînée est derrière.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")

var temps := 0.0
var fin_s := 0.0   # au-dessus de 0 : disparaît après ce temps
var _nuees: Array[MultiMeshInstance3D] = []


## [param sens] : où elle va ; nul, elle brûle sur place.
func bruler(matiere: Dictionary, rayon: float, sens: Vector3) -> void:
	var coeur := PackedFloat32Array()
	for i in 14:
		Nuees.grain(coeur, _alea() * rayon * 0.3, _alea() * rayon - sens * 1.5, -i * 0.03, randf_range(0.3, 0.42), rayon * randf_range(1.9, 2.5),
			Vector3(0, 0, randf_range(-5, 5)), randf(), 0.1, randf())
	var traine := PackedFloat32Array()
	if sens != Vector3.ZERO:
		for i in 26:
			Nuees.grain(traine, _alea() * rayon * 0.4 - sens * rayon * 0.4, _alea() * rayon * 1.2 - sens * randf_range(6.0, 11.0), -randf(), randf_range(0.4, 0.7),
				rayon * randf_range(1.2, 2.0), Vector3(0, 0.6, randf_range(-3, 3)), randf(), -0.3, randf())
	var braises := PackedFloat32Array()
	for i in 24:
		Nuees.grain(braises, _alea() * rayon * 0.6, _alea() * rayon * 3.0 - sens * randf_range(2.0, 8.0), -randf(), randf_range(0.4, 0.8), randf_range(0.05, 0.12),
			Vector3(2.0, 0.6, 1.0), randf(), 0.0, 0.0, 1.6)
	_poser(matiere, traine, 0.7, 16.0)
	_poser(matiere, coeur, 0.42, 9.0)
	_etinceler(matiere, braises, 0.8)


## Le choc : une gerbe, puis plus rien.
func eclater(matiere: Dictionary, rayon: float) -> void:
	fin_s = 1.2
	var gerbe := PackedFloat32Array()
	for i in 16:
		Nuees.grain(gerbe, _alea() * rayon * 0.3, _alea() * rayon * 4.0 + Vector3.UP, randf() * 0.06, randf_range(0.35, 0.65), rayon * randf_range(1.6, 2.6),
			Vector3(0, 2.0, randf_range(-3, 3)), randf(), 0.4, randf())
	var braises := PackedFloat32Array()
	for i in 30:
		Nuees.grain(braises, Vector3.ZERO, _alea() * randf_range(3.0, 9.0), 0.0, randf_range(0.4, 1.1), randf_range(0.05, 0.11), Vector3(7, 1.0, 1), randf(), 0.0, 0.0, 2.0)
	_poser(matiere, gerbe, 0.0, 14.0)
	_etinceler(matiere, braises, 0.0)


func _process(delta: float) -> void:
	temps += delta
	for nuage in _nuees:
		nuage.material_override.set_shader_parameter("temps", temps)
	if fin_s > 0.0 and temps > fin_s:
		queue_free()


func _alea() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))


func _poser(matiere: Dictionary, grains: PackedFloat32Array, boucle: float, derniere: float) -> void:
	if grains.is_empty():
		return
	_nuees.append(Nuees.nuee(self, Nuees.FEU, Nuees.carre(), grains, {"teinte": Color(matiere["feu"]), "coeur": Color(matiere["coeur"]),
		"teinter": matiere["teinter"], "boucle_s": boucle, "image_0": 1.0, "image_1": derniere}))


func _etinceler(matiere: Dictionary, grains: PackedFloat32Array, boucle: float) -> void:
	_nuees.append(Nuees.nuee(self, Nuees.ETINCELLES, Nuees.carre(), grains,
		{"teinte": Color(matiere["feu"]), "coeur": Color(matiere["coeur"]), "boucle_s": boucle}))
