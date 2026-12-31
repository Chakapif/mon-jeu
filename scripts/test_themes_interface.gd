extends SceneTree
## =============================================================================
## test_themes_interface.gd — Le style de l'interface : options, réglages, lisibilité
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_themes_interface.gd
## La carte de jeu et Jeanzantest doivent garder l'aspect d'origine : ORIGINE l'écrit.
## Les réglages vont dans un fichier à part ; les clics passent par le moteur.

const Cartes := preload("res://scripts/cartes.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const REGLAGES := "user://test_themes_interface.cfg"
const CONTRASTE_MIN := 4.5
## Ciel et noir : les deux fonds extrêmes derrière une boîte translucide.
const FONDS_DU_MONDE := [Color(0.67, 0.83, 0.96), Color.BLACK]
## [type, élément, fond, bord, épaisseur en haut, arrondi], relevés avant ce système.
const ORIGINE := [
	["BarreVie", "fill", "c72929ff", "", 0, 4],
	["BarreMana", "fill", "2e6bd9ff", "", 0, 4],
	["BarreExperience", "fill", "8547b8ff", "", 0, 4],
	["BarreVitesse", "background", "1a1a2eb3", "73d9d9e6", 1, 4],
	["BarreCible", "fill", "c72929ff", "", 0, 0],
	["BarreBoss", "fill", "bf1a1aff", "", 0, 0],
	["FondSuivi", "panel", "00000066", "", 0, 6],
	["FenetrePleine", "panel", "15151aff", "4a4436ff", 1, 4],
	["Annonce", "panel", "14141ae6", "e8c987ff", 1, 6],
	["BandeauConstruction", "panel", "00000099", "", 0, 6],
	["BandeauVue", "panel", "00000099", "", 0, 0],
	["FondChat", "panel", "0d0f14b3", "", 0, 6],
	["Talent", "normal", "292930ff", "4d4d57ff", 1, 4],
	["LigneChoix", "pressed", "3d3522ff", "e8c987ff", 1, -1],
	["LigneMieux", "normal", "", "6fd66fff", -1, -1],
]
const TEXTES_D_ORIGINE := {"Rubrique": "e8c987ff", "Titre": ""}

var _echecs := 0
var _notees: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le style de l'interface ===")
	ThemeInterface.chemin_reglages = REGLAGES
	DirAccess.remove_absolute(REGLAGES)
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _notees.append(ligne))
	_tester_la_liste()
	for carte: String in sans_le_style():
		await _tester_sans_le_systeme(carte)
	await _tester_les_options()
	await _tester_le_choix_garde()
	await _tester_chaque_style()
	await _ouvrir("jeu")
	_verifier_l_origine("carte de jeu, après la carte d'essai")
	DirAccess.remove_absolute(REGLAGES)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_la_liste() -> void:
	print("\n-- La liste --")
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ThemeInterface.CHEMIN))
	var ids: Array = table["themes"].map(func(t: Dictionary) -> String: return t["id"])
	_verifier(ids == ["fer", "bois", "pierre", "sobre"] and table["par_defaut"] == "fer", "quatre styles, le fer d'abord : %s" % [ids])
	for style: Dictionary in table["themes"]:
		var chemins: Array = [style["theme"]] if style.has("theme") else []
		chemins.append_array(style.get("fenetres", {}).values())
		_verifier(style["nom"] != "" and chemins.all(func(c: String) -> bool: return load(c) is Theme),
			"« %s » : %d ressource(s) lue(s)" % [style["nom"], chemins.size()])


# --- Les deux autres cartes ------------------------------------------------------

## Les cartes où ce style est éteint. Le jour où Jeanzantest l'allume (« true » dans
## data/jeanzantest/systemes.json), elle sort de la liste. Sert aussi à test_carte_parchemin.
static func sans_le_style() -> Array:
	var dossiers := {"jeu": "", "jeanzantest": "jeanzantest/"}
	return dossiers.keys().filter(func(carte: String) -> bool:
		var systemes: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://scripts/bdd/data/%ssystemes.json" % dossiers[carte]))
		return not systemes.get(ThemeInterface.SYSTEME, false))


func _tester_sans_le_systeme(carte: String) -> void:
	print("\n-- %s : rien ne change --" % carte)
	await _ouvrir(carte)
	_verifier(not ThemeInterface.actif() and not current_scene.has_node("ThemeInterface"), "le système est éteint")
	_verifier_l_origine(carte)
	var menu: Node = current_scene.get_node("MenuPause")
	var textes: Array = menu._fond.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	_verifier(textes == ["Reprendre", "Signaler un problème", "Changer de carte", "Crédits", "Quitter"], "menu Échap : %s" % [textes])


