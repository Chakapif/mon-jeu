extends SceneTree
## =============================================================================
## test_themes.gd — Thèmes d'interface : bouton, réglages, lisibilité, curseurs
## =============================================================================
##   godot --headless --path . -s res://scripts/test_themes.gd
##
## Les clics sont de vrais évènements injectés dans le moteur. Les réglages
## vont dans un fichier à part : ceux du joueur ne sont pas touchés.
## Code de sortie 1 si un test échoue.

const Gestionnaire := preload("res://scripts/gestionnaire_themes.gd")
const REGLAGES := "user://test_themes_reglages.cfg"
const CONTRASTE_MIN := 4.5
## Ciel et noir : les deux fonds extrêmes derrière une boîte translucide.
const FONDS_DU_MONDE := [Color(0.67, 0.83, 0.96), Color.BLACK]

var _scene: Node
var _themes: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des thèmes ===")
	Gestionnaire.chemin_reglages = REGLAGES
	DirAccess.remove_absolute(REGLAGES)
	_tester_table()
	await _tester_bouton()
	await _tester_reglages()
	await _tester_tous_les_themes()
	await _tester_curseurs()
	_scene.free()
	DirAccess.remove_absolute(REGLAGES)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger() -> void:
	if _scene != null:
		_scene.free()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_themes = _scene.get_node("Themes")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	await _attendre(0.5)


func _bouton() -> Button:
	return root.find_child("BoutonTheme", true, false) as Button


func _tester_table() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Gestionnaire.CHEMIN_TABLE))
	var ids := {}
	for entree in table["themes"]:
		ids[entree["id"]] = true
		_verifier(entree["nom"] != "" and load(entree["theme"]) is Theme,
			"ressource chargée : %s" % entree["nom"])
		var police: String = entree.get("police", "")
		_verifier(police == "" or load(police) is Font, "police : %s" % entree["nom"])
		for nom in entree.get("curseurs", {}):
			_verifier(Gestionnaire.FORMES.has(nom)
				and load(entree["curseurs"][nom]["image"]) is Texture2D,
				"curseur %s : %s" % [nom, entree["nom"]])
	_verifier(ids.size() == table["themes"].size() and ids.size() >= 6,
		"%d thèmes, identifiants uniques" % ids.size())
	_verifier(ids.has(table["par_defaut"]), "le thème par défaut existe")


func _tester_bouton() -> void:
	await _charger()
	var nombre: int = _themes.themes.size()
	_verifier(_themes.theme_actuel()["id"] == "bois", "premier lancement : bois et parchemin")
	var mana: int = root.get_node("Joueur").personnage.obtenir_mana()
	await _cliquer(MOUSE_BUTTON_LEFT)
	_verifier(_themes.index == 1, "clic gauche : thème suivant")
	_verifier(_bouton().text == "%s (2 / %d)" % [_themes.theme_actuel()["nom"], nombre],
		"annonce : %s" % _bouton().text)
	_verifier(_bouton().tooltip_text.begins_with("Thème : " + _themes.theme_actuel()["nom"]),
		"info-bulle « Thème : … »")
	await _cliquer(MOUSE_BUTTON_RIGHT)
	_verifier(_themes.index == 0, "clic droit : thème précédent")
	_verifier(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "clic droit : caméra libre")
	await _cliquer(MOUSE_BUTTON_RIGHT)
	_verifier(_themes.index == nombre - 1, "avant le premier : le dernier")
	await _cliquer(MOUSE_BUTTON_LEFT)
	_verifier(_themes.index == 0, "après le dernier : le premier")
	for i in nombre:
		await _cliquer(MOUSE_BUTTON_LEFT)
	_verifier(_themes.index == 0, "un tour complet de clics")
	_verifier(root.get_node("Joueur").personnage.obtenir_mana() == mana, "cliquer n'attaque pas")
	await _attendre(2.3)
	_verifier(_bouton().text == "Thème", "annonce effacée après deux secondes")


