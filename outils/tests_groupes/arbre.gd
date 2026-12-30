extends SceneTree
## Ce dont hérite un test joué par le lanceur groupé, à la place de SceneTree.
## Le lanceur réécrit, dans sa copie en mémoire du test (jamais sur le disque), « extends SceneTree »
## en « extends "res://outils/tests_groupes/arbre.gd" » et « quit( » en « _quitter_groupe( » :
## le test rend la main au pilote au lieu d'arrêter Godot. Les numéros de ligne ne bougent pas.


func _quitter_groupe(code := 0) -> void:
	var pilote: Object = Engine.get_meta("tests_groupes", null)
	if pilote == null:
		quit(code)
	else:
		pilote.quitter(code)
