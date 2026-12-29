extends StaticBody3D
## pierre_levee.gd — Une pierre dressée d'un mètre de rayon : la cour de Garm, le cercle des
## orages. « haut_m » : à donner avant de la poser. tomber(vers) : on l'a arrachée.

const MODELE := preload("res://assets/lieux/arene_vide/pierre_levee.glb")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const Calques := preload("res://scripts/calques.gd")
const HAUT_DU_MODELE := 4.6
const RAYON := 1.0

var haut_m := HAUT_DU_MODELE
var debout := true


func _ready() -> void:
	collision_layer = Calques.DECOR
	collision_mask = 0
	var modele: Node3D = MODELE.instantiate()
	modele.scale.y = haut_m / HAUT_DU_MODELE
	add_child(modele)
	Matieres.habiller(modele)
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = RAYON
	forme.shape.height = haut_m
	forme.position.y = haut_m / 2.0
	add_child(forme)


## Elle se couche dans cette direction en 0,7 s, puis s'enfonce : plus rien ne barre le chemin.
func tomber(vers: Vector3) -> void:
	debout = false
	for forme: CollisionShape3D in find_children("*", "CollisionShape3D", false, false):
		forme.set_deferred("disabled", true)
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	var axe := Vector3.UP.cross(vers.normalized()) if vers.length() > 0.1 else Vector3.RIGHT
	var debut := basis
	var chute := create_tween()
	chute.tween_method(func(part: float) -> void: basis = Basis(axe, part * PI * 0.44) * debut, 0.0, 1.0, 0.7) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_interval(0.4)
	chute.tween_property(self, "position:y", position.y - 1.6, 1.2)
	chute.tween_callback(hide)
