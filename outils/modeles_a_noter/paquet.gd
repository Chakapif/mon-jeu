extends SceneTree
## paquet.gd — Ferme le dossier « paquet » de fabriquer.py en un .pck que le jeu ouvre (PCKPacker de Godot).
##   godot --headless --path <projet> -s res://outils/modeles_a_noter/paquet.gd -- <dossier paquet> <fichier.pck>


func _initialize() -> void:
	var options := OS.get_cmdline_user_args()
	var paquet := PCKPacker.new()
	var nombre := 0
	var erreur := paquet.pck_start(options[1])
	for sous in ["", "m", "images", "v"]:
		var dossier: String = options[0].path_join(sous)
		if not DirAccess.dir_exists_absolute(dossier):
			continue  # les petites images viennent après
		for nom in DirAccess.get_files_at(dossier):
			if erreur == OK:
				erreur = paquet.add_file("res://modeles_a_noter/".path_join(sous).path_join(nom), dossier.path_join(nom))
				nombre += 1
	if erreur == OK:
		erreur = paquet.flush()
	print("%s : %d fichiers, %.0f Mo, %s" % [options[1].get_file(), nombre, FileAccess.get_size(options[1]) / 1e6, error_string(erreur)])
	quit(0 if erreur == OK and nombre > 0 else 1)
