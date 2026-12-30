extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_casse_erreur.gd
## Preuve du lanceur groupé : une erreur de script, mais un code 0. Rouge (99) en groupe comme seul.


func _initialize() -> void:
	var rien: Object = null
	rien.call("existe_pas")
	print("  [OK] la suite tourne")
	quit(0)
