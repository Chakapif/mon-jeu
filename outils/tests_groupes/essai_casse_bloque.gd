extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_casse_bloque.gd
## Preuve du lanceur groupé : ne finit jamais. Il ne doit pas emporter les tests qui le suivent.


func _initialize() -> void:
	print("  bloqué exprès")
