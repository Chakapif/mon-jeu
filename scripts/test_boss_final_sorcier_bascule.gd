extends "res://scripts/test_boss_final_sorcier.gd"
## Un morceau de test_boss_final_sorcier.gd, lancé à part, en parallèle des autres morceaux : ton ombre jusqu'aux issues.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_bascule.gd


func _morceau() -> Array:
	return ["ton_ombre", "le_vide", "la_bascule", "la_chute", "l_ombre_a_la_bascule", "rien_ne_touche_pendant_la_bascule",
		"ses_attaques_avant_la_bascule", "le_neant", "les_zones", "l_effondrement", "rien_ne_sauve_le_sol", "les_issues"]
