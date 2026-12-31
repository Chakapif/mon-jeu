extends SceneTree
## verifier_scripts.gd : charge chaque script du jeu, et nomme ceux qui ne s'analysent pas.
##   godot --headless --path . -s res://outils/verifier_scripts.gd
## Un script cassé ne se voit qu'au moment où le jeu en a besoin : le 31/12, un adversaire de
## Cethiel ne sortait plus pendant deux heures (une constante déjà déclarée chez son parent), et
## aucun essai court ne l'avait dit. À lancer sur chaque lot qui touche un .gd, une vingtaine de
## secondes sans fenêtre ni carte. Les essais (test_*) sont chargés aussi.
## Il refuse aussi les appels qui rendent vide dans le jeu exporté (scripts/test_appels_exportes.gd).
## Sort en 0 si tout va, en 1 en nommant les scripts sinon.

const DOSSIER := "res://scripts"


func _initialize() -> void:
	var debut := Time.get_ticks_msec()
	var lus := 0
	var casses := 0
	var dossiers: Array[String] = [DOSSIER]
	while not dossiers.is_empty():
		var dossier: String = dossiers.pop_back()
		for sous in DirAccess.get_directories_at(dossier):
			dossiers.append(dossier.path_join(sous))
		for fichier in DirAccess.get_files_at(dossier):
			if not fichier.ends_with(".gd"):
				continue
			var chemin := dossier.path_join(fichier)
			var script := load(chemin) as GDScript
			lus += 1
			if script == null or not script.can_instantiate() and not script.is_abstract():
				casses += 1
				print("SCRIPT CASSE : ", chemin)
	print("SCRIPTS : %d chargés, %d cassés, %.1f s" % [lus, casses, (Time.get_ticks_msec() - debut) / 1000.0])
	var refuses: PackedStringArray = load("res://scripts/test_appels_exportes.gd").appels_refuses()
	for appel in refuses:
		print("APPEL REFUSÉ : ", appel)
	print("APPELS : %d refusés dans les scripts livrés" % refuses.size())
	quit(1 if casses > 0 or not refuses.is_empty() else 0)
