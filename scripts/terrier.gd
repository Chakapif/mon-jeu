extends Node3D
## Un terrier de gobelin : un trou sous des pierres et de la terre retournée, ouvert
## vers +Z. Il ne bloque personne et ne change pas la carte des chemins. Posé par
## gobelin_voleur.gd.

const MODELE := preload("res://assets/camp/terrier.glb")


func _ready() -> void:
	add_to_group("terriers")
	# Toujours le même au même endroit, mais pas deux pareils.
	rotation.y = fposmod(position.x * 12.9898 + position.z * 78.233, TAU)
	add_child(MODELE.instantiate())
