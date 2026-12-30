extends SceneTree
## =============================================================================
## lanceur.gd — Plusieurs tests courts dans un seul Godot, un vrai retour à zéro entre deux
## =============================================================================
##   TESTS_GROUPES=liste.txt godot --headless --path . --script res://outils/tests_groupes/lanceur.gd
## La liste : un chemin res:// par ligne. On ne s'en sert pas à la main : c'est grouper.py qui l'écrit, lit
## les marques « @@GROUPE » de la sortie, coupe le journal test par test et rejoue seul tout ce qui n'est pas vert.
## Le travail est fait par pilote.gd : ce script-ci est remplacé, sur l'arbre, par chacun des tests tour à tour.

const Pilote := preload("res://outils/tests_groupes/pilote.gd")


func _initialize() -> void:
	var liste := OS.get_environment("TESTS_GROUPES")
	var tests := PackedStringArray()
	for ligne in FileAccess.get_file_as_string(liste).split("\n"):
		if ligne.strip_edges() != "":
			tests.append(ligne.strip_edges())
	if tests.is_empty():
		print("@@GROUPE AUCUN TEST : la liste « %s » est vide ou illisible" % liste)
		quit(2)
		return
	var pilote := Pilote.new(self)
	Engine.set_meta("tests_groupes", pilote)
	pilote.demarrer.call_deferred(tests)
