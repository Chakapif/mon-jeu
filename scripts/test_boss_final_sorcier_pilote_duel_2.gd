extends "res://scripts/test_boss_final_sorcier_pilote.gd"
## Un morceau de test_boss_final_sorcier_pilote.gd, lancé à part, en parallèle des autres morceaux : le duel 2 seul,
## de « /phase 2 » au début du suivant (environ 150 s le 31/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_pilote_duel_2.gd


func _morceau() -> PackedStringArray:
	return PackedStringArray(["2", "seul"])
