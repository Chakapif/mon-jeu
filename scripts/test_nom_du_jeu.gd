extends SceneTree
## =============================================================================
## test_nom_du_jeu.gd — Le nom du jeu s'écrit à un seul endroit, et aucune partie ne le suit
## =============================================================================
##   godot --headless --path . -s res://scripts/test_nom_du_jeu.gd
## Pour changer le nom : project.godot, « config/name », rien d'autre. La fenêtre et l'accueil le lisent,
## les outils de livraison aussi (outils/livraison/test_copie.py). Nos parties d'essai restent dans leur
## dossier d'aujourd'hui, écrit en toutes lettres (« config/custom_user_dir_name »). Code 1 si échec.

## Ne change jamais, même si le jeu change de nom. Le même dossier qu'avant ce réglage : Linux l'écrit « godot »,
## Windows « Godot », et Windows ne distingue pas les deux.
const PARTIES := "godot/app_userdata/Mon Jeu 3D"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var nom: String = ProjectSettings.get_setting("application/config/name")
	_verifier(ProjectSettings.get_setting("application/config/use_custom_user_dir") == true
		and ProjectSettings.get_setting("application/config/custom_user_dir_name") == PARTIES, "le dossier des parties d'essai est écrit à part du nom")
	_verifier(OS.get_user_data_dir().ends_with(PARTIES), "c'est celui d'avant : %s" % OS.get_user_data_dir())
	change_scene_to_file("res://scenes/accueil.tscn")
	for i in 10:
		await process_frame
	var titre: String = current_scene.get_node("Centre/Panneau/Marge/Colonne/Titre").text
	_verifier(titre == nom, "l'accueil montre le nom de project.godot : « %s »" % titre)
	print("--- %d echec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)
