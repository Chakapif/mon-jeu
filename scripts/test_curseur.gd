extends SceneTree
## Tests headless du pointeur de la souris (curseur.gd) :
##   godot --headless --path . -s res://scripts/test_curseur.gd
## Sans fenêtre, le moteur ne pose aucun curseur : on contrôle les images, la
## taille et la forme choisie. L'aspect se juge à l'écran.

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _souris_en(point: Vector2) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = root.get_final_transform() * point
	mouvement.global_position = mouvement.position
	Input.parse_input_event(mouvement)
	await create_timer(0.3).timeout


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	await _images(2)
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _images(20)
	_verifier(not current_scene.has_node("Curseur"), "carte de jeu : pointeur du système, rien ne change")

	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(30)
	var curseur: Node = current_scene.get_node_or_null("Curseur")
	_verifier(curseur != null, "carte d'essai : le pointeur du jeu est posé")

	for nom in curseur.FORMES:
		var image: Image = curseur.image_de(nom, 51)
		var pointe := Vector2(curseur.reglages[nom]["pointe"][0], curseur.reglages[nom]["pointe"][1]) * 51
		var plein := 0
		for x in 51:
			for y in 51:
				plein += 1 if image.get_pixel(x, y).a > 0.5 else 0
		_verifier(image.get_size() == Vector2i(51, 51) and plein > 51 * 51 / 4,
			"« %s » : image à la bonne taille, bien remplie (%d pixels)" % [nom, plein])
		_verifier(image.get_pixelv(Vector2i(pointe)).a > 0.5, "« %s » : la pointe est sur le dessin" % nom)
	_verifier(curseur.cote_pour(720) == 36 and curseur.cote_pour(1440) == 72 and curseur.cote_pour(300) == 32
		and curseur.cote_pour(9000) == 128, "la taille suit la fenêtre, entre deux bornes")
	root.size = Vector2i(1920, 1080)
	await _images(3)
	_verifier(curseur._cote == 54, "fenêtre agrandie : curseur refait")
	root.size = Vector2i(1280, 720)
	await _images(3)

	# Un squelette devant la caméra, vivant puis mort.
	var joueur: Node3D = current_scene.get_node("Player")
	joueur.get_node("StatsVitales").invincible = true
	var ennemi: Node3D = current_scene.get_node("Ennemis").get_child(0)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var pivot: Node3D = joueur.get_node("CameraPivot")
	var devant := -pivot.global_basis.z
	ennemi.global_position = joueur.global_position + devant * 2.5 + Vector3.RIGHT.rotated(Vector3.UP, pivot.rotation.y)
	await _images(5)
	var camera := root.get_camera_3d()
	var dessus := camera.unproject_position(ennemi.global_position + Vector3(0, 1.0, 0))
	await _souris_en(dessus)
	_verifier(curseur.forme == "ennemi", "sur un squelette : épée (%s, souris en %s)" % [curseur.forme, dessus])
	var debut := Time.get_ticks_usec()
	for i in 100:
		curseur.forme_pour(dessus)
	print("        recherche : %.2f ms, dix fois par seconde" % ((Time.get_ticks_usec() - debut) / 100000.0))
	paused = true
	_verifier(curseur.forme == "normal", "jeu en pause : gantelet")
	paused = false
	await _souris_en(Vector2(640, 4))
	_verifier(curseur.forme == "normal", "ailleurs : gantelet (%s)" % curseur.forme)

	ennemi.process_mode = Node.PROCESS_MODE_INHERIT
	ennemi.subir_degats(1000000)
	await _images(3)
	ennemi.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	var corps := camera.unproject_position(ennemi.global_position + Vector3(0, 0.4, 0))
	await _souris_en(corps)
	_verifier(curseur.forme == "fouille", "sur un corps à fouiller, à portée : main ouverte (%s)" % curseur.forme)
	ennemi.global_position += devant * 12.0
	await _images(3)
	_verifier(curseur.forme_pour(camera.unproject_position(ennemi.global_position + Vector3(0, 0.4, 0))) == "normal",
		"corps trop loin : gantelet, le clic ne le fouillerait pas")

	Catalogue.forcer_systeme("curseur", false)
	reload_current_scene()
	await _images(20)
	_verifier(not current_scene.has_node("Curseur"), "système éteint par F1 : pointeur du système")
	print("%d vérifications, %d échec(s)" % [_nb, _echecs])
	quit(1 if _echecs else 0)
