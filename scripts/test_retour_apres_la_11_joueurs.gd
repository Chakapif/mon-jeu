extends "res://scripts/test_retour_apres_la_11.gd"
## =============================================================================
## test_retour_apres_la_11_joueurs.gd — Rentrer de la 11, dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_retour_apres_la_11_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd) : nos outils éteints, nos nœuds
## retirés, comme dans le paquet. Vert chez nous ne suffit pas : du village du Nord à la cour. Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
