extends SceneTree
## Après un import : chaque son du projet se charge-t-il, et la scène principale s'ouvre-t-elle ? (mesurer_import.py)
##   godot --headless --path . --script res://outils/serveur/sons_charges.gd
## Une ligne « SONS : n chargés sur m, … » ; code 1 si un son ou la scène manque.

var _sons: Array[String] = []


func _initialize() -> void:
	_chercher("res://")
	var rates: Array[String] = []
	for chemin in _sons:
		if not ResourceLoader.load(chemin) is AudioStream:
			rates.append(chemin)
	var principale := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene: PackedScene = load(principale) if principale != "" else null
	var ok := scene != null and scene.can_instantiate()
	print("SONS : %d chargés sur %d%s ; scène principale %s" % [_sons.size() - rates.size(), _sons.size(),
		"" if rates.is_empty() else ", ratés : %s" % ", ".join(rates.slice(0, 5)), "ouverte" if ok else "INTROUVABLE"])
	quit(0 if rates.is_empty() and ok else 1)


func _chercher(dossier: String) -> void:
	for f in DirAccess.get_files_at(dossier):
		if f.get_extension() in ["ogg", "wav", "mp3"]:
			_sons.append(dossier.path_join(f))
	for d in DirAccess.get_directories_at(dossier):
		if not d.begins_with("."):
			_chercher(dossier.path_join(d))
