extends SceneTree
## =============================================================================
## test_souris.gd — Rotation au clic droit : la souris ne reste pas capturée
## =============================================================================
##   godot --headless --path . -s res://scripts/test_souris.gd
##
## Les évènements passent par le viewport, donc par _input, puis l'interface,
## puis _unhandled_input, comme en jeu.

const HORS_PANNEAU := Vector2(100, 100)
const SUR_PANNEAU := Vector2(640, 360)

var _nb_tests := 0
var _nb_echecs := 0
var _rig: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la souris ===")
	root.size = Vector2i(1280, 720)
	var joueur: Node3D = load("res://scenes/player.tscn").instantiate()
	root.add_child(joueur)
	_rig = joueur.get_node("CameraPivot")
	# Un panneau ouvert au milieu de l'écran, comme le sac.
	var panneau := Panel.new()
	panneau.position = SUR_PANNEAU - Vector2(150, 150)
	panneau.size = Vector2(300, 300)
	root.add_child(panneau)
	await process_frame

	_bouton(MOUSE_BUTTON_RIGHT, true, HORS_PANNEAU)
	_verifier(_tourne(), "clic droit maintenu : la caméra tourne")
	_bouton(MOUSE_BUTTON_RIGHT, false, HORS_PANNEAU)
	_verifier(not _tourne(), "clic droit relâché : la caméra ne bouge plus")

	# Issue #74 : sous Windows, le curseur capturé est au centre, sur le panneau.
	_bouton(MOUSE_BUTTON_RIGHT, true, HORS_PANNEAU)
	_bouton(MOUSE_BUTTON_LEFT, true, SUR_PANNEAU)
	_bouton(MOUSE_BUTTON_RIGHT, false, SUR_PANNEAU)
	_bouton(MOUSE_BUTTON_LEFT, false, SUR_PANNEAU)
	_verifier(not _tourne(), "droit relâché avant le gauche, sur le panneau : la caméra ne bouge plus")

	_verifier(_rig.get("curseur_avant_rotation") == HORS_PANNEAU,
		"position du curseur mémorisée à l'appui : %s" % _rig.get("curseur_avant_rotation"))

	_bouton(MOUSE_BUTTON_RIGHT, true, HORS_PANNEAU)
	_rig.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_verifier(not _tourne(), "fenêtre quittée (Alt+Tab) : la caméra ne bouge plus")

	print("RESUME : %d tests, %d échecs" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


func _bouton(bouton: MouseButton, appuye: bool, lieu: Vector2) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = bouton
	evenement.pressed = appuye
	evenement.position = lieu
	evenement.global_position = lieu
	root.push_input(evenement, true)


## Vrai si un mouvement de souris fait tourner la caméra.
func _tourne() -> bool:
	var avant := _rig.rotation.y
	var evenement := InputEventMouseMotion.new()
	evenement.position = HORS_PANNEAU
	evenement.relative = Vector2(40, 0)
	root.push_input(evenement, true)
	return not is_equal_approx(_rig.rotation.y, avant)


func _verifier(condition: bool, message: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("  [%s] %s" % ["OK" if condition else "ECHEC", message])
