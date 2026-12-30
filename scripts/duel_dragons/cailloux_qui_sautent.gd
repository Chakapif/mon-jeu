extends Node3D
## Des grains (effets_dragons/nuees.gd) qui vivent tant que la terre se fend, puis s'en vont :
## rochers_de_rage.gd.

var nuages: Array = []
var reste := 1.0
var _temps := 0.0


func _process(delta: float) -> void:
	_temps += delta
	reste -= delta
	for nuage: MultiMeshInstance3D in nuages:
		nuage.material_override.set_shader_parameter("temps", _temps)
	if reste <= 0.0:
		queue_free()
