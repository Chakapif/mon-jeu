extends SceneTree
## =============================================================================
## test_assets.gd — Effets, sons, musiques, interface et polices ajoutés
## =============================================================================
##   godot --headless --path . -s res://scripts/test_assets.gd
## Vérifie que chaque fichier se charge, que chaque effet s'instancie et que
## chaque pack contient sa licence.

const CATEGORIES := ["sons", "musiques", "effets", "interface", "polices"]
const LICENCES := ["License.txt", "LICENSE", "OFL.txt"]
const EXTENSIONS := ["ogg", "wav", "mp3", "png", "webp", "ttf", "tscn", "tres", "gd", "gdshader"]
const CARACTERES := "éèêàçœÉÈÀÇŒ«»’"

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des assets ===")
	var scenes: Array[String] = []
	for categorie in CATEGORIES:
		var racine := "res://assets/%s" % categorie
		var packs := DirAccess.get_directories_at(racine)
		_verifier(not packs.is_empty(), "%s : au moins un pack" % categorie)
		for pack in packs:
			_tester_pack("%s/%s" % [racine, pack], scenes)
	for chemin in scenes:
		await _tester_effet(chemin)
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
		print("[ECHEC] ", intitule)


func _tester_pack(dossier: String, scenes: Array[String]) -> void:
	var licence := false
	for nom in LICENCES:
		licence = licence or FileAccess.file_exists("%s/%s" % [dossier, nom])
	_verifier(licence, "%s : licence absente" % dossier)
	var fichiers := _fichiers(dossier)
	var charges := 0
	for chemin in fichiers:
		var ressource := load(chemin)
		_verifier(ressource != null, "%s ne se charge pas" % chemin)
		if ressource == null:
			continue
		charges += 1
		if ressource is GDScript:
			_verifier(ressource.can_instantiate() and not ressource.is_tool(),
				"%s : script invalide ou @tool" % chemin)
		elif ressource is AudioStream:
			_verifier(ressource.get_length() > 0.0, "%s : son vide" % chemin)
			if dossier.contains("/musiques/"):
				_verifier(ressource.get("loop") == true, "%s : pas en boucle" % chemin)
		elif ressource is FontFile:
			for caractere in CARACTERES:
				_verifier(ressource.has_char(caractere.unicode_at(0)),
					"%s : caractère %s absent" % [chemin, caractere])
		elif ressource is PackedScene:
			scenes.append(chemin)
	_verifier(charges > 0, "%s : aucun fichier chargé" % dossier)
	print("[OK]    %s : %d fichiers" % [dossier, charges])


func _fichiers(dossier: String) -> Array[String]:
	var liste: Array[String] = []
	for nom in DirAccess.get_files_at(dossier):
		if nom.get_extension() in EXTENSIONS:
			liste.append("%s/%s" % [dossier, nom])
	for sous in DirAccess.get_directories_at(dossier):
		liste.append_array(_fichiers("%s/%s" % [dossier, sous]))
	return liste


func _tester_effet(chemin: String) -> void:
	var effet: Node = (load(chemin) as PackedScene).instantiate()
	_verifier(effet != null and effet.get_script() != null, "%s : sans script" % chemin)
	if effet == null:
		return
	root.add_child(effet)
	for i in 3:
		await process_frame
	if is_instance_valid(effet):
		effet.queue_free()
		await process_frame
	print("[OK]    effet joué : ", chemin)
