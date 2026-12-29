extends "res://scripts/test_boss_final_air.gd"
## =============================================================================
## test_ancienne_partie_air.gd — Le combat du Griffon avec les objets d'une ancienne partie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ancienne_partie_air.gd
## Les mêmes combats que « niveau_60 », jugés pareil (deux minutes, à 10 s près), mais le
## héros vient d'une partie écrite par le jeu d'avant les caractéristiques : voir
## partie_ancienne.gd. Un archer, puis un bretteur.

const PartieAncienne := preload("res://scripts/partie_ancienne.gd")


func _parties() -> Array:
	return ["ancienne_partie"]


func _ancienne_partie() -> void:
	for cas: Array in [["archer", "arc", "agilite"], ["bretteur", "epee", Caracteristiques.FORCE]]:
		var fautes := PartieAncienne.charger(self, cas[0], cas[2])
		_verifier(fautes.is_empty(), "%s : l'ancienne partie est relue, seize objets avec la tendance de son arme %s" % [cas[0], fautes])
		var durees := [await _un_combat(cas[1], 0), await _un_combat(cas[1], 1)]
		print("  MESURE %s : %.0f s en moyenne" % [cas[0], _moyenne(durees)])
		_verifier(_moyenne(durees) >= 110.0 and _moyenne(durees) <= 130.0,
			"ancienne partie, %s : %.0f s en moyenne, autel compris (viser 2 minutes)" % [cas[0], _moyenne(durees)])
	# Pour information : le bretteur prend l'arc de son sac. Ses objets gardent la Force.
	var joueur := root.get_node("Joueur")
	var arc: Array = joueur.inventaire.vers_dictionnaire().keys().filter(func(cle: String) -> bool: return cle.begins_with("arc:"))
	_verifier(arc.size() == 1 and joueur.equiper("arme", arc[0]), "il change d'arme %s" % [arc])
	print("  MESURE bretteur qui passe à l'arc : %.0f s" % await _un_combat("arc", 0))
	joueur.reinitialiser()