func _verifier_l_origine(ou: String) -> void:
	var ecarts := []
	var temoin := Control.new()
	root.add_child(temoin)
	for o: Array in ORIGINE:
		var boite := temoin.get_theme_stylebox(o[1], o[0]) as StyleBoxFlat
		if boite == null or (o[2] != "" and boite.bg_color.to_html() != o[2]) \
				or (o[3] != "" and boite.border_color.to_html() != o[3]) \
				or (o[4] >= 0 and boite.border_width_top != o[4]) \
				or (o[5] >= 0 and boite.corner_radius_top_left != o[5]):
			ecarts.append("%s/%s : %s" % [o[0], o[1], boite.bg_color.to_html() if boite != null else "pas une boîte simple"])
	# Un vrai Label de ce type, comme dans le jeu : demandée par son seul nom, une variation
	# sans couleur à elle (« Titre ») répond noir, pas la couleur des Label qu'elle prend.
	var texte := Label.new()
	temoin.add_child(texte)
	for type: String in TEXTES_D_ORIGINE:
		var attendue: String = TEXTES_D_ORIGINE[type]
		if attendue == "":
			attendue = temoin.get_theme_color("font_color", "Label").to_html()
		texte.theme_type_variation = type
		if texte.get_theme_color("font_color").to_html() != attendue:
			ecarts.append("texte %s : %s" % [type, texte.get_theme_color("font_color").to_html()])
	_verifier(temoin.get_theme_default_font() == ThemeDB.fallback_font, "%s : la police d'origine" % ou)
	_verifier(ecarts.is_empty(), "%s : les %d aspects d'origine %s" % [ou, ORIGINE.size() + TEXTES_D_ORIGINE.size(), ecarts])
	temoin.free()


# --- Le menu Échap ---------------------------------------------------------------

func _tester_les_options() -> void:
	print("\n-- Échap > Options --")
	await _ouvrir("essai")
	var habillage: Node = current_scene.get_node("ThemeInterface")
	_verifier(habillage.actuel() == "fer", "première partie : « Fer et parchemin »")
	_verifier(root.find_child("BoutonTheme", true, false) == null, "aucun bouton de style sur l'écran de jeu")
	var menu: Node = current_scene.get_node("MenuPause")
	await _echap()
	_verifier(menu.est_ouvert() and paused, "Échap ouvre le menu")
	await _cliquer(_bouton(menu, "Options"))
	_verifier(menu._options.is_visible_in_tree() and not menu._page.visible, "la page des styles prend la place des boutons")
	_verifier(_enfonces(menu) == ["Fer et parchemin"], "le style en place est enfoncé : %s" % [_enfonces(menu)])
	var fenetre: Control = menu._fond.find_children("*", "PanelContainer", true, false)[0]
	var avant := fenetre.get_theme_stylebox("panel")
	_notees.clear()
	await _cliquer(_bouton(menu, "Pierre et métal"))
	_verifier(habillage.actuel() == "pierre" and _enfonces(menu) == ["Pierre et métal"]
		and fenetre.get_theme_stylebox("panel") != avant, "un clic : tout change tout de suite, jeu en pause")
	_verifier(_notees.any(func(l: String) -> bool: return l.ends_with("[interface] style choisi : pierre")),
		"au journal : %s" % [_notees])
	_notees.clear()
	await _cliquer(_bouton(menu, "Pierre et métal"))
	_verifier(_enfonces(menu) == ["Pierre et métal"] and _notees.is_empty(), "le même encore : il reste, sans ligne de plus")
	await _echap()
	_verifier(menu.est_ouvert() and menu._page.visible and not menu._options.visible, "Échap revient au menu")
	await _cliquer(_bouton(menu, "Options"))
	await _cliquer(_bouton(menu, "Retour"))
	_verifier(menu._page.visible and not menu._options.visible, "« Retour » aussi")
	await _echap()
	_verifier(not menu.est_ouvert() and not paused, "encore Échap : le jeu reprend")


func _enfonces(menu: Node) -> Array:
	return menu._options.get_children().filter(func(n: Node) -> bool: return n is Button and not n is CheckBox and n.button_pressed) \
		.map(func(b: Button) -> String: return b.text)


func _tester_le_choix_garde() -> void:
	print("\n-- Le choix est gardé --")
	var fichier := ConfigFile.new()
	fichier.set_value("son", "volume_musique", 0.3)
	fichier.set_value("interface", "theme", "bois")
	fichier.save(REGLAGES)
	await _ouvrir("essai")
	var habillage: Node = current_scene.get_node("ThemeInterface")
	_verifier(habillage.actuel() == "bois", "relu en ouvrant la carte")
	habillage.choisir("sobre")
	fichier = ConfigFile.new()
	fichier.load(REGLAGES)
	_verifier(fichier.get_value("interface", "theme", "") == "sobre" and fichier.get_value("son", "volume_musique", 0.0) == 0.3,
		"écrit à côté des volumes, qui restent")
	_verifier_l_origine("« Sobre »")
	await _ouvrir("essai")
	_verifier(current_scene.get_node("ThemeInterface").actuel() == "sobre", "gardé à la partie suivante")
	fichier.set_value("interface", "theme", "disparu")
	fichier.save(REGLAGES)
	await _ouvrir("essai")
	_verifier(current_scene.get_node("ThemeInterface").actuel() == "fer", "un style inconnu : celui par défaut")


# --- Chaque style : tout se lit, rien ne dépasse -----------------------------------

func _tester_chaque_style() -> void:
	var habillage: Node = current_scene.get_node("ThemeInterface")
	var hud: Node = current_scene.get_node("Hud")
	root.get_node("Joueur").inventaire.gagner_pieces(1234567)
	for style: Dictionary in habillage.themes:
		var nom: String = style["nom"]
		print("\n-- %s --" % nom)
		habillage.choisir(style["id"])
		await _images(3)
		if style.has("theme"):
			_tester_contrastes(nom, style)
		var defauts: Array[String] = []
		_chercher_debordements(root, defauts)
		_verifier(_pastille_a_cote_du_mot(hud.bouton_talents), "%s : la pastille ne cache pas le mot « Talents »" % nom)
		for panneau: Panel in [hud.panneau_journal, hud.panneau_sac, hud.panneau_profil]:
			hud._ouvrir_panneau(panneau)
			await _images(3)
			_verifier(panneau.visible, "%s : %s ouvert" % [nom, panneau.name])
			_chercher_debordements(panneau, defauts)
			hud._fermer_tous_les_panneaux()
		var menu: Node = current_scene.get_node("MenuPause")
		menu.ouvrir()
		menu.montrer_les_options(true)
		await _images(3)
		_chercher_debordements(menu._fond, defauts)
		menu.fermer()
		_verifier(defauts.is_empty(), "%s : rien ne dépasse %s" % [nom, defauts])


# Le mot est centré dans ce que l'icône laisse à droite.
func _pastille_a_cote_du_mot(bouton: Button) -> bool:
	bouton.pastille.text = "60"  # le plus large
	bouton.pastille.visible = true
	var boite := bouton.get_theme_stylebox("normal")
	var gauche := boite.get_margin(SIDE_LEFT) + bouton.get_theme_constant("icon_max_width") + bouton.get_theme_constant("h_separation")
	var mot := bouton.get_theme_font("font").get_string_size(bouton.text, HORIZONTAL_ALIGNMENT_LEFT, -1, bouton.get_theme_font_size("font_size")).x
	var debut := gauche + (bouton.size.x - boite.get_margin(SIDE_RIGHT) - gauche - mot) / 2.0
	return bouton.pastille.position.x + bouton.pastille.get_combined_minimum_size().x <= debut


func _tester_contrastes(nom: String, style: Dictionary) -> void:
	var temoin := Control.new()
	root.add_child(temoin)
	var faibles := []
	_lire(temoin, faibles, "")
	for chemin: String in style.get("fenetres", {}).values():
		temoin.theme = load(chemin)
		_lire(temoin, faibles, "parchemin, ")
	temoin.free()
	_verifier(faibles.is_empty(), "%s : tout se lit (contraste d'au moins %.1f) %s" % [nom, CONTRASTE_MIN, faibles])


