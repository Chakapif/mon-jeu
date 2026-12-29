extends SceneTree
## =============================================================================
## lister_lieu.gd — Écrit la liste des fichiers qu'un lieu lit en s'ouvrant
## =============================================================================
##   godot --headless --path . -s res://outils/lister_lieu.gd -- sauron
##   godot --headless --path . -s res://outils/lister_lieu.gd -- air eau feu terre foudre
## Pour scripts/lecture_de_fond.gd. « sauron » : le combat final, dès sa première phase ; un
## élément : sa plateforme. Ce que la carte d'essai a déjà lu n'y est pas. À relancer quand
## des modèles entrent dans un lieu ou en sortent.

const Lecture := preload("res://scripts/lecture_de_fond.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const SORTES := ["glb", "gltf", "fbx", "obj", "webp", "png", "jpg", "exr", "hdr", "svg", "ogg", "wav", "mp3", "res", "mesh", "scn"]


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
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 120:
			break
	for nom in OS.get_cmdline_user_args():
		await _un_lieu(nom)
	quit()


func _un_lieu(nom: String) -> void:
	var oreille := Oreille.new()
	ResourceLoader.add_resource_format_loader(oreille, true)
	var combat := CombatFinal.new()
	current_scene.add_child(combat)
	combat.essai.commencer()
	if nom == "sauron":
		combat.aller_a_la_phase(1)
	else:
		combat.aller_a_la_plateforme(nom)
	for i in 600:  # ses premières attaques aussi
		await physics_frame
	ResourceLoader.remove_resource_format_loader(oreille)
	combat.arreter()
	combat.free()
	var fichiers := oreille.vus
	# Les plus gros d'abord : si le héros arrive avant la fin, il ne manque que des petits.
	fichiers.sort_custom(func(a: String, b: String) -> bool: return _poids(a) > _poids(b))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Lecture.DOSSIER))
	var sortie := FileAccess.open(Lecture.DOSSIER + nom + ".json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify({"_": "Écrit par outils/lister_lieu.gd : ne pas modifier à la main.",
		"fichiers": fichiers}, "\t") + "\n")
	print("LISTE %s : %d fichiers, %.1f Mo" % [nom, fichiers.size(),
		fichiers.reduce(func(s: float, c: String) -> float: return s + _poids(c), 0.0) / 1048576.0])


func _poids(chemin: String) -> float:
	return FileAccess.get_file_as_bytes(chemin).size()
