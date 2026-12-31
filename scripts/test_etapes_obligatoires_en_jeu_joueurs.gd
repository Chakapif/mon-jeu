extends "res://scripts/test_etapes_obligatoires_en_jeu.gd"
## =============================================================================
## test_etapes_obligatoires_en_jeu_joueurs.gd — Les étapes obligatoires, dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_etapes_obligatoires_en_jeu_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd) : nos outils éteints, nos nœuds
## retirés, comme dans le paquet. Vert chez nous ne suffit pas : ce qu'une étape demande est là aussi. Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
