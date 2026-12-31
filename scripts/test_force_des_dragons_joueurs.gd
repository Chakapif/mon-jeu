extends "res://scripts/test_force_des_dragons.gd"
## =============================================================================
## test_force_des_dragons_joueurs.gd — La force des dragons, dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_force_des_dragons_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd). Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
