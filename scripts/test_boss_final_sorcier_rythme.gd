extends "res://scripts/test_boss_final_sorcier.gd"
## Un morceau de test_boss_final_sorcier.gd, lancé à part, en parallèle des autres morceaux : le rythme, duels 1 à 3.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_rythme.gd


func _morceau() -> Array:
	return ["le_rythme"]
