extends SceneTree
## =============================================================================
## test_versions_livraison.gd — Une nouvelle version retrouve tout, une copie est gardée
## =============================================================================
##   godot --headless --path . -s res://scripts/test_versions_livraison.gd
## scripts/livraison/versions.gd, sur un faux dossier de parties (user://essai_versions_<pid>/).

const Versions := preload("res://scripts/livraison/versions.gd")

var _echecs := 0


func _initialize() -> void:
	var racine := "user://essai_versions_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(racine.path_join("logs"))
	DirAccess.make_dir_recursive_absolute(racine.path_join("decouverte"))
	_ecrire(racine.path_join("sauvegarde.json"), "{\"or\": 12}")
	_ecrire(racine.path_join("reglages.cfg"), "[touches]\navancer=87\n")
	_ecrire(racine.path_join("decouverte/avancee.json"), "{\"chapitre\": 3}")
	_ecrire(racine.path_join("logs/partie_1.log"), "un journal")

	var r := Versions.au_lancement(racine, "pre-alpha-a")
	print(r["ligne"])
	_verifier(r["ancienne"] == "" and r["copies"] == 3, "première version sur des parties sans version : 3 fichiers copiés, pas le journal")
	_verifier(FileAccess.file_exists(racine.path_join("avant/sans-version/decouverte/avancee.json")), "copie dans avant/sans-version, sous-dossiers compris")
	_verifier(not FileAccess.file_exists(racine.path_join("avant/sans-version/logs/partie_1.log")), "les journaux ne sont pas recopiés")

	r = Versions.au_lancement(racine, "pre-alpha-a")
	_verifier(r["copies"] == 0 and r["dossier"] == "" and r["erreur"] == "", "même version : rien copié")

	_ecrire(racine.path_join("sauvegarde.json"), "{\"or\": 40}")
	r = Versions.au_lancement(racine, "pre-alpha-b")
	print(r["ligne"])
	_verifier(r["ancienne"] == "pre-alpha-a" and r["copies"] == 3, "nouvelle version : l'ancienne est copiée (3 fichiers)")
	_verifier(FileAccess.get_file_as_string(racine.path_join("avant/pre-alpha-a/sauvegarde.json")) == "{\"or\": 40}", "la copie a la partie d'avant le changement")
	_verifier(FileAccess.get_file_as_string(racine.path_join("sauvegarde.json")) == "{\"or\": 40}", "la partie reste à sa place, relue par la nouvelle version")
	_verifier(FileAccess.get_file_as_string(racine.path_join("reglages.cfg")).contains("avancer=87"), "les touches restent")
	_verifier(FileAccess.get_file_as_string(racine.path_join("version.txt")).strip_edges() == "pre-alpha-b", "version.txt dit la nouvelle version")
	var journal := FileAccess.get_file_as_string(racine.path_join("avant/versions.log")).strip_edges().split("\n")
	_verifier(journal.size() == 3, "une ligne par lancement dans avant/versions.log (%d)" % journal.size())

	r = Versions.au_lancement(racine, "")
	_verifier(r["copies"] == 0 and r["erreur"] != "", "jeu sans version (chez nous) : rien fait, et dit pourquoi")

	_effacer(racine)
	print("\n%s : %d échec(s)" % ["ECHEC" if _echecs else "OK", _echecs])
	quit(1 if _echecs > 0 else 0)


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


func _verifier(condition: bool, intitule: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
	if not condition:
		_echecs += 1


func _effacer(dossier: String) -> void:
	for f in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(f))
	for d in DirAccess.get_directories_at(dossier):
		_effacer(dossier.path_join(d))
	DirAccess.remove_absolute(dossier)
