extends SceneTree
## =============================================================================
## lister_chargement.gd — Écrit la liste des fichiers qu'une carte lit en s'ouvrant
## =============================================================================
##   godot --headless --path . -s res://outils/lister_chargement.gd -- essai
## Pour scripts/chargement_carte.gd. À relancer quand des modèles entrent dans la carte ou en
## sortent ; une liste un peu ancienne marche encore, elle aide seulement moins.

const Cartes := preload("res://scripts/cartes.gd")
const ChargementCarte := preload("res://scripts/chargement_carte.gd")
const SORTES := ["glb", "gltf", "fbx", "obj", "webp", "png", "jpg", "exr", "hdr", "svg", "ogg", "wav", "mp3", "res", "mesh", "scn"]


func _initialize() -> void:
	_lister.call_deferred()


func _lister() -> void:
	var carte: String = (OS.get_cmdline_user_args() + PackedStringArray(["essai"]))[0]
	var deja := _en_memoire()  # ce que tout le jeu lit, sans ouvrir de carte
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	var fichiers := _en_memoire().filter(func(c: String) -> bool: return not c in deja)
	# Les plus gros d'abord : la fin de la barre ne traîne pas sur un seul fichier.
	fichiers.sort_custom(func(a: String, b: String) -> bool: return _poids(a) > _poids(b))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ChargementCarte.DOSSIER))
	var sortie := FileAccess.open(ChargementCarte.DOSSIER + carte + ".json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify({"_": "Écrit par outils/lister_chargement.gd : ne pas modifier à la main.",
		"fichiers": fichiers}, "\t") + "\n")
	print("%s : %d fichiers, %.0f Mo" % [carte, fichiers.size(),
		fichiers.reduce(func(s: float, c: String) -> float: return s + _poids(c), 0.0) / 1048576.0])
	quit()


func _en_memoire() -> Array[String]:
	var vus: Array[String] = []
	_parcourir("res://assets", vus)
	return vus


func _parcourir(dossier: String, vus: Array[String]) -> void:
	for nom in ResourceLoader.list_directory(dossier):
		var chemin := dossier.path_join(nom)
		if nom.ends_with("/"):
			_parcourir(chemin.trim_suffix("/"), vus)
		elif chemin.get_extension() in SORTES and ResourceLoader.has_cached(chemin):
			vus.append(chemin)


func _poids(chemin: String) -> float:
	return FileAccess.get_file_as_bytes(chemin).size()
