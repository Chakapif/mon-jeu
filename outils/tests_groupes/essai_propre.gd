extends SceneTree
##   godot --headless --fixed-fps 60 --path . -s res://outils/tests_groupes/essai_propre.gd
## Preuve du lanceur groupé : joué après essai_salir.gd dans le même Godot, il vérifie le retour à zéro.
## Seul, il doit être vert aussi.

const Reglages := preload("res://scripts/reglages_image.gd")

var _echecs := 0


func _verifier(c: bool, texte: String) -> void:
	print(("  [OK] " if c else "  [ECHEC] ") + texte)
	_echecs += int(not c)


func _initialize() -> void:
	_verifier(Reglages.chemin_reglages != "user://sali.cfg", "variable static remise")
	_verifier(Engine.time_scale == 1.0, "Engine.time_scale remis")
	_verifier(not paused, "arbre plus en pause")
	_verifier(ProjectSettings.get_setting("application/config/name") != "sali", "réglage du projet remis")
	_verifier(not ProjectSettings.has_setting("essai/sali"), "réglage ajouté retiré")
	_verifier(not Engine.has_meta("sali"), "méta du moteur retirée")
	var joueur = root.get_node("Joueur")
	_verifier(not joueur.has_meta("sali"), "singleton sans méta")
	_verifier(joueur.personnage != null, "singleton refait (son _init a repassé)")
	_verifier(not FileAccess.file_exists("user://sali.txt"), "user:// vidé")
	_verifier(root.get_node_or_null("Sali") == null, "arbre de scène vidé")
	_verifier(not InputMap.has_action("action_salie"), "actions remises")
	_verifier(not Input.is_action_pressed("ui_accept"), "touches relâchées")
	var n := Node.new()
	root.add_child(n)
	n.queue_free()
	await process_frame
	print("  %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)
