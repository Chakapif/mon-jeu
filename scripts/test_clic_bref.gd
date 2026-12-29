extends "res://scripts/test_camera_wow.gd"
## Une image qui se fige ne change pas un clic en appui long (appui.gd) ; un vrai
## appui long, lui, reste long.
## Lancer : godot --headless --path . -s res://scripts/test_clic_bref.gd

const Appui := preload("res://scripts/appui.gd")
const FIGE_MS := 700      # plus que toutes les limites (250, 300 et 400 ms)
const TENU_S := 0.7       # un vrai appui long
const LENTE_MS := 200     # une image, à 5 images par seconde

var _recus := {"vide": 0, "gauche": 0}


func _lancer() -> void:
	print("=== Un clic bref reste bref ===")
	root.size = Vector2i(1280, 720)
	await _charger()
	var dialogue: Node = _scene.get_node("Dialogue")
	dialogue.clic_dans_le_vide.connect(func(_ou: Vector2) -> void: _recus["vide"] += 1)
	dialogue.clic_gauche_bref.connect(func(_qui: Node, _ou: Vector2) -> void: _recus["gauche"] += 1)
	await _tester("clic droit dans le vide", DROIT, func() -> Vector2: return MONDE,
		func() -> bool: return _recus["vide"] > 0, func() -> void: _recus["vide"] = 0)
	await _tester("clic gauche", GAUCHE, func() -> Vector2: return MONDE,
		func() -> bool: return _recus["gauche"] > 0, func() -> void: _recus["gauche"] = 0)
	_ennemi.global_position = _joueur.global_position + Vector3(-1.0, 0.0, -1.8)
	_ennemi.subir_degats(100000)
	await _attendre(0.2)
	await _tester("fouiller un corps", DROIT, func() -> Vector2: return root.get_camera_3d().unproject_position(
			_ennemi.global_position + Vector3(0.0, 0.4, 0.0)),
		func() -> bool: return _ennemi.butin.is_empty(),
		func() -> void: _ennemi.butin = {"id": "epee", "rarete": "rare", "quantite": 1})
	await _tester_la_duree()
	print("=== %d échec(s) sur %d contrôles ===" % [_echecs, _controles])
	quit(1 if _echecs > 0 else 0)


# [param ou] : où cliquer ; [param compte] : le clic bref a-t-il servi ?
func _tester(nom: String, bouton: MouseButton, ou: Callable, compte: Callable, remettre: Callable) -> void:
	for cas: Array in [
		["clic normal", _attendre_images.bind(2), true],
		["image figée pendant le clic", _figer.bind(1, FIGE_MS), true],
		["deux images lentes pendant le clic", _figer.bind(2, LENTE_MS), true],
		["vrai appui long", _attendre.bind(TENU_S), false],
		["vrai appui long à 5 images par seconde", _figer.bind(8, LENTE_MS), false],
		["image figée pendant qu'on tourne la vue", _tourner_fige, false],
	]:
		remettre.call()
		var la: Vector2 = ou.call()
		await _bouton(bouton, true, la)
		await cas[1].call()
		await _bouton(bouton, false, la)
		await _attendre_images(2)
		_verifier(compte.call() == cas[2], "%s, %s : %s" % [nom, cas[0], "il compte" if cas[2] else "il ne compte pas"])


func _attendre_images(n: int) -> void:
	for i in n:
		await process_frame


# Des images figées avant que les nœuds du jeu ne passent : le cas le plus dur.
func _figer(images: int, ms: int) -> void:
	for i in images:
		await process_frame
		OS.delay_msec(ms)


# La souris bouge et le bouton est tenu, le tout dans une seule image figée.
func _tourner_fige() -> void:
	var geste := InputEventMouseMotion.new()
	geste.position = root.get_final_transform() * MONDE
	geste.relative = Vector2(40.0, 0.0)
	Input.parse_input_event(geste)
	OS.delay_msec(FIGE_MS)
	await process_frame


# La règle seule, image par image.
func _tester_la_duree() -> void:
	var appui := Appui.new()
	_verifier(not appui.bref(250.0), "un relâchement sans appui n'est pas un clic")
	appui.commencer()
	appui.avancer(5.0)
	_verifier(appui.bref(250.0), "le delta de l'image de l'appui ne compte pas")
	appui.commencer()
	await process_frame
	for i in 14:
		appui.avancer(1.0 / 60.0)
	_verifier(appui.bref(250.0), "14 images à 60 par seconde : bref")
	appui.commencer()
	await process_frame
	for i in 16:
		appui.avancer(1.0 / 60.0)
	_verifier(not appui.bref(250.0) and not appui.bref(250.0), "16 images : long, et l'appui est fini")
	appui.commencer()
	appui.bouger(40.0)
	_verifier(appui.bref(250.0, 6.0), "un clic rapide pendant que la souris glisse reste un clic")
