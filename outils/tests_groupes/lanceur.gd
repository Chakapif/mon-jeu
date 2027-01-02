extends SceneTree
## =============================================================================
## lanceur.gd — Plusieurs tests courts dans un seul Godot, un vrai retour à zéro entre deux
## =============================================================================
##   TESTS_GROUPES=liste.txt godot --headless --path . --script res://outils/tests_groupes/lanceur.gd
## La liste : un chemin res:// par ligne. On ne s'en sert pas à la main : c'est grouper.py qui l'écrit, lit
## les marques « @@GROUPE » de la sortie, coupe le journal test par test et rejoue seul tout ce qui n'est pas vert.
## Le travail est fait par pilote.gd : ce script-ci est remplacé, sur l'arbre, par chacun des tests tour à tour.

const Pilote := preload("res://outils/tests_groupes/pilote.gd")


## Godot seul compile le test AVANT de créer les singletons (ils ne sont pas encore des noms connus) : ici aussi, chaque
## test et ce qu'il précharge sont compilés dans _init, avant les singletons. Sinon un test qui nomme « Joueur » serait vert
## en groupe et rouge seul.
func _init() -> void:
	var liste := OS.get_environment("TESTS_GROUPES")
	var tests := PackedStringArray()
	for ligne in FileAccess.get_file_as_string(liste).split("\n"):
		if ligne.strip_edges() != "":
			tests.append(ligne.strip_edges())
	var pilote := Pilote.new(self)
	pilote.compiler(tests)
	Engine.set_meta("tests_groupes", pilote)


func _initialize() -> void:
	var pilote: Object = Engine.get_meta("tests_groupes", null)
	if pilote == null or pilote.tests.is_empty():
		print("@@GROUPE AUCUN TEST : la liste « %s » est vide ou illisible" % OS.get_environment("TESTS_GROUPES"))
		quit(2)
		return
	pilote.demarrer.call_deferred()
