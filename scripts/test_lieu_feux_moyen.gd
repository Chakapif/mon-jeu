extends "res://scripts/test_lieu_feux.gd"
## Un morceau de test_lieu_feux.gd, lancé à part, en parallèle des autres morceaux : la partie « moyen » (245 s le 30/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_feux_moyen.gd


func _morceau() -> Array:
	return ["moyen"]
