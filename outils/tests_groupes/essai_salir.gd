extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_salir.gd
## Preuve du lanceur groupé (pas un test du jeu : son nom ne commence pas par test_) : salit tout ce que
## le retour à zéro doit remettre. essai_propre.gd, joué juste après dans le même Godot, vérifie que tout est revenu.

const Reglages := preload("res://scripts/reglages_image.gd")


func _initialize() -> void:
	# Seul, les singletons finissent de s'installer après _initialize : on salit une fois qu'ils sont prêts.
	for i in 3:
		await process_frame
	Reglages.chemin_reglages = "user://sali.cfg"
	Engine.time_scale = 0.25
	paused = true
	ProjectSettings.set_setting("application/config/name", "sali")
	ProjectSettings.set_setting("essai/sali", 1)
	Engine.set_meta("sali", 1)
	var joueur = root.get_node("Joueur")
	joueur.set_meta("sali", 1)
	joueur.personnage = null
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var f := FileAccess.open("user://sali.txt", FileAccess.WRITE)
	f.store_string("sali")
	f.close()
	var n := Node.new()
	n.name = "Sali"
	root.add_child(n)
	node_added.connect(func(_x: Node) -> void: print("SCRIPT ERROR: une liaison du test d'avant vit encore"))
	InputMap.add_action("action_salie")
	Input.action_press("ui_accept")
	print("  [OK] tout est sali")
	quit(0)
