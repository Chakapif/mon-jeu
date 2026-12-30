extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_nomme_un_singleton.gd
## Preuve du lanceur groupé : seul, Godot compile ce test avant de créer les singletons, et « Joueur » n'y est pas
## encore un nom connu : rouge. En groupe, il doit être rouge aussi (le lanceur compile tout avant les singletons).


func _initialize() -> void:
	print("  [OK] compilé : ", Joueur.name)
	quit(0)
