extends "res://scripts/test_lieu_tumulus.gd"
## Un morceau de test_lieu_tumulus.gd, lancé à part, en parallèle des autres morceaux : le pilote, ses huit tirages.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_tumulus_pilote.gd


func _morceau() -> Array:
	return ["--seulement=pilote"]
