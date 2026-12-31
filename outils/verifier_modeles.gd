extends SceneTree
## verifier_modeles.gd : après l'import, compte tous les modèles, scènes et matières de la
## copie qui ne se chargent pas. Sans fenêtre, sans carte, s'arrête seul.
##   godot --headless --path . -s res://outils/verifier_modeles.gd [-- --limite=240]
## Chaque .glb/.gltf est chargé ; pour chaque .tscn/.scn/.tres/.material, chaque fichier
## dont il dépend doit exister (sans charger la scène : rien ne démarre).
## Sort en 0 si tout va, en 1 en nommant les fichiers sinon, en 2 si le temps est dépassé.

const MODELES := ["glb", "gltf"]
const AUTRES := ["tscn", "scn", "tres", "material", "res"]
const SAUTES := [".godot", ".git", "addons"]

var _erreurs: Array[String] = []


func _initialize() -> void:
	var limite := 240.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limite="):
			limite = a.substr(9).to_float()
	var debut := Time.get_ticks_msec()
	var fichiers: Array[String] = []
	_lister("res://", fichiers)
	var vus := 0
	for f in fichiers:
		if (Time.get_ticks_msec() - debut) / 1000.0 > limite:
			print("MODELES : ERREUR, plus de %d s, arret apres %d fichiers sur %d" % [limite, vus, fichiers.size()])
			quit(2)
			return
		_verifier(f)
		vus += 1
	var duree := (Time.get_ticks_msec() - debut) / 1000.0
	for e in _erreurs:
		print("MODELE CASSE : " + e)
	print("MODELES : %d fichiers, %d en erreur, %.1f s" % [vus, _erreurs.size(), duree])
	quit(1 if _erreurs.size() > 0 else 0)


func _lister(dossier: String, sortie: Array[String]) -> void:
	if FileAccess.file_exists(dossier.path_join(".gdignore")):
		return  # Godot n'importe pas ce dossier
	for d in DirAccess.get_directories_at(dossier):
		if not d.begins_with(".") and not (dossier == "res://" and d in SAUTES):
			_lister(dossier.path_join(d), sortie)
	for f in DirAccess.get_files_at(dossier):
		var ext := f.get_extension().to_lower()
		if ext in MODELES or ext in AUTRES:
			sortie.append(dossier.path_join(f))


func _verifier(chemin: String) -> void:
	if not ResourceLoader.exists(chemin):
		_erreurs.append("%s : pas importe" % chemin)
		return
	for dep in ResourceLoader.get_dependencies(chemin):
		var cible: String = dep.get_slice("::", 2) if "::" in dep else dep
		var uid: String = dep.get_slice("::", 0) if "::" in dep else ""
		var la := (cible != "" and ResourceLoader.exists(cible)) \
			or (uid.begins_with("uid://") and ResourceUID.text_to_id(uid) != ResourceUID.INVALID_ID \
				and ResourceUID.has_id(ResourceUID.text_to_id(uid)) \
				and ResourceLoader.exists(ResourceUID.get_id_path(ResourceUID.text_to_id(uid))))
		if not la:
			_erreurs.append("%s : manque %s" % [chemin, cible if cible != "" else uid])
	if chemin.get_extension().to_lower() in MODELES and load(chemin) == null:
		_erreurs.append("%s : ne se charge pas" % chemin)
