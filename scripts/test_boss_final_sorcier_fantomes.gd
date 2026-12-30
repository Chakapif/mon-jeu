extends "res://scripts/test_boss_final_sorcier.gd"
## Un morceau de test_boss_final_sorcier.gd, lancé à part, en parallèle des autres morceaux : les fantômes, le rythme des duels 4 à 6.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_fantomes.gd


func _morceau() -> Array:
	return ["les_fantomes", "le_rythme_fin"]
