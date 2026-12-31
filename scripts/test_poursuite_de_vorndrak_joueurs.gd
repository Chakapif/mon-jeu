extends "res://scripts/test_poursuite_de_vorndrak.gd"
## =============================================================================
## test_poursuite_de_vorndrak_joueurs.gd — La poursuite, dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_poursuite_de_vorndrak_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd). Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
