extends Node
## =============================================================================
## versions.gd — Changer de version sans rien perdre (versions des joueurs)
## =============================================================================
## Le premier des autoloads, mais seulement dans une version des joueurs : outils/livraison/
## fabriquer.py l'ajoute à la copie d'export. Chez nous il n'existe pas, rien ne change.
##
## Le dossier des parties (user://) ne dépend pas de la version : l'export pose un nom fixe
## (application/config/custom_user_dir_name). La partie, les touches et les réglages d'une
## version sont donc relus par la suivante. Quand la version change, tout ce que ce dossier
## contient est d'abord copié dans user://avant/<ancienne version>/ (sans les journaux, les
## caches d'image ni les copies d'avant), puis la nouvelle version est écrite dans version.txt.
## Chaque lancement a sa ligne dans user://avant/versions.log, et dans le journal de partie.

const AVANT := "avant"
const FICHIER := "version.txt"
## Ni copiés ni comptés : ils se refont, ou ce sont déjà des copies.
const SAUTER := ["avant", "logs", "shader_cache", "vulkan"]

var resultat := {}


func _ready() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	resultat = au_lancement("user://", version)
	print("[versions] ", resultat["ligne"])
	_noter.call_deferred()


func _noter() -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug:
		debug.noter("versions", resultat["ligne"])


## Ce que fait le lancement d'une version [param version] dans le dossier [param racine].
## Rend {"ancienne", "nouvelle", "copies", "dossier", "erreur", "ligne"}.
static func au_lancement(racine: String, version: String) -> Dictionary:
	var r := {"ancienne": "", "nouvelle": version, "copies": 0, "dossier": "", "erreur": ""}
	var chemin := racine.path_join(FICHIER)
	r["ancienne"] = FileAccess.get_file_as_string(chemin).strip_edges() if FileAccess.file_exists(chemin) else ""
	if version == "":
		r["erreur"] = "pas de version dans ce jeu : rien fait"
	elif r["ancienne"] == version:
		pass
	else:
		var a_copier := _fichiers(racine, "")
		if r["ancienne"] != "" or not a_copier.is_empty():
			var nom: String = r["ancienne"] if r["ancienne"] != "" else "sans-version"
			var dossier := racine.path_join(AVANT).path_join(nom.validate_filename())
			if DirAccess.dir_exists_absolute(dossier):
				dossier += "-" + Time.get_datetime_string_from_system().replace(":", "-")
			r["dossier"] = dossier
			for rel: String in a_copier:
				DirAccess.make_dir_recursive_absolute(dossier.path_join(rel.get_base_dir()))
				var e := DirAccess.copy_absolute(racine.path_join(rel), dossier.path_join(rel))
				if e != OK:
					r["erreur"] += "copie ratée (%s) : %s ; " % [error_string(e), rel]
				else:
					r["copies"] += 1
		if r["erreur"] == "":
			var f := FileAccess.open(chemin, FileAccess.WRITE)
			if f:
				f.store_string(version + "\n")
				f.close()
			else:
				r["erreur"] = "version.txt pas écrit : %s" % error_string(FileAccess.get_open_error())
		else:
			r["erreur"] += "version.txt laissé à l'ancienne, la copie sera refaite au prochain lancement"
	r["ligne"] = "%s version %s, avant %s : %d fichier(s) copié(s)%s%s" % [
		Time.get_datetime_string_from_system(), version if version != "" else "?",
		r["ancienne"] if r["ancienne"] != "" else "aucune", r["copies"],
		" dans " + r["dossier"] if r["dossier"] != "" else "",
		" ; ERREUR : " + r["erreur"] if r["erreur"] != "" else ""]
	DirAccess.make_dir_recursive_absolute(racine.path_join(AVANT))
	var chemin_journal := racine.path_join(AVANT).path_join("versions.log")
	var journal := FileAccess.open(chemin_journal,
		FileAccess.READ_WRITE if FileAccess.file_exists(chemin_journal) else FileAccess.WRITE)
	if journal:
		journal.seek_end()
		journal.store_line(r["ligne"])
		journal.close()
	return r


## Les fichiers de [param racine] (chemins relatifs), sans SAUTER ni les .log.
static func _fichiers(racine: String, sous: String) -> PackedStringArray:
	var liste := PackedStringArray()
	var ici := racine.path_join(sous)
	for f in DirAccess.get_files_at(ici):
		if not f.ends_with(".log") and f != FICHIER:
			liste.append(sous.path_join(f) if sous != "" else f)
	for d in DirAccess.get_directories_at(ici):
		if sous == "" and d in SAUTER:
			continue
		liste.append_array(_fichiers(racine, sous.path_join(d) if sous != "" else d))
	return liste
