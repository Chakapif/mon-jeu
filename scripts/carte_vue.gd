extends "res://scripts/vue_carte.gd"
## Le monde entier, pour la grande carte.

## Centre du lac (voir outils/terrain_modifications.json ; vérifié par les tests).
@export var centre_du_lac := Vector2(100.0, -105.0)


func _ready() -> void:
	super()
	position_lac = centre_du_lac
	noms_des_lieux = true
	montrer_postes = true
