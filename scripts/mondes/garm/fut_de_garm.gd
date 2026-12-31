extends StaticBody3D
## =============================================================================
## fut_de_garm.gd — Un fût de colonne de la ville de Garm : sa chaîne s'y enroule
## =============================================================================
## Comme pierre_levee.gd, à sa mesure : « rayon_m » et « haut_m » à donner avant de le poser
## (garm.json, « pierre_m » et « fut_haut_m »). tomber(vers) : il l'a arraché.

const Calques := preload("res://scripts/calques.gd")
const VilleAntique := preload("res://scripts/mondes/garm/ville_antique.gd")
const MODELES := ["res://assets/boss_final/ver/colonne_a.glb", "res://assets/boss_final/ver/colonne_b.glb"]

var rayon_m := 2.2
var haut_m := 12.0
var modele := 0
var neige: Material
var debout := true


func _ready() -> void:
	collision_layer = Calques.DECOR
	collision_mask = 0
	var colonne: Node3D = (load(MODELES[modele % MODELES.size()]) as PackedScene).instantiate()
	add_child(colonne)
	var boite := VilleAntique.boite_de(colonne)
	var large := maxf(maxf(boite.size.x, boite.size.z) * 0.5, 0.01)
	# Large comme le dit son rayon ; coupée à sa hauteur, son haut cassé.
	colonne.scale = Vector3(rayon_m / large, haut_m / maxf(boite.size.y, 0.01), rayon_m / large)
	colonne.position = Vector3(-boite.get_center().x * colonne.scale.x, -boite.position.y * colonne.scale.y, -boite.get_center().z * colonne.scale.z)
	colonne.rotation.y = modele * 1.3
	if neige != null:
		VilleAntique.habiller(colonne, neige)
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = rayon_m
	forme.shape.height = haut_m
	forme.position.y = haut_m / 2.0
	add_child(forme)


## Il se couche dans cette direction, puis s'enfonce : plus rien ne barre le chemin.
func tomber(vers: Vector3) -> void:
	debout = false
	for forme: CollisionShape3D in find_children("*", "CollisionShape3D", false, false):
		forme.set_deferred("disabled", true)
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	var axe := Vector3.UP.cross(vers.normalized()) if vers.length() > 0.1 else Vector3.RIGHT
	var debut := basis
	var chute := create_tween()
	chute.tween_method(func(part: float) -> void: basis = Basis(axe, part * PI * 0.47) * debut, 0.0, 1.0, 1.0) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_interval(0.8)
	chute.tween_property(self, "position:y", position.y - rayon_m * 2.5, 1.6)
	chute.tween_callback(hide)
