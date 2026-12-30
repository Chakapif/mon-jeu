extends "res://scripts/test_boss_final_sorcier.gd"
## Un morceau de test_boss_final_sorcier.gd, joué seul et en même temps que les autres : le regard, l'ouverture, les fantômes qui attendent.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_regard.gd


func _morceau() -> Array:
	return ["le_regard", "l_ouverture", "les_fantomes_attendent"]
