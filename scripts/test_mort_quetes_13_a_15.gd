extends "res://scripts/test_mort_au_chateau.gd"
## Quêtes 13 à 15 : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_13_a_15.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("13", "cethiel")
	await _une_quete("14", "ciel")
	await _une_quete("15", "tour")
	await _sauter_de_la_tour()
	_finir()
