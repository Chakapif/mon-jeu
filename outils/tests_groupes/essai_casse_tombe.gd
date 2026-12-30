extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_casse_tombe.gd
## Preuve du lanceur groupé : fait tomber Godot. Les tests qui le suivent repartent dans un autre Godot.


func _initialize() -> void:
	print("  Godot tombe exprès")
	OS.kill(OS.get_process_id())
