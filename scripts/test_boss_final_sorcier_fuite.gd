extends "res://scripts/test_boss_final_sorcier.gd"
## Un morceau de test_boss_final_sorcier.gd, joué seul et en même temps que les autres : la dernière fuite, le sceau, la coupure, la vue, la suite.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_fuite.gd


func _morceau() -> Array:
	return ["la_derniere_fuite", "pris_en_courant", "le_sceau", "la_coupure", "la_vue", "la_suite"]
