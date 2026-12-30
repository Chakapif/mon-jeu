extends "res://scripts/test_boss_final_terre.gd"
## Un morceau de test_boss_final_terre.gd, joué seul et en même temps que les autres : la partie « dos » (245 s le 30/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_terre_dos.gd


func _morceau() -> Array:
	return ["dos"]
