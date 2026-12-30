extends SceneTree
## =============================================================================
## lister_combat.gd — Écrit la liste des fichiers lus pour la première fois en combat
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/lister_combat.gd
## Pour scripts/lecture_d_avance.gd. Sur la carte d'essai, une fois la carte ouverte : chaque
## sort du héros, avec chaque sorte d'arme, contre chaque sorte d'ennemi, jusqu'à sa mort et à
## la fouille. À relancer quand des sorts, des ennemis ou des effets entrent dans le jeu.

const SORTIE := "res://scripts/chargements/lieux/combat.json"
const SORTES := ["glb", "gltf", "fbx", "obj", "webp", "png", "jpg", "exr", "svg", "res", "mesh", "scn", "tscn", "tres", "gdshader", "material"]
const ARMES := ["epee", "hache", "dague", "baton", "arc", "arbalete"]
const ENNEMIS := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_hache_bouclier",
	"squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre", "squelette_chevalier", "squelette_golem",
	"infernal", "gobelin_voleur"]
const DALLE := Vector3(30, 0.1, 0)


## Godot lui demande, pour chaque fichier, s'il sait le lire : il note, et répond non.
class Oreille extends ResourceFormatLoader:
	var vus := {}

	func _recognize_path(chemin: String, _sorte: StringName) -> bool:
		if chemin.begins_with("res://") and not chemin.begins_with("res://.godot/") and chemin.get_extension() in SORTES:
			vus[chemin] = true
		return false


var _oreille := Oreille.new()
var _heros: CharacterBody3D
var _donnees: Node


func _initialize() -> void:
	_lister.call_deferred()


func _lister() -> void:
	seed(1)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("lecture_d_avance", false)  # sinon, il n'y aurait plus rien à voir
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 60:
			break
	await _images(300)
	_donnees = root.get_node("Joueur")
	_donnees.personnage.definir_niveau(60)
	_donnees.personnage.invulnerable = true
	_heros = current_scene.get_node("Player")
	_heros.global_position = DALLE
	await _images(30)
	ResourceLoader.add_resource_format_loader(_oreille, true)
	var sorts := _ids_des_sorts()
	var rang := 0
	for arme: String in ARMES:
		_donnees.equiper("arme", arme)
		await _images(10)
		for sort: String in sorts:
			var cible := _ennemi(ENNEMIS[rang % ENNEMIS.size()])
			rang += 1
			await _images(20)
			_donnees.personnage.restaurer_tout()
			var combat: Node = _heros.get_node("CombatJoueur")
			combat._recharges.clear()
			if combat.lancer(sort):
				await _images(90)
			if is_instance_valid(cible):
				if cible.est_vivant():
					cible.subir_degats(100000000)
				await _images(40)
				if is_instance_valid(cible) and cible.has_method("prendre_butin") and not cible.butin.is_empty():
					cible.prendre_butin()
				await _images(10)
				if is_instance_valid(cible):
					cible.queue_free()
	ResourceLoader.remove_resource_format_loader(_oreille)
	var fichiers := _oreille.vus.keys().filter(func(c: String) -> bool: return ResourceLoader.exists(c))
	fichiers.sort()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SORTIE.get_base_dir()))
	var sortie := FileAccess.open(SORTIE, FileAccess.WRITE)
	sortie.store_string(JSON.stringify({"_": "Écrit par outils/lister_combat.gd : ne pas modifier à la main.",
		"fichiers": fichiers}, "\t") + "\n")
	sortie.close()
	print("LISTE : %d fichiers lus pour la première fois en combat, %d sorts essayés par arme" % [fichiers.size(), sorts.size()])
	quit()


func _ids_des_sorts() -> Array:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/capacites.json"))
	var liste: Array = lu if lu is Array else lu.get("capacites", lu.values())
	return liste.filter(func(c: Variant) -> bool: return c is Dictionary and c.has("id")).map(func(c: Dictionary) -> String: return c["id"])


func _ennemi(id: String) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scripts/apparition.gd").creer(id)
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _heros.global_position + Vector3(0, 0.3, 6)
	current_scene.add_child(ennemi)
	return ennemi


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame
