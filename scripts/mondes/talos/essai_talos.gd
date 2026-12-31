extends "res://scripts/boss_final/ossature/essai_mj.gd"
## essai_talos.gd — Le combat de Talos est un essai, comme celui de Garlon : rien n'est perdu,
## gagné ni sauvegardé. À 1 point de vie, le combat recommence (signal « vaincu »).


# Les commandes du combat final restent les siennes.
func _ready() -> void:
	pass


# Ce n'est jamais le vrai combat : sans cela, commencer() le refuserait.
func vrai_combat() -> bool:
	return false
