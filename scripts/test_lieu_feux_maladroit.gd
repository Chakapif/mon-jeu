extends "res://scripts/test_lieu_feux.gd"
## Un morceau de test_lieu_feux.gd, joué seul et en même temps que les autres : la partie « maladroit » (250 s le 30/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_feux_maladroit.gd


func _morceau() -> Array:
	return ["maladroit"]
