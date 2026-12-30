extends "res://scripts/effets_zone/effet_zone.gd"
## ombre.gd — Des lances de roche noire percent la zone dès l'annonce, montent peu à peu,
## puis jaillissent l'une après l'autre depuis lui.
## retard(point) : à quel moment elles arrivent là, pour blesser juste.

const JOUR := preload("res://scripts/effets_zone/jour.gdshader")

var _jour: MeshInstance3D


## Secondes entre le coup et l'arrivée des lances en [param point] (dans le monde).
func retard(point: Vector3) -> float:
	var ici := (global_transform.affine_inverse() * point) * Vector3(1, 0, 1)
	return clampf(ici.distance_to(origine) / portee, 0.0, 1.0) * float(fiche["onde_s"])


func _sol_pret() -> void:
	_jour = image(SolBrise.maillage(SolBrise.rideaux(pieces, [], true)), matiere(JOUR))
	_jour.custom_aabb = _nappe.mesh.get_aabb().grow(2.5)
	_jour.visible = false


func _frapper() -> void:
	_jour.visible = true


func _apres() -> void:
	_jour.material_override.set_shader_parameter("age", age)
	_jour.visible = age < float(fiche["onde_s"]) + 0.6
