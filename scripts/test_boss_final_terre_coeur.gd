extends "res://scripts/test_boss_final_terre.gd"
## Un morceau de test_boss_final_terre.gd, lancé à part, en parallèle des autres morceaux : la partie « coeur » (109 s le 30/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_terre_coeur.gd


func _morceau() -> Array:
	return ["coeur"]
