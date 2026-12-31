extends "res://scripts/test_boss_final_sorcier_pilote.gd"
## Un morceau de test_boss_final_sorcier_pilote.gd, lancé à part, en parallèle des autres morceaux : le duel 5 seul,
## de « /phase 5 » jusqu'à la fin du combat (environ 230 s le 31/12).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_pilote_duel_5.gd


func _morceau() -> PackedStringArray:
	return PackedStringArray(["5", "seul", "fin"])
