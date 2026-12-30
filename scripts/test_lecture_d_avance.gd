extends SceneTree
## =============================================================================
## test_lecture_d_avance.gd — Au premier coup, plus rien à lire sur le disque
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lecture_d_avance.gd
## Sur la carte d'essai, une fois la lecture d'avance finie : le premier coup et la première
## mort ne lisent aucun son ni aucune image. Éteinte sur les autres cartes.

const Cartes := preload("res://scripts/cartes.gd")
const Lecture := preload("res://scripts/lecture_d_avance.gd")
const Fond := preload("res://scripts/lecture_de_fond.gd")


## Godot lui demande, pour chaque fichier, s'il sait le lire : il note, et répond non.
class Oreille extends ResourceFormatLoader:
	var vus: Array[String] = []

	func _recognize_path(chemin: String, _sorte: StringName) -> bool:
		if OS.get_thread_caller_id() == OS.get_main_thread_id() and chemin.begins_with("res://") and not chemin in vus:
			vus.append(chemin)
		return false


var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Lire d'avance ===")
	root.get_node("Sauvegarde").actif = false
	for carte: String in ["jeu", "jeanzantest", "essai"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		while current_scene == null or current_scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await process_frame
		await _images(10)
		var pose: bool = current_scene.get_node("Player").has_node(Lecture.NOM)
		_verifier(pose == (carte == "essai"), "carte « %s » : %s" % [carte, "allumée" if pose else "éteinte"])
	var avance: Node = current_scene.get_node("Player").get_node(Lecture.NOM)
	var debut := Time.get_ticks_msec()
	while (avance.lecture == null or not avance.lecture.finie()) and Time.get_ticks_msec() - debut < 60000:
		await process_frame
	_verifier(avance.lecture != null and avance.lecture.finie(), "le combat est lu en tâche de fond en %.1f s" % [
		(Time.get_ticks_msec() - debut) / 1000.0])
	var voulus: Array[String] = Fond.liste(Lecture.LISTE) + Lecture.en_plus(root.get_node("Sons").evenements)
	var absents := voulus.filter(func(c: String) -> bool: return not ResourceLoader.has_cached(c))
	_verifier(voulus.size() > 100 and absents.is_empty(), "%d fichiers, tous en mémoire (sauf %s)" % [voulus.size(), absents])
	# Un script lu dans un autre fil peut bloquer le jeu pour de bon : il se lit dans le jeu, en dernier.
	var a_part: Array[String] = ["res://scripts/lancer_objets.gd", "res://scenes/player.tscn"]
	var autre: Node = Fond.pour(root, "essai sans liste", a_part)
	_verifier(autre._en_cours.is_empty() and autre._reste.is_empty() and autre._dans_le_jeu == a_part, "ni script ni scène dans un autre fil")
	await _images(5)
	_verifier(autre.finie() and autre._lus.size() == 2, "ils sont lus quand même")
	autre.queue_free()
	await _premier_coup()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _premier_coup() -> void:
	var heros: CharacterBody3D = current_scene.get_node("Player")
	heros.global_position = Vector3(30, 0.1, 0)
	root.get_node("Joueur").personnage.invulnerable = true
	var ennemi: Node3D = load("res://scripts/apparition.gd").creer("squelette_guerrier")
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = heros.global_position + Vector3(0, 0.3, 3)
	current_scene.add_child(ennemi)
	await _images(30)
	var oreille := Oreille.new()
	ResourceLoader.add_resource_format_loader(oreille, true)
	ennemi.subir_degats(1)
	await _images(30)
	ennemi.subir_degats(100000000)
	await _images(60)
	ResourceLoader.remove_resource_format_loader(oreille)
	var lus := oreille.vus.filter(func(c: String) -> bool: return not c.get_extension() in ["gd", "json"])
	_verifier(lus.is_empty(), "premier coup, puis première mort : %d fichier(s) lu(s) %s" % [lus.size(), lus])


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame
