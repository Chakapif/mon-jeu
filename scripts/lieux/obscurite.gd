extends Node
## =============================================================================
## obscurite.gd — La lumière du jour disparaît quand on entre sous terre
## =============================================================================
## Rien ne change dans le monde : seule la caméra du joueur reçoit une ambiance à elle
## (Camera3D.environment), la même que dehors avec moins de lumière et sans brume.
##     var noir := Obscurite.new()
##     noir.part = func(ici: Vector3) -> float: ...   # du héros : 0 dehors, 1 dans le noir
##     noir.ambiante = 0.05                           # ce qui reste, dans le noir

const VITESSE := 1.6  # part par seconde : l'œil met un moment à s'y faire

var part: Callable
var ambiante := 0.05

var _part := 0.0
var _dehors: Environment
var _dedans: Environment


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if camera == null or heros == null:
		return
	_part = move_toward(_part, part.call(heros.global_position), delta * VITESSE)
	if _part <= 0.0:
		if _dedans != null and camera.environment == _dedans:
			camera.environment = null
		return
	# Une autre ambiance tient déjà la caméra : ne pas la lui prendre.
	if camera.environment != null and camera.environment != _dedans:
		return
	var monde := camera.get_world_3d().environment
	if monde == null:
		return
	if monde != _dehors:
		_dehors = monde
		_dedans = monde.duplicate()
	_dedans.ambient_light_energy = _dehors.ambient_light_energy * lerpf(1.0, ambiante, _part)
	_dedans.fog_density = _dehors.fog_density * (1.0 - _part)
	camera.environment = _dedans


func _exit_tree() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and _dedans != null and camera.environment == _dedans:
		camera.environment = null
