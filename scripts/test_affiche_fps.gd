extends SceneTree
## =============================================================================
## test_affiche_fps.gd — Les images par seconde et la pire image, au-dessus de la minimap
## =============================================================================
##   godot --headless --path . -s res://scripts/test_affiche_fps.gd

const Cartes := preload("res://scripts/cartes.gd")
const Reglages := preload("res://scripts/reglages_image.gd")
const FICHIER := "user://essai_affiche_fps.cfg"
const FENETRES := [Vector2i(1280, 720), Vector2i(1920, 1017), Vector2i(2560, 1440)]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n := 4) -> void:
	for i in n:
		await process_frame


func _secondes(duree: float) -> void:
	await create_timer(duree, true, false, true).timeout


func _ouvrir(carte: String) -> Control:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(10)
	return get_first_node_in_group("affiche_fps")


func _zone() -> Control:
	return current_scene.get_node("Minimap/ZoneMinimap")


func _lancer() -> void:
	DirAccess.remove_absolute(FICHIER)
	Reglages.chemin_reglages = FICHIER
	for carte: String in ["jeu", "jeanzantest"]:
		_verifier(await _ouvrir(carte) == null and _zone().offset_top == 16.0, "%s : rien, la minimap n'a pas bougé" % Cartes.CARTES[carte]["nom"])
	var fps := await _ouvrir("essai")
	_verifier(fps != null and fps.visible and fps.nombre.text.ends_with(" FPS") and fps.pire.text.begins_with("pire "), "carte d'essai : allumé au départ")
	if fps == null:
		quit(1)
		return
	for taille: Vector2i in FENETRES:
		root.size = taille
		await _images()
		var ici := fps.get_global_rect()
		var minimap: Rect2 = _zone().get_node("Cadre").get_global_rect()
		var genes: Array = []
		for c: Control in current_scene.find_children("*", "Control", true, false):
			if fps.is_ancestor_of(c) or not c.is_visible_in_tree() or not (c is Panel or c is PanelContainer or c is BaseButton or c is ProgressBar or c is Label and c.text != ""):
				continue
			if c.get_global_rect().intersects(ici) or not _zone().is_ancestor_of(c) and c.get_global_rect().intersects(_zone().get_global_rect()):
				genes.append(c.get_path())
		_verifier(ici.end.y <= minimap.position.y and absf(ici.end.x - minimap.end.x) < 1.0 and ici.position.x >= minimap.position.x
			and root.get_visible_rect().encloses(ici) and genes.is_empty(), "%s : juste au-dessus de la minimap, rien n'est couvert %s" % [taille, genes])
	var places := {}
	for texte: Array in [["7 FPS", "pire 8 ms"], ["60 FPS", "pire 17 ms"], ["999 FPS", "pire 2345 ms"]]:
		fps.nombre.text = texte[0]
		fps.pire.text = texte[1]
		await _images(1)
		places[[fps.nombre.get_global_rect(), fps.pire.get_global_rect()]] = true
		_verifier([fps.nombre, fps.pire].all(func(l: Label) -> bool: return l.get_theme_font("font").get_string_size(
			l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x <= l.size.x), "« %s » et « %s » tiennent en entier" % texte)
	_verifier(places.size() == 1 and not fps.nombre.get_global_rect().intersects(fps.pire.get_global_rect()), "la même place, quels que soient les nombres")

	await _secondes(1.6)
	OS.delay_msec(1500)  # bien plus qu'un à-coup de la machine qui teste
	await _images(2)
	await _secondes(0.6)
	var lue: int = fps.pire.text.to_int()
	_verifier(lue >= 1500, "une image de 1500 ms se lit : « %s »" % fps.pire.text)
	await _secondes(1.6)
	_verifier(fps.pire.text.to_int() < 1000, "et s'oublie après une seconde : « %s »" % fps.pire.text)
	var ecrits := 0
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < 2000:
		fps.nombre.text = "témoin"
		await process_frame
		ecrits += int(fps.nombre.text != "témoin")
	_verifier(ecrits >= 2 and ecrits <= 4, "écrit %d fois en deux secondes" % ecrits)

	var menu: Node = current_scene.get_node("MenuPause")
	menu.ouvrir()
	menu.montrer_les_options(true)
	var cases := get_nodes_in_group("cases_affiche_fps")
	var du_menu := cases.filter(func(c: Node) -> bool: return menu.is_ancestor_of(c))
	_verifier(cases.size() == 2 and du_menu.size() == 1, "une case dans Échap > Options, une dans F1")
	du_menu[0].button_pressed = false
	await _images()
	_verifier(not fps.visible and not fps.is_processing() and _zone().offset_top == 16.0 and cases.all(func(c: CheckBox) -> bool: return not c.button_pressed),
		"décoché, jeu en pause : le texte part, la minimap remonte, les deux cases le disent")
	menu.fermer()
	fps = await _ouvrir("essai")
	_verifier(fps != null and not fps.visible and _zone().offset_top == 16.0, "carte rouverte : le choix est gardé")
	fps.montrer(true)
	_verifier(fps.visible and fps.is_processing() and _zone().offset_top > 16.0, "et il se rallume")
	DirAccess.remove_absolute(FICHIER)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
