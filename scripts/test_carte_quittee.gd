extends SceneTree
## =============================================================================
## test_carte_quittee.gd — Un ennemi naît dans l'image même où l'on quitte la carte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_carte_quittee.gd
## pouvoirs.gd le regarde un instant après sa naissance : la carte peut déjà être partie.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")


## Compte les erreurs de script : le jeu continue quand il y en a une.
class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(fonction: String, fichier: String, ligne: int, _code: String, raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s : %s" % [fichier, ligne, fonction, raison])


var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("[OK]    " if condition else "[ECHEC] ", texte)
	_echecs += int(not condition)


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 30:
		await physics_frame


func _lancer() -> void:
	var oreille := Oreille.new()
	OS.add_logger(oreille)
	for carte: String in ["jeu", "jeanzantest", "essai"]:
		await _ouvrir(carte)
		oreille.erreurs.clear()
		var ennemi := Apparition.creer("squelette_guerrier")
		ennemi.position = current_scene.get_node("Player").global_position + Vector3(6.0, 0.2, 0.0)
		current_scene.add_child(ennemi)
		await _ouvrir("jeu")  # tout de suite : aucune image entre les deux
		_verifier(oreille.erreurs.is_empty(), "%s quittée à la naissance d'un ennemi : aucune erreur de script %s" % [carte, oreille.erreurs])
	OS.remove_logger(oreille)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
