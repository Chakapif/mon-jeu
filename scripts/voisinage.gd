extends RefCounted
## =============================================================================
## voisinage.gd — Qui serre qui, dans la foule des ennemis
## =============================================================================
## Une fois par pas de physique, les ennemis vivants sont rangés par cases : chacun
## ne se compare qu'à ceux des cases voisines, jamais à toute la foule (ennemi.gd,
## « _s_ecarter »).

const CASE := 1.0  # mètres ; l'écart demandé ne doit pas la dépasser

static var _pas := -1
static var _positions := PackedVector3Array()
static var _qui := PackedInt64Array()
static var _cases := {}  # Vector2i -> PackedInt32Array, rangs dans _positions


## La somme des poussées de ses voisins à moins de [param ecart_voulu] mètres, à plat :
## 1 pour un voisin au même endroit, 0 à la limite.
static func poussee(ennemi: Node3D, ecart_voulu: float) -> Vector3:
	if _pas != Engine.get_physics_frames():
		_ranger(ennemi.get_tree())
	var ici := ennemi.global_position
	var moi := ennemi.get_instance_id()
	var case := _case_de(ici)
	var somme := Vector3.ZERO
	for x in range(case.x - 1, case.x + 2):
		for z in range(case.y - 1, case.y + 2):
			var rangs: Variant = _cases.get(Vector2i(x, z))
			if rangs == null:
				continue
			for rang: int in rangs:
				var ecart := ici - _positions[rang]
				ecart.y = 0.0
				var distance := ecart.length()
				if distance >= ecart_voulu or _qui[rang] == moi:
					continue
				if distance < 0.01:  # exactement l'un sur l'autre
					ecart = Vector3.RIGHT.rotated(Vector3.UP, float(moi % 628) / 100.0)
				somme += ecart.normalized() * (1.0 - distance / ecart_voulu)
	return somme


## Vrai si un autre ennemi est à moins de [param rayon] mètres de [param point], à plat.
static func occupe(ennemi: Node3D, point: Vector3, rayon: float) -> bool:
	if _pas != Engine.get_physics_frames():
		_ranger(ennemi.get_tree())
	var moi := ennemi.get_instance_id()
	var case := _case_de(point)
	for x in range(case.x - 1, case.x + 2):
		for z in range(case.y - 1, case.y + 2):
			for rang: int in _cases.get(Vector2i(x, z), PackedInt32Array()):
				var ecart := _positions[rang] - point
				if _qui[rang] != moi and Vector2(ecart.x, ecart.z).length() < rayon:
					return true
	return false


static func _ranger(arbre: SceneTree) -> void:
	_pas = Engine.get_physics_frames()
	_positions.clear()
	_qui.clear()
	_cases.clear()
	for ennemi: Node3D in arbre.get_nodes_in_group("ennemis"):
		if not ennemi.est_vivant():
			continue
		var ici := ennemi.global_position
		var case := _case_de(ici)
		var rangs: PackedInt32Array = _cases.get(case, PackedInt32Array())
		rangs.append(_positions.size())
		_cases[case] = rangs
		_positions.append(ici)
		_qui.append(ennemi.get_instance_id())


static func _case_de(ou: Vector3) -> Vector2i:
	return Vector2i(floori(ou.x / CASE), floori(ou.z / CASE))
