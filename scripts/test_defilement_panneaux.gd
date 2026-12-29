extends SceneTree
## =============================================================================
## test_defilement_panneaux.gd — Molette et clics sur l'interface, journal plein (issue 76)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_defilement_panneaux.gd

var _echecs := 0


class Espion extends Node:
	var recus := 0

	func _unhandled_input(evenement: InputEvent) -> void:
		var clic := evenement as InputEventMouseButton
		if clic != null and clic.pressed and clic.button_index == MOUSE_BUTTON_LEFT:
			recus += 1


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du défilement des panneaux ===")
	var joueur: Node = root.get_node("Joueur")
	for i in 24:
		joueur.inventaire.ajouter(Catalogue.lister_objets()[i % Catalogue.lister_objets().size()].id)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	for e in scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	await _images()
	var hud: CanvasLayer = scene.get_node("Hud")
	var bras: SpringArm3D = scene.find_child("SpringArm3D", true, false)

	# Le sac : ses 24 cases tiennent toutes dans le cadre.
	hud.bouton_sac.pressed.emit()
	await _images()
	var cadre_sac: Rect2 = hud.panneau_sac.get_global_rect()
	_verifier(hud.grille_objets.get_child_count() == 24
		and cadre_sac.encloses(hud.grille_objets.get_global_rect()),
		"sac : %d cases dans le cadre" % hud.grille_objets.get_child_count())
	await _molette_sans_zoom("sac", hud.panneau_sac, bras)
	hud.bouton_sac.pressed.emit()

	# Le journal déborde : il défile (les quêtes viennent du catalogue, on
	# ajoute des lignes pour le remplir).
	hud.bouton_journal.pressed.emit()
	await _images()
	for i in 30:
		hud._ligne_journal("ligne %d" % i)
	await _images()
	var cadre: Rect2 = hud.panneau_journal.get_global_rect()
	var zone := hud.liste_quetes.get_parent() as ScrollContainer
	_verifier(zone != null and cadre.encloses(zone.get_global_rect()), "journal plein : dans le cadre")
	if zone != null:
		zone.scroll_vertical = 100000
		await _images()
		var dernier: Control = hud.liste_quetes.get_child(hud.liste_quetes.get_child_count() - 1)
		_verifier(zone.scroll_vertical > 0
			and zone.get_global_rect().grow(1.0).encloses(dernier.get_global_rect()),
			"journal : la dernière ligne s'atteint en défilant (%d px)" % zone.scroll_vertical)
		zone.scroll_vertical = 0
	await _molette_sans_zoom("journal", hud.panneau_journal, bras)
	hud.bouton_journal.pressed.emit()

	hud.bouton_profil.pressed.emit()
	await _molette_sans_zoom("profil", hud.panneau_profil, bras)
	hud.bouton_profil.pressed.emit()

	var boutique: CanvasLayer = scene.get_node("Boutique")
	var marchand: Node3D = get_nodes_in_group("pnj").filter(
		func(n): return n.get("id_pnj") == "pnj_marchand")[0]
	scene.get_node("Player").global_position = marchand.global_position + Vector3(1.5, 0, 0)
	for i in 10:
		await physics_frame
	boutique.ouvrir(marchand)
	await _images()
	_verifier(boutique.est_ouvert(), "boutique ouverte")
	await _molette_sans_zoom("boutique", boutique.panneau, bras)
	boutique.fermer()
	await _images()

	# Panneau fermé, la molette zoome toujours (le test ci-dessus n'est pas vide).
	var avant_zoom := bras.spring_length
	await _cliquer(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP)
	await _images()
	_verifier(not is_equal_approx(bras.spring_length, avant_zoom),
		"sans panneau, la molette zoome (%.2f -> %.2f)" % [avant_zoom, bras.spring_length])

	# Un clic entre deux cases ne doit pas traverser vers le monde (caméra,
	# ciblage) : l'espion ne voit que ce que l'interface n'a pas pris.
	var espion := Espion.new()
	root.add_child(espion)
	for paire in [[hud.emplacements_sorts[0], hud.emplacements_sorts[1]], [hud.bouton_journal, hud.bouton_sac]]:
		var gauche: Rect2 = paire[0].get_global_rect()
		var droite: Rect2 = paire[1].get_global_rect()
		var entre := Vector2((gauche.end.x + droite.position.x) / 2.0, gauche.get_center().y)
		espion.recus = 0
		await _cliquer(entre, MOUSE_BUTTON_LEFT)
		await _images()
		_verifier(espion.recus == 0, "clic entre %s et %s : retenu" % [paire[0].name, paire[1].name])
	espion.recus = 0
	await _cliquer(Vector2(640, 300), MOUSE_BUTTON_LEFT)
	await _images()
	_verifier(espion.recus == 1, "clic dans le monde : il passe toujours")
	espion.free()

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Au centre et sur le haut du panneau, jusqu'en butée dans les deux sens.
func _molette_sans_zoom(nom: String, panneau: Control, bras: SpringArm3D) -> void:
	await _images()
	var cadre := panneau.get_global_rect()
	var avant := bras.spring_length
	for point in [cadre.get_center(), Vector2(cadre.get_center().x, cadre.position.y + 20)]:
		for i in 3:
			await _cliquer(point, MOUSE_BUTTON_WHEEL_UP)
		await _images()
		_verifier(is_equal_approx(bras.spring_length, avant),
			"%s : molette vers le haut, zoom inchangé (%.2f -> %.2f)" % [nom, avant, bras.spring_length])
		for i in 30:
			await _cliquer(point, MOUSE_BUTTON_WHEEL_DOWN)
		await _images()
		_verifier(is_equal_approx(bras.spring_length, avant),
			"%s : molette vers le bas, zoom inchangé (%.2f -> %.2f)" % [nom, avant, bras.spring_length])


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