func _tester_reglages() -> void:
	var fichier := ConfigFile.new()
	fichier.set_value("son", "volume_musique", 0.3)
	fichier.set_value("son", "muet", true)
	fichier.set_value("interface", "theme", "glace")
	fichier.save(REGLAGES)
	await _charger()
	_verifier(_themes.theme_actuel()["id"] == "glace", "choix relu au lancement suivant")
	await _cliquer(MOUSE_BUTTON_LEFT)
	var choisi: String = _themes.theme_actuel()["id"]
	fichier = ConfigFile.new()
	fichier.load(REGLAGES)
	_verifier(fichier.get_value("interface", "theme", "") == choisi, "choix enregistré")
	_verifier(fichier.get_value("son", "volume_musique", 0.0) == 0.3
		and fichier.get_value("son", "muet", false) == true, "réglages des sons conservés")
	await _charger()
	_verifier(_themes.theme_actuel()["id"] == choisi, "choix gardé d'une partie à l'autre")

	fichier.set_value("interface", "theme", "disparu")
	fichier.save(REGLAGES)
	await _charger()
	_verifier(_themes.theme_actuel()["id"] == "bois", "thème inconnu : thème par défaut")


## --- Chaque thème : contraste, débordements, panneaux ----------------------

func _tester_tous_les_themes() -> void:
	await _charger()
	for i in _themes.themes.size():
		_themes.choisir(i)
		var nom: String = _themes.theme_actuel()["nom"]
		await _images(3)
		_tester_contrastes(nom, load(_themes.theme_actuel()["theme"]))
		var hud := _scene.get_node("Hud")
		_verifier(hud.get_node("Racine").theme == load(_themes.theme_actuel()["theme"]),
			"%s : posé à la racine de l'interface" % nom)
		var defauts: Array[String] = []
		for panneau in [null, hud.panneau_journal, hud.panneau_sac, hud.panneau_profil]:
			if panneau != null:
				hud._ouvrir_panneau(panneau)
				await _images(3)
				if not panneau.visible:
					defauts.append("%s fermé" % panneau.name)
			_chercher_debordements(root, defauts)
			hud._fermer_tous_les_panneaux()
		for nom_scene in ["Carte", "Dialogue"]:
			var couche := _scene.get_node_or_null(nom_scene)
			if couche != null:
				couche.get_node("Panneau").visible = true
				await _images(3)
				_chercher_debordements(root, defauts)
				couche.get_node("Panneau").visible = false
		_verifier(defauts.is_empty(), "%s : rien ne déborde %s" % [nom, defauts])


func _tester_contrastes(nom: String, theme: Theme) -> void:
	var texte := theme.get_color("font_color", "Label")
	for type in ["Panel", "PanelContainer", "TooltipPanel"]:
		var couleur := theme.get_color("font_color", "TooltipLabel") if type == "TooltipPanel" else texte
		_contraste(nom, "texte sur " + type, couleur, theme.get_stylebox("panel", type))
	var etats := {"normal": "font_color", "hover": "font_hover_color",
		"pressed": "font_pressed_color", "disabled": "font_disabled_color"}
	for etat in etats:
		var boite := theme.get_stylebox(etat, "Button")
		_contraste(nom, "bouton " + etat, theme.get_color(etats[etat], "Button"), boite)
		_contraste(nom, "case " + etat, theme.get_color("font_color", "TexteBouton"), boite)
	for type in ["BarreVie", "BarreMana", "BarreExperience"]:
		for partie in ["fill", "background"]:
			_contraste(nom, "%s %s" % [type, partie], Color.WHITE, theme.get_stylebox(partie, type))
	var vie := _couleur_de(theme.get_stylebox("fill", "BarreVie"))
	var mana := _couleur_de(theme.get_stylebox("fill", "BarreMana"))
	_verifier(vie.r > vie.b * 2.0 and vie.r > vie.g * 2.0, "%s : la vie reste rouge" % nom)
	_verifier(mana.b > mana.r * 2.0 and mana.b > mana.g * 1.5, "%s : la mana reste bleue" % nom)


func _contraste(nom: String, quoi: String, texte: Color, boite: StyleBox) -> void:
	var pire := 21.0
	for monde in FONDS_DU_MONDE:
		var fond: Color = monde.blend(_couleur_de(boite))
		var a := _luminance(fond.blend(texte))
		var b := _luminance(fond)
		pire = minf(pire, (maxf(a, b) + 0.05) / (minf(a, b) + 0.05))
	_verifier(pire >= CONTRASTE_MIN, "%s : contraste %s = %.1f" % [nom, quoi, pire])


