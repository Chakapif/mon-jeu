extends "res://scripts/test_rouvrir_apres_chaque_quete.gd"
## =============================================================================
## test_rouvrir_apres_chaque_quete_joueurs.gd — Fermer après chaque quête et rouvrir, dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rouvrir_apres_chaque_quete_joueurs.gd
## Le même essai, le repère « joueurs » forcé (livraison/joueurs.gd) : nos outils éteints, nos nœuds
## retirés, comme dans le paquet. Vert chez nous ne suffit pas : la partie rouverte après chaque quête. Code 1 si échec.


func _initialize() -> void:
	load("res://scripts/livraison/joueurs.gd").force = 1
	super()
