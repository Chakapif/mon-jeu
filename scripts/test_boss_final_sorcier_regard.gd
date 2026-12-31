extends "res://scripts/test_boss_final_sorcier.gd"
## Un morceau de test_boss_final_sorcier.gd, lancé à part, en parallèle des autres morceaux : le regard, l'ouverture, les fantômes qui attendent.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_regard.gd


func _morceau() -> Array:
	return ["le_regard", "l_ouverture", "les_fantomes_attendent", "les_grands_apres_une_reprise", "les_grands_sans_chute"]
