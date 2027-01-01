extends "res://scripts/test_mort_au_chateau.gd"
## Quêtes 5 à 7 : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_05_a_07.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("5", "soeur")
	await _une_quete("6", "registre")
	await _une_quete("7", "voix", _gagner_le_lieu.bind("orages", "calme"), _lieu_a_neuf.bind("orages"))
	_finir()
