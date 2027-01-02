extends SceneTree
## =============================================================================
## test_lieux_ailleurs.gd — Les lieux des quêtes 4 à 6, sur une autre carte
## =============================================================================
##   godot --headless --path . -s res://scripts/test_lieux_ailleurs.gd
## Le phare, la cale et la messe (histoire_acte1b/acte1b.gd) ne sont que sur la carte d'essai.
## Ailleurs, comme au grand siège ouvert seul, le module s'en va sans rien faire : avant de
## partir, il cherchait le phare qu'il n'avait pas bâti. Code 1 si échec.

const Lieux := preload("res://scripts/histoire_acte1b/acte1b.gd")

var _oreille := Oreille.new()


class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_prevenir: bool, type: int, _piles: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s %s" % [fichier, ligne, code, raison])


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	OS.add_logger(_oreille)
	var carte := Node3D.new()
	root.add_child(carte)
	await physics_frame  # posé au début d'une image de physique, comme la première carte d'un lancement
	var lieux := Lieux.new()
	carte.add_child(lieux)
	for i in 5:
		await physics_frame
	OS.remove_logger(_oreille)
	var parti := not is_instance_valid(lieux)
	print("[OK]    " if parti else "[ECHEC] ", "sur une autre carte, il s'en va")
	var calme := _oreille.erreurs.is_empty()
	print("[OK]    " if calme else "[ECHEC] ", "sans chercher un phare qu'il n'a pas %s" % [_oreille.erreurs])
	quit(0 if parti and calme else 1)
