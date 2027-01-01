extends "res://scripts/test_mort_au_chateau.gd"
## Quêtes 10 et 10 bis : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_10.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("10", "milieu")
	await _une_quete("10b", "carrefour", _gagner_le_lieu.bind("feux", "allumage"), _lieu_a_neuf.bind("feux"))
	_finir()
