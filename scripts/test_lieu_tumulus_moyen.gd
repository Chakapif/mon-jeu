extends "res://scripts/test_lieu_tumulus.gd"
## Un morceau de test_lieu_tumulus.gd, lancé à part, en parallèle des autres morceaux : le joueur moyen, ses dix parties.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_tumulus_moyen.gd


func _morceau() -> Array:
	return ["--seulement=moyen"]
