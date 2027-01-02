extends RefCounted
## =============================================================================
## relance.gd — Fermer le jeu, le rouvrir pour une mesure dans un dossier à part, puis revenir
## =============================================================================
## Une matière déjà dessinée ne fige plus rien : pour mesurer la première fois, il faut repartir de zéro. Deux réserves la
## gardent : celle de Godot (dans le dossier de données du jeu) et celle du pilote graphique (rangée d'après le texte du
## programme). Chaque passage a donc un dossier de données neuf, et une limite de Godot un peu changée (« max_decals »,
## écrite dans tous les programmes, sans rien changer à l'image) : ni l'une ni l'autre ne reconnaît plus rien.
## Cette limite se lit au tout début du lancement, dans override.cfg : il s'écrit juste avant, et le jeu rouvert remet
## aussitôt ce qui y était.
##
## La vraie partie n'est ni lue, ni écrite : le dossier de données n'est pas le sien. Seuls les réglages de l'image
## (À_COPIER) y sont copiés, pour mesurer la même image.

const RelanceRendu := preload("res://scripts/relance_rendu.gd")
const DRAPEAU := "--mesure-fluidite="   # sans:<dossier> ou avec:<dossier>
const RETOUR := "--apres-mesure="       # <dossier>, à effacer
const MARQUE := "skydown-mesure-"
const A_COPIER := ["reglages.cfg", "rendu.cfg", "accueil.cfg"]
const LIMITE := ["rendering", "limits/opengl/max_decals"]
const TENIR_S := 2.0


## ["sans" ou "avec", dossier], ou [] hors d'une mesure.
static func demandee(options: PackedStringArray) -> PackedStringArray:
	for o in options:
		if o.begins_with(DRAPEAU):
			var reste := o.substr(DRAPEAU.length())
			var coupe := reste.find(":")
			if coupe > 0 and reste.left(coupe) in ["sans", "avec"]:
				return PackedStringArray([reste.left(coupe), reste.substr(coupe + 1)])
	return PackedStringArray()


## Prépare le dossier d'une mesure neuve. Renvoie son chemin, "" si le système n'en veut pas.
static func preparer() -> String:
	var dossier := OS.get_cache_dir().path_join("%s%d" % [MARQUE, int(Time.get_unix_time_from_system())])
	if DirAccess.make_dir_recursive_absolute(dossier) != OK:
		return ""
	var variable := _variable()
	ecrire(dossier, {"variable": variable, "valeur": OS.get_environment(variable), "journaux": OS.get_user_data_dir().path_join("logs"),
		"donnees": OS.get_user_data_dir(), "arguments": Array(_arguments()), "essais": {}, "ecrase": null})
	return dossier


static func lire(dossier: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(dossier.path_join("mesure.json")))
	return lu if lu is Dictionary else {}


