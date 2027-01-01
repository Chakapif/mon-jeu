extends SceneTree
## =============================================================================
## test_gestes_en_memoire.gd — Un ennemi de plus ne relit pas le fichier des gestes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gestes_en_memoire.gd
## Le fichier se relisait à chaque ennemi qui paraissait : 24 fois en ouvrant la carte d'essai.

const GESTES := "res://assets/gestes/gestes_humains.res"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var echecs := 0
	for i in 2:
		var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		root.add_child(ennemi)
		var lecteur: AnimationPlayer = ennemi.find_children("*", "AnimationPlayer", true, false)[0]
		var anime := not lecteur.get_animation_list().is_empty()
		ennemi.free()
		await process_frame
		for essai: Array in [[anime, "ennemi %d : il a ses gestes" % (i + 1)],
				[ResourceLoader.has_cached(GESTES), "ennemi %d parti : les gestes restent en mémoire, le suivant ne relira rien" % (i + 1)]]:
			print(("[OK]    " if essai[0] else "[ECHEC] ") + essai[1])
			echecs += int(not essai[0])
	print("\n=== %d échec(s) ===" % echecs)
	quit(1 if echecs > 0 else 0)