## Couleur du fond d'une boîte ; pour une texture, la moyenne de son centre.
func _couleur_de(boite: StyleBox) -> Color:
	if boite is StyleBoxFlat:
		return boite.bg_color
	var texture := boite as StyleBoxTexture
	var image := texture.texture.get_image()
	if image.is_compressed():
		image.decompress()
	var zone := Rect2i(image.get_width() / 3, image.get_height() / 3,
		maxi(image.get_width() / 3, 1), maxi(image.get_height() / 3, 1))
	var somme := Color(0, 0, 0, 0)
	for x in range(zone.position.x, zone.end.x):
		for y in range(zone.position.y, zone.end.y):
			somme += image.get_pixel(x, y)
	return somme / float(zone.get_area()) * texture.modulate_color


func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _chercher_debordements(noeud: Node, defauts: Array[String]) -> void:
	var controle := noeud as Control
	if controle != null and controle.is_visible_in_tree():
		var ecran := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
		if (controle is Button or controle is Label or controle is Panel
				or controle is PanelContainer) and not ecran.encloses(controle.get_global_rect()):
			defauts.append("%s hors de l'écran" % controle.name)
		if controle is Label:
			_verifier_etiquette(controle, defauts)
		if controle is Button or controle is Label:
			var panneau := _panneau_parent(controle)
			if panneau != null and not panneau.get_global_rect().grow(1.0) \
					.encloses(controle.get_global_rect()):
				defauts.append("%s sort de %s" % [controle.name, panneau.name])
		var bouton := controle as Button
		if bouton != null and bouton.text != "":
			var besoin := bouton.get_theme_font("font").get_string_size(bouton.text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, bouton.get_theme_font_size("font_size")).x
			if bouton.icon != null:
				besoin += bouton.get_theme_constant("icon_max_width")
			besoin += bouton.get_theme_stylebox("normal").get_minimum_size().x
			if besoin > bouton.size.x + 1.0:
				defauts.append("texte de %s (%d > %d)" % [bouton.name, besoin, bouton.size.x])
	for enfant in noeud.get_children():
		_chercher_debordements(enfant, defauts)


func _verifier_etiquette(etiquette: Label, defauts: Array[String]) -> void:
	if etiquette.autowrap_mode != TextServer.AUTOWRAP_OFF:
		if etiquette.get_visible_line_count() < etiquette.get_line_count():
			defauts.append("%s : lignes coupées « %s »" % [etiquette.name, etiquette.text])
		return
	var besoin := etiquette.get_theme_font("font").get_string_size(etiquette.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, etiquette.get_theme_font_size("font_size")).x
	if not etiquette.text.contains("\n") and besoin > etiquette.size.x + 1.0:
		defauts.append("%s trop étroit « %s »" % [etiquette.name, etiquette.text])


func _panneau_parent(noeud: Node) -> Control:
	var parent := noeud.get_parent()
	while parent != null:
		if parent is Panel or parent is PanelContainer:
			return parent
		parent = parent.get_parent()
	return null


## --- Curseurs ---------------------------------------------------------------

func _tester_curseurs() -> void:
	await _charger()
	var camera := root.get_camera_3d()
	var joueur := _scene.get_node("Player") as Node3D
	var ennemi := _scene.get_node("Ennemis").get_child(0) as Node3D
	var cibles := {ennemi: Input.CURSOR_CROSS}
	var amis := get_nodes_in_group("pnj_amicaux")
	if not amis.is_empty():
		cibles[amis[0]] = Input.CURSOR_HELP
	var i := 0
	for cible in cibles:
		cible.set_physics_process(false)
		cible.global_position = joueur.global_position + Vector3(2.0 - 4.0 * i, 0.0, -5.0)
		i += 1
		await _images(5)
		var point := camera.unproject_position(cible.global_position + Vector3.UP)
		_verifier(_themes.forme_sous(point) == cibles[cible], "curseur sur %s" % cible.name)
	_verifier(_themes.forme_sous(Vector2(root.get_visible_rect().size.x / 2.0, 5.0))
		== Input.CURSOR_ARROW, "curseur normal sur le ciel")
	_verifier(_bouton().mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND,
		"main sur les boutons")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _images(3)
	_verifier(_themes.forme_monde == Input.CURSOR_ARROW, "rien quand la caméra tient la souris")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## --- Outils -----------------------------------------------------------------

func _cliquer(bouton_souris: MouseButton) -> void:
	var ou := _bouton().get_global_rect().get_center()
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton_souris
		clic.pressed = appuye
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic, true)
		await _images(2)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _attendre(secondes: float) -> void:
	await create_timer(secondes).timeout


func _verifier(ok: bool, texte: String) -> void:
	if not ok:
		_echecs += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
