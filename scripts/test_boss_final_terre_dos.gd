extends "res://scripts/test_boss_final_terre.gd"
## Un morceau de test_boss_final_terre.gd, lancé à part, en parallèle des autres morceaux : la partie « dos » (245 s le 30/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_terre_dos.gd


func _morceau() -> Array:
	return ["dos"]
