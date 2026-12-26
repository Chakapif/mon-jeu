extends SceneTree
## =============================================================================
## test_barre_experience.gd — La barre d'expérience suit le personnage
## =============================================================================
##   godot --headless --path . -s res://scripts/test_barre_experience.gd

var _echecs := 0
var _barre: ProgressBar


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la barre d'expérience ===")
	var p: Personnage = root.get_node("Joueur").personnage
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	_barre = scene.get_node("Hud/Racine/BarreExperience")
	var message: Label = scene.get_node("Hud/Racine/MessageNiveau")
	var ennemis := scene.get_node("Ennemis").get_children()
	_verifier(_barre.value == 0 and _barre.etiquette_niveau.text == "Niveau 1"
		and not message.visible, "au départ : " + _etat())

	# Un squelette donne 1 niveau : l'expérience en cours est gardée.
	p.ajouter_experience(40)
	_verifier(_barre.value == 40 and _barre.max_value == p.obtenir_experience_requise()
		and not message.visible, "après 40 d'expérience : " + _etat())

	ennemis[0].subir_degats(ennemis[0].pv_max)
	_verifier(_barre.value == 40 and _barre.max_value == p.obtenir_experience_requise()
		and _barre.etiquette_niveau.text == "Niveau 2" and message.visible,
		"après la mort d'un squelette : " + _etat())

	p.ajouter_experience(p.obtenir_experience_requise() - p.obtenir_experience() + 7)
	_verifier(_barre.value == 7 and _barre.max_value == p.obtenir_experience_requise()
		and _barre.etiquette_niveau.text == "Niveau 3"
		and message.visible and message.text == "Niveau 3"
		and message.mouse_filter == Control.MOUSE_FILTER_IGNORE and not paused,
		"après une montée : %s, message « %s »" % [_etat(), message.text])
	await create_timer(_barre.DUREE_MESSAGE + 0.3).timeout
	_verifier(not message.visible, "le message disparaît seul")

	p.definir_niveau(Catalogue.niveau_max())
	_verifier(_barre.value == _barre.max_value and _barre.max_value > 0
		and _barre.etiquette_niveau.text == "Niveau %d" % Catalogue.niveau_max()
		and not message.visible, "au niveau maximum : " + _etat())

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _etat() -> String:
	return "%s, barre %d / %d" % [_barre.etiquette_niveau.text, _barre.value, _barre.max_value]


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
