extends "res://scripts/test_visiteur_par_l_accueil.gd"
## =============================================================================
## test_visiteur_par_l_accueil_joueurs.gd — La scène du visiteur, dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_visiteur_par_l_accueil_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd). Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
