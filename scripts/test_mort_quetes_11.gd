extends "res://scripts/test_mort_au_chateau.gd"
## Quête 11, au grand siège : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_11.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("11", "nuit", _jusqu_au_siege)
	_finir()
