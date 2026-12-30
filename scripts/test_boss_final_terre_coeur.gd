extends "res://scripts/test_boss_final_terre.gd"
## Un morceau de test_boss_final_terre.gd, joué seul et en même temps que les autres : la partie « coeur » (109 s le 30/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_terre_coeur.gd


func _morceau() -> Array:
	return ["coeur"]
