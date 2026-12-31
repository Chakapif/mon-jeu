extends "res://scripts/test_couronne_pendant_une_vague.gd"
## =============================================================================
## test_couronne_pendant_une_vague_joueurs.gd — La couronne pendant une vague, chez les joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_couronne_pendant_une_vague_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd). Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
