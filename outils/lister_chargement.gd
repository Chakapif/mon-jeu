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

var _oreille := Oreille.new()


## Godot lui demande, pour chaque fichier, s'il sait le lire : il note, et répond non.
class Oreille extends ResourceFormatLoader:
	var vus: Array[String] = []

	func _recognize_path(chemin: String, _sorte: StringName) -> bool:
		if chemin.begins_with("res://assets/") and chemin.get_extension() in SORTES and not chemin in vus:
			vus.append(chemin)
		return false


func _initialize() -> void:
	_lister.call_deferred()


func _lister() -> void:
	var carte: String = (OS.get_cmdline_user_args() + PackedStringArray(["essai"]))[0]
	ResourceLoader.add_resource_format_loader(_oreille, true)
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	ResourceLoader.remove_resource_format_loader(_oreille)
	var fichiers := _oreille.vus
	# Les plus gros d'abord : la fin de la barre ne traîne pas sur un seul fichier.
	fichiers.sort_custom(func(a: String, b: String) -> bool: return _poids(a) > _poids(b))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ChargementCarte.DOSSIER))
	var sortie := FileAccess.open(ChargementCarte.DOSSIER + carte + ".json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify({"_": "Écrit par outils/lister_chargement.gd : ne pas modifier à la main.",
		"fichiers": fichiers}, "\t") + "\n")
	print("%s : %d fichiers, %.0f Mo" % [carte, fichiers.size(),
		fichiers.reduce(func(s: float, c: String) -> float: return s + _poids(c), 0.0) / 1048576.0])
	quit()


func _poids(chemin: String) -> float:
	return FileAccess.get_file_as_bytes(chemin).size()
