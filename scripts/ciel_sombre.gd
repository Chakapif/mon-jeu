extends Node
## Assombrit le ciel, puis le rend clair, en douceur et sans clignotement.
## On ne touche pas aux couleurs du ciel (leur recalcul coûte cher) : seulement
## son intensité, le soleil et la lumière ambiante.

@export var environnement: NodePath
@export var soleil: NodePath
@export var intensite_ciel := 0.5
@export var intensite_soleil := 0.75
@export var teinte := Color(0.62, 0.7, 1.0)
## Éclairs lointains tant que le ciel est sombre (secondes entre deux, 0 : aucun).
@export var entre_eclairs := 5.0

var _clair := {}
var _part := 0.0
var _animation: Tween
var _prochain_eclair := 2.0


const EffetsSorts := preload("res://scripts/effets_sorts.gd")


func _process(delta: float) -> void:
	if _part < 0.5 or entre_eclairs <= 0.0:
		return
	_prochain_eclair -= delta
	var camera := get_viewport().get_camera_3d()
	var monde := get_node_or_null(environnement)
	if _prochain_eclair > 0.0 or camera == null or monde == null:
		return
	_prochain_eclair = entre_eclairs * randf_range(0.6, 1.4)
	var loin := camera.global_position + Vector3.FORWARD.rotated(Vector3.UP,
			camera.global_rotation.y + randf_range(-0.8, 0.8)) * randf_range(60.0, 100.0)
	loin.y = 0.0
	EffetsSorts.eclair(monde.get_parent(), loin + Vector3(randf_range(-8, 8), 45.0, 0.0), loin)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("foudre_echo")


func assombrir(duree := 3.0) -> void:
	get_node("/root/Debug").noter("ciel", "il s'assombrit en %.1f s" % duree)
	_aller(1.0, duree)


func eclaircir(duree := 3.0) -> void:
	get_node("/root/Debug").noter("ciel", "il s'éclaircit en %.1f s" % duree)
	_aller(0.0, duree)


func _aller(cible: float, duree: float) -> void:
	var monde := get_node_or_null(environnement) as WorldEnvironment
	var lumiere := get_node_or_null(soleil) as DirectionalLight3D
	if monde == null or lumiere == null:
		return
	if _clair.is_empty():
		monde.environment = monde.environment.duplicate()
		var e := monde.environment
		_clair = {"ciel": e.background_energy_multiplier, "soleil": lumiere.light_energy,
			"couleur": lumiere.light_color, "ambiante": e.ambient_light_energy}
	if _animation:
		_animation.kill()
	if duree <= 0.0:
		_appliquer(cible)
		return
	_animation = create_tween()
	_animation.tween_method(_appliquer, _part, cible, duree)


func _appliquer(part: float) -> void:
	_part = part
	var e := (get_node(environnement) as WorldEnvironment).environment
	var lumiere := get_node(soleil) as DirectionalLight3D
	e.background_energy_multiplier = _clair["ciel"] * lerpf(1.0, intensite_ciel, part)
	e.ambient_light_energy = _clair["ambiante"] * lerpf(1.0, 1.6, part)
	lumiere.light_energy = _clair["soleil"] * lerpf(1.0, intensite_soleil, part)
	lumiere.light_color = (_clair["couleur"] as Color).lerp(teinte, part)
