extends SceneTree
## Sonde pour empreintes.py : demander si un fichier existe ne l'ouvre pas, inotify ne le voit pas.
##   python3 outils/serveur/sonde_existe.py   (dans la cage, par la file)


func _initialize() -> void:
	print("existe : %s %s %s" % [FileAccess.file_exists("res://outils/serveur/test_empreintes.py"),
		ResourceLoader.exists("res://outils/serveur/cote-serveur/jeu.py"),
		DirAccess.dir_exists_absolute("res://outils/serveur/envoyeur")])
	quit(0)
