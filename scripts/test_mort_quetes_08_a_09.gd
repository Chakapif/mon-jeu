extends "res://scripts/test_mort_au_chateau.gd"
## Quêtes 8 et 9 : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_08_a_09.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("8", "garm")
	await _une_quete("9", "armee", _gagner_le_lieu.bind("tumulus", "ouvert"), _lieu_a_neuf.bind("tumulus"))
	await _trois_morts_chez_le_roi()
	_finir()
