extends SceneTree
## =============================================================================
## test_bouton_carte.gd — Bouton Carte et touche M
## =============================================================================
##   godot --headless --path . -s res://scripts/test_bouton_carte.gd

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du bouton Carte ===")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var hud: CanvasLayer = scene.get_node("Hud")

	# Sans abonné : rien ne doit casser (les erreurs apparaîtraient ci-dessous).
	hud.bouton_carte.pressed.emit()
	await _touche(KEY_M)
	_verifier(hud.panneau_ouvert == null, "sans abonné : aucun panneau ouvert")

	var demandes := [0]
	var ouvertures := [0]
	hud.carte_demandee.connect(func(): demandes[0] += 1)
	hud.panneau_ouvert_change.connect(func(): ouvertures[0] += 1)
	await _touche(KEY_J)
	_verifier(hud.panneau_ouvert == hud.panneau_journal and ouvertures[0] == 1 and demandes[0] == 0,
		"ouvrir le journal émet panneau_ouvert_change")
	await _touche(KEY_M)
	_verifier(demandes[0] == 1 and hud.panneau_ouvert == null and ouvertures[0] == 1,
		"touche M : carte demandée, journal fermé")
	hud.bouton_sac.pressed.emit()
	hud.bouton_carte.pressed.emit()
	_verifier(demandes[0] == 2 and hud.panneau_ouvert == null and ouvertures[0] == 2,
		"bouton Carte : carte demandée, sac fermé")
	await process_frame

	var rangee: Rect2 = hud.bouton_journal.get_parent().get_global_rect()
	var cases: Rect2 = hud.emplacements_sorts[0].get_parent().get_global_rect()
	var xp: Rect2 = hud.get_node("Racine/BarreExperience").get_global_rect()
	var ecran: Rect2 = hud.get_node("Racine").get_global_rect()
	_verifier(not rangee.intersects(cases) and not rangee.intersects(xp) and ecran.encloses(rangee),
		"la rangée %s tient à droite des cases %s" % [rangee, cases])

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
