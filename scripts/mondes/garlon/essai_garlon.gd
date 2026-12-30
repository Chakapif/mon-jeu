extends "res://scripts/boss_final/ossature/essai_mj.gd"
## essai_garlon.gd — Le duel de Garlon est un essai, comme /phase : rien n'est perdu, gagné
## ni sauvegardé. À 1 point de vie, le duel recommence (signal « vaincu »).


# Les commandes du combat final restent les siennes.
func _ready() -> void:
	pass


# Le duel de Garlon n'est jamais un vrai combat : sans cela, commencer() le refuserait,
# puisque le combat est déjà en cours quand l'essai s'ouvre.
func vrai_combat() -> bool:
	return false
