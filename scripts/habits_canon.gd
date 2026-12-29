extends Node3D
## =============================================================================
## habits_canon.gd — Le canon réaliste : fonte et bois usé, feu et fumée de poudre
## =============================================================================
## Système « canon_realiste », réservé à la carte d'essai. canon.gd le pose sous sa
## tourelle à la place de l'ancien modèle ; il ne fait que suivre : la bouche d'où part
## le héros, la portée et la collision restent celles de canon.tscn. Le fût tourne sur
## ses tourillons, l'affût reste droit. Modèles : outils/canon/fabriquer_canon.py.

const HabitsMaison := preload("res://scripts/habits_maison.gd")
const RECUL := 0.22  # m, le long du fût

## La matière du fût, de l'affût et des boulets ; le plateau prend celles de la maison.
@export var fonte: StandardMaterial3D

@onready var _fut: Node3D = $Fut
@onready var _tube: Node3D = $Fut/Tube


func _ready() -> void:
	var matieres := {"canon": fonte, "bois": HabitsMaison.matiere_seule("bois"), "fer": HabitsMaison.matiere_seule("fer")}
	for forme: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in forme.mesh.get_surface_count():
			forme.set_surface_override_material(i, matieres[forme.mesh.surface_get_material(i).resource_name])


## [param angle] : degrés au-dessus de l'horizon.
func orienter(angle: float) -> void:
	_fut.rotation.x = -deg_to_rad(angle)


func tirer() -> void:
	for effet: CPUParticles3D in $Fut/Bouche.get_children():
		effet.restart()
	var recul := create_tween()
	recul.tween_property(_tube, "position:z", -RECUL, 0.06)
	recul.tween_property(_tube, "position:z", 0.0, 0.7).set_trans(Tween.TRANS_SINE)
