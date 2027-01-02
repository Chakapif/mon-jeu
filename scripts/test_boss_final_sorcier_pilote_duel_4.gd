extends "res://scripts/test_boss_final_sorcier_pilote.gd"
## Un morceau de test_boss_final_sorcier_pilote.gd, lancé à part, en parallèle des autres morceaux : le duel 4 seul,
## de « /phase 4 » au début du suivant (environ 285 s le 31/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_pilote_duel_4.gd


func _morceau() -> PackedStringArray:
	return PackedStringArray(["4", "seul"])