static func ecrire(dossier: String, carnet: Dictionary) -> void:
	var f := FileAccess.open(dossier.path_join("mesure.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(carnet, "\t"))


static func _variable() -> String:
	return "APPDATA" if OS.get_name() == "Windows" else "XDG_DATA_HOME"


# Ceux de ce lancement, sans carte choisie ni ancienne mesure, et le rendu en clair.
static func _arguments() -> PackedStringArray:
	var sortie := PackedStringArray()
	var projet := RelanceRendu.dossier_du_projet()
	if projet != "":
		sortie.append_array(["--path", projet])
	var moteur: PackedStringArray = RelanceRendu.options_du_lancement()[0]
	var i := 0
	while i < moteur.size():
		if moteur[i] in ["--path", "--rendering-method", "-s", "--script"]:
			i += 2
			continue
		sortie.append(moteur[i])
		i += 1
	sortie.append_array(["--rendering-method", RenderingServer.get_current_rendering_method(), "--"])
	for a in OS.get_cmdline_user_args():
		if not (a.begins_with("--carte=") or a.begins_with(DRAPEAU) or a.begins_with(RETOUR) or a.begins_with(RelanceRendu.DRAPEAU)):
			sortie.append(a)
	return sortie


## Rouvre le jeu pour [param passage] (« sans », « avec »), ou le jeu normal (« retour »), puis ferme celui-ci.
## Faux : le nouveau n'est pas parti, on reste, et tout est remis.
static func ouvrir(arbre: SceneTree, dossier: String, passage: String) -> bool:
	var carnet := lire(dossier)
	if carnet.is_empty():
		return false
	var args := PackedStringArray(carnet["arguments"])
	var variable: String = carnet["variable"]
	var ici := OS.get_environment(variable)
	var nous := OS.get_user_data_dir()
	if passage == "retour":
		args.append(RETOUR + dossier)
		_remettre_la_variable(variable, carnet["valeur"])
	else:
		args.append(DRAPEAU + passage + ":" + dossier)
		OS.set_environment(variable, dossier.path_join(passage))
		var neuf := OS.get_user_data_dir()
		if neuf == nous or not MARQUE in neuf:
			_remettre_la_variable(variable, ici)
			return false
		DirAccess.make_dir_recursive_absolute(neuf)
		for nom: String in A_COPIER:
			if FileAccess.file_exists(str(carnet["donnees"]).path_join(nom)):
				DirAccess.copy_absolute(str(carnet["donnees"]).path_join(nom), neuf.path_join(nom))
		if not _changer_la_limite(dossier, carnet):
			_remettre_la_variable(variable, ici)
			return false
	var pid := OS.create_instance(args)
	_remettre_la_variable(variable, ici)
	var tenu := pid > 0
	if tenu:
		await arbre.create_timer(TENIR_S, true, false, true).timeout
		tenu = OS.is_process_running(pid)
	if not tenu:
		remettre_la_limite(dossier)
		return false
	arbre.quit()
	return true


static func _remettre_la_variable(variable: String, valeur: String) -> void:
	if valeur == "":
		OS.unset_environment(variable)
	else:
		OS.set_environment(variable, valeur)


static func _fichier_de_la_limite() -> String:
	return (OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://")).path_join("override.cfg")


# Une valeur jamais prise deux fois : 300 suites possibles, tirées de l'heure, et différentes pour les deux passages.
static func _changer_la_limite(dossier: String, carnet: Dictionary) -> bool:
	var chemin := _fichier_de_la_limite()
	var avant: Variant = FileAccess.get_file_as_string(chemin) if FileAccess.file_exists(chemin) else null
	var fichier := ConfigFile.new()
	if avant != null and fichier.parse(avant) != OK:
		return false
	carnet["ecrase"] = avant
	carnet["limite_changee"] = true
	ecrire(dossier, carnet)
	@warning_ignore("integer_division")
	fichier.set_value(LIMITE[0], LIMITE[1], 65 + int(Time.get_unix_time_from_system()) / 20 % 300)
	return fichier.save(chemin) == OK


## À l'ouverture du jeu rouvert, sa limite lue : le fichier redevient ce qu'il était.
static func remettre_la_limite(dossier: String) -> void:
	var carnet := lire(dossier)
	if not carnet.get("limite_changee", false):
		return
	var chemin := _fichier_de_la_limite()
	if carnet["ecrase"] == null:
		DirAccess.remove_absolute(chemin)
	else:
		var f := FileAccess.open(chemin, FileAccess.WRITE)
		if f != null:
			f.store_string(carnet["ecrase"])
	carnet["limite_changee"] = false
	ecrire(dossier, carnet)


## De retour dans le jeu normal : le dossier de la mesure s'efface, et lui seul.
static func effacer(dossier: String) -> void:
	if dossier.get_file().begins_with(MARQUE) and dossier.get_base_dir() == OS.get_cache_dir():
		_vider(dossier)


static func _vider(dossier: String) -> void:
	for nom in DirAccess.get_directories_at(dossier):
		_vider(dossier.path_join(nom))
	for nom in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(nom))
	DirAccess.remove_absolute(dossier)
