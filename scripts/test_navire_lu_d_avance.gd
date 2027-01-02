extends SceneTree
## =============================================================================
## test_navire_lu_d_avance.gd — Le navire fantôme arrive sans rien lire sur le disque
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_navire_lu_d_avance.gd
## Son modèle se lisait à son arrivée, en pleine partie, et de nouveau à chaque passage : le jeu se figeait.
## Il se lit maintenant pendant que la brume monte, et reste en mémoire.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const LECTURE := "Lecture_navire_fantome"


## Godot lui demande, pour chaque fichier, s'il sait le lire : elle note, et répond non.
class Oreille extends ResourceFormatLoader:
	var vus: Array[String] = []

	func _recognize_path(chemin: String, _sorte: StringName) -> bool:
		if OS.get_thread_caller_id() == OS.get_main_thread_id() and chemin.begins_with("res://") and not chemin in vus:
			vus.append(chemin)
		return false


var _echecs := 0
var _navire: Node
var _horloge: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Horloge.imposee = 1
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("navire_fantome", true)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"]:
		await process_frame
	for i in 30:
		await physics_frame
	root.get_node("Joueur").personnage.immortel = true
	_navire = get_first_node_in_group("navire_fantome")
	_horloge = get_first_node_in_group("horloge_du_monde")
	_verifier(not _navire.has_node(LECTURE), "avant son annonce, rien n'est lu pour lui")
	var avant := OS.get_static_memory_usage()
	for passage in [1, 2]:
		await _un_passage(passage)
	print("mémoire du jeu après deux passages : %+.1f Mo" % ((OS.get_static_memory_usage() - avant) / 1e6))
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _un_passage(passage: int) -> void:
	_verifier(_horloge.appeler("navire") == "", "passage %d : il s'annonce" % passage)
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < 20000 and _horloge.etat("navire") == Horloge.SIGNES:
		await process_frame
		var lecture := _navire.get_node_or_null(LECTURE)
		if Time.get_ticks_msec() - debut > 1500 and (lecture == null or lecture.finie()):
			break
	_verifier(_horloge.etat("navire") == Horloge.SIGNES, "passage %d : la brume monte encore" % passage)
	while _horloge.etat("navire") == Horloge.SIGNES and _horloge.dans("navire") > 1.0:
		_horloge.avancer(0.5)
	var oreille := Oreille.new()
	ResourceLoader.add_resource_format_loader(oreille, true)
	var pire := 0
	for i in 180:
		var avant := Time.get_ticks_usec()
		await physics_frame
		pire = maxi(pire, Time.get_ticks_usec() - avant)
	ResourceLoader.remove_resource_format_loader(oreille)
	_verifier(_navire.pont != null, "passage %d : il est là" % passage)
	_verifier(oreille.vus.is_empty(), "passage %d : rien n'est lu à son arrivée (%s) ; image la plus longue %.0f ms" % [passage, ", ".join(oreille.vus), pire / 1000.0])
	_horloge.finir("navire")
	for i in 30:
		await physics_frame
	_verifier(_navire.pont == null, "passage %d : il est reparti" % passage)
