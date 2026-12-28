extends SceneTree
## =============================================================================
## test_journal_accueil.gd — Le journal de débogage survit au changement de carte
## =============================================================================
##   godot --headless --path . -s res://scripts/test_journal_accueil.gd

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _journal: Node


# Retient les erreurs du moteur (les avertissements ne comptent pas).
class Erreurs extends Logger:
	var vues: Array[String] = []

	func _log_error(fonction: String, fichier: String, ligne: int, code: String,
			raison: String, _editeur: bool, genre: int, _piles: Array[ScriptBacktrace]) -> void:
		if genre != ERROR_TYPE_WARNING:
			vues.append("%s %s (%s:%d %s)" % [code, raison, fichier, ligne, fonction])


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Journal de débogage et changement de carte ===")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.intervalle_instantane = 0.1
	root.add_child(_journal)
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier_suivi("première carte")

	var erreurs := Erreurs.new()
	OS.add_logger(erreurs)
	await _ouvrir(Cartes.ACCUEIL)
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	OS.remove_logger(erreurs)
	_verifier(erreurs.vues.is_empty(), "aller-retour par l'accueil sans erreur : %d %s" % [
		erreurs.vues.size(), erreurs.vues.slice(0, 1)])
	_verifier_suivi("nouvelle carte")

	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Attend la scène, puis assez longtemps pour que le journal cherche le joueur.
func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await create_timer(0.5).timeout


func _verifier_suivi(quand: String) -> void:
	_verifier(_journal._joueur == current_scene.get_node("Player"), "%s : le joueur est suivi" % quand)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
