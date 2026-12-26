extends SceneTree
## =============================================================================
## test_marche.gd — Course par défaut, marche tant que Maj est maintenue
## =============================================================================
##   godot --headless --path . -s res://scripts/test_marche.gd
##
## De vraies touches physiques sont injectées : la table d'entrées est testée.

var _nb_tests := 0
var _nb_echecs := 0
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la marche ===")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200.0, 1.0, 200.0)
	forme.position.y = -0.5
	sol.add_child(forme)
	root.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	root.add_child(_joueur)
	await _images()

	_touche(KEY_W, true)
	await _verifier_allure("W seul : course", _joueur.vitesse, "kaykit/Running_A")
	_touche(KEY_SHIFT, true)
	await _verifier_allure("Maj + W : marche", _joueur.vitesse_marche, "kaykit/Walking_A")
	_touche(KEY_SHIFT, false)
	await _verifier_allure("Maj relâchée : course", _joueur.vitesse, "kaykit/Running_A")
	_touche(KEY_W, false)
	_touche(KEY_SHIFT, true)
	await _verifier_allure("Maj seule : immobile", 0.0, "kaykit/Idle_A")
	_touche(KEY_Q, true)
	await _verifier_allure("Maj + pas de côté : marche", _joueur.vitesse_marche, "kaykit/Walking_A")
	_touche(KEY_Q, false)
	_touche(KEY_SHIFT, false)
	# Marche arrière (#95) : plus lente, et Maj la ralentit aussi.
	_touche(KEY_S, true)
	await _verifier_allure("S : recul", _joueur.vitesse * _joueur.part_recul, "recul/Walking_Backwards")
	_touche(KEY_SHIFT, true)
	await _verifier_allure("Maj + S : recul au pas", _joueur.vitesse_marche * _joueur.part_recul,
		"recul/Walking_Backwards")
	var cadence: float = _joueur.get_node("AnimationPlayer").get_playing_speed()
	var attendue: float = _joueur.cadence_recul * _joueur.vitesse_marche / _joueur.vitesse
	_nb_tests += 1
	_nb_echecs += int(absf(cadence - attendue) > 0.01)
	print("  [%s] cadence du recul au pas : %.2f" % ["OK" if absf(cadence - attendue) <= 0.01 else "ECHEC", cadence])
	_touche(KEY_SHIFT, false)
	_touche(KEY_S, false)

	print("RESUME : %d tests, %d échecs" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


func _touche(code: Key, appuyee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.pressed = appuyee
	evenement.shift_pressed = code == KEY_SHIFT or Input.is_physical_key_pressed(KEY_SHIFT)
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()


func _verifier_allure(nom: String, attendue: float, animation: String) -> void:
	await _images()
	var mesuree := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	var jouee: String = _joueur.get_node("AnimationPlayer").current_animation
	_nb_tests += 1
	var bon := absf(mesuree - attendue) < 0.01 and jouee == animation
	if not bon:
		_nb_echecs += 1
	print("  [%s] %s : %.2f m/s, %s" % ["OK" if bon else "ECHEC", nom, mesuree, jouee])


func _images() -> void:
	for i in 6:
		await physics_frame
