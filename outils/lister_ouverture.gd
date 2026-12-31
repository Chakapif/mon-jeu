extends SceneTree
## =============================================================================
## lister_ouverture.gd — Écrit la liste des fichiers qu'une carte lit en s'ouvrant
## =============================================================================
##   godot --headless --path . -s res://outils/lister_ouverture.gd -- essai
## Pour scripts/ouverture_d_avance.gd : ce que la carte lit après sa scène (lieux, systèmes, modèles
## des postes, sons), dans l'ordre où elle le lit, pendant ses dix premières secondes. Une partie
## neuve. Écrit scripts/chargements/ouverture/<carte>.json. À relancer quand une carte change
## beaucoup : un fichier disparu est sauté, un fichier oublié est lu par la carte elle-même.

const Cartes := preload("res://scripts/cartes.gd")
const OuvertureDAvance := preload("res://scripts/ouverture_d_avance.gd")
const DUREE_MS := 10000


## Godot lui demande, pour chaque fichier, s'il sait le lire : il note, et répond non.
class Oreille extends ResourceFormatLoader:
	var vus: Array[String] = []

	func _recognize_path(chemin: String, _sorte: StringName) -> bool:
		if chemin.begins_with("res://") and not chemin.begins_with("res://.godot/") and not chemin in vus:
			vus.append(chemin)
		return false


func _initialize() -> void:
	_lister.call_deferred()


func _lister() -> void:
	var carte := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "essai"
	root.get_node("Sauvegarde").actif = false
	var scene: PackedScene = load(Cartes.CARTES[carte]["scene"])
	var oreille := Oreille.new()
	ResourceLoader.add_resource_format_loader(oreille, true)
	var debut := Time.get_ticks_msec()
	change_scene_to_packed(scene)
	while Time.get_ticks_msec() - debut < DUREE_MS:
		await process_frame
	ResourceLoader.remove_resource_format_loader(oreille)
	var fichiers := oreille.vus.filter(func(c: String) -> bool: return ResourceLoader.exists(c))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OuvertureDAvance.DOSSIER))
	var sortie := FileAccess.open(OuvertureDAvance.DOSSIER + carte + ".json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify({"_": "Écrit par outils/lister_ouverture.gd : ne pas modifier à la main.",
		"fichiers": fichiers}, "\t") + "\n")
	sortie.close()
	print("LISTE %s : %d fichiers lus en s'ouvrant, après la scène" % [carte, fichiers.size()])
	quit()
