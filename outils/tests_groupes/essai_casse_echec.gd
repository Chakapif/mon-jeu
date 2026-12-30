extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_casse_echec.gd
## Preuve du lanceur groupé : un test volontairement rouge. Il doit rester rouge en groupe et seul.


func _initialize() -> void:
	print("  [ECHEC] rouge exprès")
	quit(1)
