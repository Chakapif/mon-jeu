extends "res://scripts/test_mort_au_chateau.gd"
## Quêtes 16 à 18 : mourir au milieu, se relever au château, refaire la quête et la finir.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_quetes_16_a_18.gd
## Ce qu'il vérifie, et ce qu'il ne joue pas : voir test_mort_au_chateau.gd.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _une_quete("16", "nuit_feu", Callable(), _portail_noir)
	await _une_quete("17", "devant", Callable(), _portail_noir)
	await _une_quete("18", "geste")
	_finir()
