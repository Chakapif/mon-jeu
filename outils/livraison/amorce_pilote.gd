extends Node
## amorce_pilote.gd — Fait jouer un de nos pilotes par le vrai jeu exporté, sans toucher à ses fichiers.
## Posée par piloter_paquet.sh dans override.cfg, un réglage que Godot lit à côté du jeu. Elle ajoute les
## scripts du pilote (un zip à part, jamais dans le paquet), sans jamais remplacer un fichier du jeu, puis lui
## donne la main comme le ferait « godot -s ». Ce qu'il écrit va dans le rapport.


func _ready() -> void:
	var a := {}
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("--amorce-"):
			a[mot.get_slice("=", 0)] = mot.substr(mot.find("=") + 1)
	var lu := ZIPReader.new()
	if lu.open(a["--amorce-zip"]) != OK:
		return _refuser("le zip du pilote ne s'ouvre pas")
	for f in lu.get_files():
		if not f.begins_with("outils/"):
			return _refuser("le zip du pilote sort de outils/ : " + f)
		if ResourceLoader.exists("res://" + f) or FileAccess.file_exists("res://" + f):
			return _refuser("ce fichier est déjà dans le jeu : " + f)
	lu.close()
	if not ProjectSettings.load_resource_pack(a["--amorce-zip"], false):
		return _refuser("le zip du pilote ne se charge pas")
	var pilote: GDScript = load(a["--amorce-script"])
	if pilote == null or not pilote.can_instantiate():
		return _refuser("le pilote ne se lit pas : " + a["--amorce-script"])
	print("AMORCE : le pilote %s prend la main ; jeu %s, version %s, dossier des parties %s" % [a["--amorce-script"],
		ProjectSettings.get_setting("application/config/name"), ProjectSettings.get_setting("application/config/version", "?"), OS.get_user_data_dir()])
	# Une image de plus : tous les autoloads du jeu sont prêts.
	await get_tree().process_frame
	var arbre := get_tree()
	arbre.set_script(pilote)
	arbre._initialize()


func _refuser(pourquoi: String) -> void:
	print("AMORCE REFUSÉE : ", pourquoi)
	get_tree().quit(97)
