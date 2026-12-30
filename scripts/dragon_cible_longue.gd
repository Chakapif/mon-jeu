extends "res://scripts/dragon_cible.gd"
## Le dragon vert à frapper quand il se pose sur l'île (dragon_ile.gd) : de la tête à la
## queue, et non plus une boule en son milieu. Son avant est +Z.

const CorpsLong := preload("res://scripts/corps_long.gd")

var _avant_m: float
var _arriere_m: float


func _init(fiche: Dictionary = {}, corps: Dictionary = {}) -> void:
	super(fiche)
	rayon_corps = corps["rayon_m"]
	hauteur_visee = corps["hauteur_m"]
	_avant_m = corps["avant_m"]
	_arriere_m = corps["arriere_m"]
	var gelule := CapsuleShape3D.new()
	gelule.radius = rayon_corps
	gelule.height = _avant_m - _arriere_m + rayon_corps * 2.0
	var forme: CollisionShape3D = get_child(0)
	forme.shape = gelule
	forme.rotation.x = PI / 2.0
	forme.position = Vector3(0.0, rayon_corps, (_avant_m + _arriere_m) / 2.0)


func avant() -> Vector3:
	return global_basis.z


## Segment du dos, pour le viser à la souris (ciblage.gd).
func axe_visee() -> PackedVector3Array:
	var dos := global_position + Vector3.UP * hauteur_visee
	return PackedVector3Array([dos + avant() * _arriere_m, dos + avant() * _avant_m])


func distance_bord(point: Vector3) -> float:
	return CorpsLong.distance_bord(axe_visee(), rayon_corps, point)
