extends Node3D
## buste.gd — Un des quatorze visages de marbre. L'un d'eux n'est pas mort : il se tourne
## vers le héros, mais seulement quand on ne le regarde pas.

const VITESSE := 0.9          # radians par seconde
const PORTEE := 26.0          # m

signal tourne

var vivant := false
var heros: Node3D = null

var _vu: VisibleOnScreenNotifier3D
var _de_combien := 0.0


func _ready() -> void:
	_vu = VisibleOnScreenNotifier3D.new()
	_vu.aabb = AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 2.4, 1.2))
	add_child(_vu)
	set_physics_process(vivant)


func _physics_process(delta: float) -> void:
	if heros == null or _vu.is_on_screen():
		return
	var vers := heros.global_position - global_position
	if vers.length() > PORTEE:
		return
	var avant := rotation.y
	rotation.y = rotate_toward(rotation.y, atan2(vers.x, vers.z), VITESSE * delta)
	_de_combien += absf(angle_difference(avant, rotation.y))
	if _de_combien > 0.4:
		_de_combien = -INF
		tourne.emit()
