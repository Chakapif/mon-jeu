extends "res://scripts/test_mort_au_chateau.gd"
## Quêtes 1 à 4 : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_01_a_04.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("1", "os")
	await _une_quete("2", "os_des_morts")
	await _une_quete("3", "plancher")
	await _une_quete("4", "allumer")
	_finir()
