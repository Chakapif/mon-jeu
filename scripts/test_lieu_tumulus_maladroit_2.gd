extends "res://scripts/test_lieu_tumulus.gd"
## Un morceau de test_lieu_tumulus.gd, lancé à part, en parallèle des autres morceaux : le joueur maladroit, parties 5 à 9.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_tumulus_maladroit_2.gd


func _morceau() -> Array:
	return ["--seulement=maladroit", "--essais=5,5"]