# Ce que verrait un élément placé sous [param temoin] : le texte de chaque type sur son fond.
func _lire(temoin: Control, faibles: Array, ou: String) -> void:
	var couples := [["Label", "Fenetre"], ["Titre", "Fenetre"], ["Rubrique", "Fenetre"], ["Label", "FenetrePleine"],
		["TooltipLabel", "TooltipPanel"]]
	if ou == "":
		couples.append_array([["Label", "PanelContainer"], ["Label", "FondChat"]])
	for couple: Array in couples:
		_contraste(faibles, ou + "%s sur %s" % couple, temoin.get_theme_color("font_color", couple[0]),
			temoin.get_theme_stylebox("panel", couple[1]))
	var etats := {"normal": "font_color", "hover": "font_hover_color", "pressed": "font_pressed_color"}
	for type in ["Button", "BoutonCadre"]:
		for etat: String in etats:
			_contraste(faibles, ou + "%s %s" % [type, etat], temoin.get_theme_color(etats[etat], type), temoin.get_theme_stylebox(etat, type))
	for type in ["BarreVie", "BarreMana", "BarreExperience", "BarreReputation"]:
		for partie in ["fill", "background"]:
			_contraste(faibles, ou + "%s %s" % [type, partie], Color.WHITE, temoin.get_theme_stylebox(partie, type))


func _contraste(faibles: Array, quoi: String, texte: Color, boite: StyleBox) -> void:
	var pire := 21.0
	for monde: Color in FONDS_DU_MONDE:
		var fond := monde.blend(couleur_de(boite))
		var a := _luminance(fond.blend(texte))
		var b := _luminance(fond)
		pire = minf(pire, (maxf(a, b) + 0.05) / (minf(a, b) + 0.05))
	if pire < CONTRASTE_MIN:
		faibles.append("%s = %.1f" % [quoi, pire])


## Le fond d'une boîte ; pour une texture, la moyenne de son centre. Sert à d'autres tests.
static func couleur_de(boite: StyleBox) -> Color:
	if boite is StyleBoxFlat:
		return boite.bg_color
	var image := Image.load_from_file(ProjectSettings.globalize_path((boite as StyleBoxTexture).texture.resource_path))
	var tiers := Vector2i(maxi(image.get_width() / 3, 1), maxi(image.get_height() / 3, 1))
	var centre := image.get_region(Rect2i(tiers, tiers))
	var somme := Color(0, 0, 0, 0)
	for x in tiers.x:
		for y in tiers.y:
			somme += centre.get_pixel(x, y)
	return somme / float(tiers.x * tiers.y)


func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _chercher_debordements(noeud: Node, defauts: Array[String]) -> void:
	var controle := noeud as Control
	if controle is ScrollContainer or (controle != null and not controle.is_visible_in_tree()):
		return
	if controle is Button or controle is Label or controle is Panel or controle is PanelContainer:
		var ecran := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
		if not ecran.encloses(controle.get_global_rect()):
			defauts.append("%s hors de l'écran" % controle.name)
	if controle is Label and controle.autowrap_mode == TextServer.AUTOWRAP_OFF and not controle.clip_text:
		_verifier_la_place(controle, 0.0, defauts)
	elif controle is Button and controle.text != "" and not controle.clip_text:
		var autour: float = controle.get_theme_stylebox("normal").get_minimum_size().x
		_verifier_la_place(controle, autour, defauts)
	for enfant in noeud.get_children():
		_chercher_debordements(enfant, defauts)


func _verifier_la_place(controle: Control, autour: float, defauts: Array[String]) -> void:
	var texte: String = controle.text
	var besoin := autour + controle.get_theme_font("font").get_multiline_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1,
		controle.get_theme_font_size("font_size")).x
	if besoin > controle.size.x + 1.0:
		defauts.append("%s trop étroit « %s » (%d > %d)" % [controle.name, texte.left(30), besoin, controle.size.x])


# --- Outils ------------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if i > 5 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] \
				and current_scene.is_node_ready():
			break
	await _images(5)


func _bouton(menu: Node, texte: String) -> Button:
	for bouton: Button in menu._fond.find_children("*", "Button", true, false):
		if bouton.text == texte:
			return bouton
	return null


func _cliquer(bouton: Button) -> void:
	if bouton == null or not bouton.is_visible_in_tree():
		_verifier(false, "bouton à cliquer absent")
		return
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = bouton.get_global_rect().get_center()
		clic.pressed = enfonce
		root.push_input(clic, true)
		await _images(2)


func _echap() -> void:
	for presse in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_ESCAPE
		touche.keycode = KEY_ESCAPE
		touche.pressed = presse
		root.push_input(touche)
	await _images(3)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
