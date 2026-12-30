extends Node3D
## Un terrier de gobelin : un trou sous des pierres et de la terre retournée, ouvert
## vers +Z. Il ne bloque personne et ne change pas la carte des chemins. Posé par
## gobelin_voleur.gd.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const MODELE := preload("res://assets/camp/terrier.glb")
const BORD := 1.8  # m, du milieu au bord


func _ready() -> void:
	add_to_group("terriers")
	# Toujours le même au même endroit, mais pas deux pareils.
	rotation.y = fposmod(position.x * 12.9898 + position.z * 78.233, TAU)
	add_child(MODELE.instantiate())
	_suivre_la_pente()


# Couché sur le sol : à plat sur une butte, il montrerait son dessous.
func _suivre_la_pente() -> void:
	var y: Array[float] = []
	for vers: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var sol: Variant = PlaceDeCombat.terrain(self, global_position + vers * BORD + Vector3.UP * 4.0)
		if sol == null:
			return
		y.append(sol)
	var normale := Vector3(y[1] - y[0], 2.0 * BORD, y[3] - y[2]).normalized()
	global_basis = Basis(Quaternion(Vector3.UP, normale)) * global_basis
