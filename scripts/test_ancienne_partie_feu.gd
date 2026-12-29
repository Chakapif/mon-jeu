extends "res://scripts/test_boss_final_feu.gd"
## =============================================================================
## test_ancienne_partie_feu.gd — Le combat du Phénix avec les objets d'une ancienne partie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ancienne_partie_feu.gd
## Les mêmes combats, jugés pareil (deux minutes, à 10 s près), mais le héros vient d'une
## partie écrite par le jeu d'avant les caractéristiques : voir partie_ancienne.gd.

const PartieAncienne := preload("res://scripts/partie_ancienne.gd")


func _parties() -> Array:
	return [_combats]


func _equiper_le_heros(joueur: Node) -> String:
	var fautes := PartieAncienne.charger(self, "archer", "agilite")
	_verifier(fautes.is_empty(), "l'ancienne partie est relue, seize objets avec la tendance de l'arc %s" % [fautes])
	return joueur.personnage.equipement.obtenir("arme")
