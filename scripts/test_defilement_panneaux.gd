extends SceneTree
## =============================================================================
## test_defilement_panneaux.gd — Sac et journal pleins, molette, clics (issue 76)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_defilement_panneaux.gd

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du défilement des panneaux ===")
	var joueur: Node = root.get_node("Joueur")
	var p: Personnage = joueur.personnage
	for objet in Catalogue.lister_objets().slice(0, 60):
		joueur.inventaire.ajouter(objet.id)
	for i in 30:
		joueur.quetes.enregistrer_quete("quete_%02d" % i)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	for e in scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	await _images()
	var hud: CanvasLayer = scene.get_node("Hud")
	var bras: SpringArm3D = scene.find_child("SpringArm3D", true, false)

	for essai in [[hud.bouton_sac, hud.panneau_sac, hud.grille_objets],
			[hud.bouton_journal, hud.panneau_journal, hud.liste_quetes]]:
		essai[0].pressed.emit()
		await _images()
		var panneau: Panel = essai[1]
		var contenu: Control = essai[2]
		var cadre := panneau.get_global_rect()
		var titre: Control = panneau.get_node("Marge/Contenu/Titre")
		var zone := contenu.get_parent() as ScrollContainer
		_verifier(cadre.encloses(titre.get_global_rect()) and zone != null
			and cadre.encloses(zone.get_global_rect()),
			"%s plein : titre et contenu dans le cadre %s (contenu haut de %d)" % [
			panneau.name, cadre, contenu.size.y])
		if zone != null:
			zone.scroll_vertical = 100000
			await _images()
			var dernier: Control = contenu.get_child(contenu.get_child_count() - 1)
			_verifier(zone.scroll_vertical > 0
				and zone.get_global_rect().grow(1.0).encloses(dernier.get_global_rect()),
				"%s : le dernier élément s'atteint en défilant (%d px)" % [panneau.name, zone.scroll_vertical])
			zone.scroll_vertical = 0
		await _images()
		var avant := bras.spring_length
		# Sur le contenu et sur le titre, en butée haute puis basse.
		for point in [cadre.get_center(), titre.get_global_rect().get_center()]:
			for i in 3:
				await _cliquer(point, MOUSE_BUTTON_WHEEL_UP)
			await _images()
			_verifier(is_equal_approx(bras.spring_length, avant),
				"%s : molette vers le haut, zoom inchangé (%.2f -> %.2f)" % [
				panneau.name, avant, bras.spring_length])
			for i in 30:
				await _cliquer(point, MOUSE_BUTTON_WHEEL_DOWN)
			await _images()
			_verifier(is_equal_approx(bras.spring_length, avant),
				"%s : molette vers le bas, zoom inchangé (%.2f -> %.2f)" % [
				panneau.name, avant, bras.spring_length])
		essai[0].pressed.emit()
		await _images()

	# Panneau fermé, la molette zoome toujours (le test ci-dessus n'est pas vide).
	var avant_zoom := bras.spring_length
	await _cliquer(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP)
	await _images()
	_verifier(not is_equal_approx(bras.spring_length, avant_zoom),
		"sans panneau, la molette zoome (%.2f -> %.2f)" % [avant_zoom, bras.spring_length])

	for paire in [[hud.emplacements_sorts[0], hud.emplacements_sorts[1]], [hud.bouton_journal, hud.bouton_sac]]:
		var gauche: Rect2 = paire[0].get_global_rect()
		var droite: Rect2 = paire[1].get_global_rect()
		var entre := Vector2((gauche.end.x + droite.position.x) / 2.0, gauche.get_center().y)
		for i in 90:
			await physics_frame
		var mana := p.obtenir_mana()
		await _cliquer(entre, MOUSE_BUTTON_LEFT)
		for i in 10:
			await physics_frame
		_verifier(p.obtenir_mana() == mana,
			"clic entre %s et %s : mana %d -> %d" % [paire[0].name, paire[1].name, mana, p.obtenir_mana()])
	for i in 90:
		await physics_frame
	var mana_libre := p.obtenir_mana()
	await _cliquer(Vector2(640, 300), MOUSE_BUTTON_LEFT)
	await _images()
	_verifier(p.obtenir_mana() < mana_libre, "clic dans le monde : attaque toujours")

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images() -> void:
	for i in 3:
		await process_frame


func _cliquer(position: Vector2, bouton: MouseButton) -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.pressed = appuye
		clic.position = root.get_final_transform() * position
		Input.parse_input_event(clic)
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
