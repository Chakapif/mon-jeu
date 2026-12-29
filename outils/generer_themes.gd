extends SceneTree
## =============================================================================
## generer_themes.gd — Écrit les thèmes de l'interface (assets/interface/themes/)
## =============================================================================
##   godot --headless --path . -s res://outils/generer_themes.gd
## Trois habillages, et deux « clairs » pour les fenêtres qu'on lit sur du parchemin :
##   fer (+ fer_parchemin), pierre, bois (+ bois_parchemin).
## Un .tres se retouche aussi à la main dans l'éditeur : ce script n'est là que pour les
## refaire tous d'un coup. Les textures de « fer » viennent d'outils/textures_fer.py.
##
## Chaque aspect porte un nom (Fenetre, Titre, LigneObjet, BarreVie…) : une variation de
## type, que les scripts et les scènes demandent par theme_type_variation. Leur aspect
## d'origine, celui de la carte de jeu, est dans commun.tres.

const DOSSIER := "res://assets/interface/themes/"
const POLICE_TEXTE := "res://assets/polices/alegreya/Alegreya[wght].ttf"
const POLICE_TITRE := "res://assets/polices/cinzel/Cinzel[wght].ttf"
const RIEN := Color(0, 0, 0, 0)
const ENCRE := Color("2a1c10")
const MARGE_DES_BULLES := 34.0  # comme dans boutique_onglets.gd
const ETATS := ["normal", "hover", "pressed", "hover_pressed", "disabled"]
const VIE := Color(0.72, 0.12, 0.12)
const MANA := Color(0.14, 0.36, 0.78)
const EXPERIENCE := Color(0.48, 0.24, 0.68)
const REPUTATION := Color(0.08, 0.42, 0.38)
const VITESSE := Color(0.45, 0.85, 0.85)
## « fenetre » et « bouton » : [fond, bord, épaisseur, arrondi].
const PLATS := {
	"pierre": {"fenetre": [Color("3d424a"), Color("9aa3ad"), 5, 2], "bouton": [Color("2b2f36"), Color("7d8792"), 3, 2],
		"texte": Color("eef1f5"), "titre": Color("ffffff"), "rubrique": Color("e8c987")},
	"bois": {"fenetre": [Color("4a2f1a"), Color("8a5c33"), 5, 8], "bouton": [Color("6b4423"), Color("c99a5b"), 3, 8],
		"texte": Color("fff1d6"), "titre": Color("fff1d6"), "rubrique": Color("ffd98f")},
}

var _echecs := 0


func _initialize() -> void:
	_ecrire("fer", _fer())
	_ecrire("fer_parchemin", _clair(_deborder(_texture("parchemin", 40, 4)), _police(POLICE_TITRE, 650, 1)))
	for nom: String in PLATS:
		_ecrire(nom, _plat(PLATS[nom]))
	_ecrire("bois_parchemin", _clair(_deborder(_boite([Color("e9d6a8"), Color("6b4423"), 6, 8], 4)), null))
	quit(1 if _echecs > 0 else 0)


func _ecrire(nom: String, theme: Theme) -> void:
	var erreur := ResourceSaver.save(theme, DOSSIER + nom + ".tres")
	_echecs += int(erreur != OK)
	print("%s : %s" % [nom, error_string(erreur)])


# --- Fer et parchemin : des textures --------------------------------------------

func _fer() -> Theme:
	var bouton := {}
	for etat: String in ETATS:
		bouton[etat] = _texture("bouton_" + ("pressed" if etat == "hover_pressed" else etat), 8, 5)
		bouton[etat].content_margin_left = 8.0
		bouton[etat].content_margin_right = 8.0
	var barres := {"fond": _texture("barre_fond", 4, 0)}
	for nom in ["vie", "mana", "experience", "reputation", "vitesse"]:
		var plein := _texture("barre_" + nom, 4, 0)
		plein.set_expand_margin_all(-3.0)  # à l'intérieur du cadre de fer
		plein.content_margin_left = 4.0
		plein.content_margin_right = 4.0
		barres[nom] = plein
	var ligne := [Color(0.0, 0.0, 0.0, 0.28), Color("5a5448"), 0, 1]
	var theme := _composer({
		"fenetre": _deborder(_texture("fenetre", 36, 4)), "cadre": _texture("cadre", 14, 6), "bulle": _texture("cadre", 14, 11),
		"carte": _texture("cadre", 14, 6), "case": _texture("case", 6, 0), "bouton": bouton, "barres": barres,
		"bandeau": _boite([Color(0.05, 0.04, 0.035, 0.62), Color("5a5650"), 0, 1], 8), "ligne": ligne,
		"survol": Color(0.72, 0.6, 0.38, 0.22), "choisi": [Color("4a3a1e"), Color("c9a45c"), 1, 1],
		"talents": {"Talent": ["normal", "hover"], "TalentLibre": ["vert", "vert_hover"], "TalentPris": ["or", "or_hover"]},
		"texte": Color("dcd3c0"), "titre": Color("eadfc6"), "rubrique": Color("d9b877"),
	})
	theme.default_font = _police(POLICE_TEXTE, 600)
	theme.default_font_size = 17
	theme.set_font("font", "Titre", _police(POLICE_TITRE, 650, 1))
	theme.set_constant("bord", "BarreVie", 3)
	theme.set_constant("pale", "Talent", 65)  # le fer est sombre : plus pâles, on ne les lit plus
	return theme


func _police(chemin: String, graisse: int, espace := 0) -> FontVariation:
	var police := FontVariation.new()
	police.base_font = load(chemin)
	police.variation_opentype = {_etiquette("wght"): graisse}
	police.opentype_features = {_etiquette("lnum"): 1}  # des chiffres tous de la même hauteur
	police.spacing_glyph = espace
	return police


func _etiquette(nom: String) -> int:
	return TextServerManager.get_primary_interface().name_to_tag(nom)


# [param coupe] : la bordure de l'image, MARGES dans textures_fer.py.
func _texture(nom: String, coupe: int, dedans: int) -> StyleBoxTexture:
	var boite := StyleBoxTexture.new()
	boite.texture = load(DOSSIER + "fer/" + nom + ".png")
	boite.set_texture_margin_all(coupe)
	boite.set_content_margin_all(dedans)
	boite.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	boite.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return boite


# --- Pierre, bois : des boîtes dessinées par Godot --------------------------------

func _plat(p: Dictionary) -> Theme:
	var fond: Array = p["bouton"]
	var bord: Color = fond[1]
	var bouton := {
		"normal": _boite(fond, 4),
		"hover": _boite([fond[0].lightened(0.08), bord.lightened(0.35), fond[2], fond[3]], 4),
		"pressed": _boite([fond[0].darkened(0.3), bord, fond[2], fond[3]], 4),
		"hover_pressed": _boite([fond[0].darkened(0.3), bord.lightened(0.35), fond[2], fond[3]], 4),
		"disabled": _boite([fond[0].lerp(Color(0.3, 0.3, 0.3), 0.35), bord.darkened(0.35), fond[2], fond[3]], 4),
	}
	var arrondi: int = mini(p["fenetre"][3], 6)
	var barres := {"fond": _boite([Color(0.12, 0.1, 0.12, 0.85), p["fenetre"][1], 2, arrondi], 0)}
	var couleurs := {"vie": VIE, "mana": MANA, "experience": EXPERIENCE, "reputation": REPUTATION, "vitesse": VITESSE}
	for nom: String in couleurs:
		barres[nom] = _boite([couleurs[nom], p["fenetre"][1], 2, arrondi], 0)
	var talents := {}
	for sorte: Array in [["Talent", bord.darkened(0.2)], ["TalentLibre", Color("7fd46b")], ["TalentPris", Color("ffd75e")]]:
		talents[sorte[0]] = [_boite([fond[0], sorte[1], 2, 4], 0), _boite([fond[0].lightened(0.1), sorte[1], 2, 4], 0)]
	return _composer({
		"fenetre": _deborder(_boite(p["fenetre"], 4)), "cadre": _boite(p["fenetre"], 6), "bulle": _boite(fond, 9),
		"carte": _boite(p["fenetre"], 6), "case": _boite([fond[0].darkened(0.15), RIEN, 0, 0], 0),
		"bouton": bouton, "barres": barres, "bandeau": _boite([Color(0.0, 0.0, 0.0, 0.55), RIEN, 0, 5], 8),
		"ligne": [fond[0].darkened(0.1), bord.darkened(0.4), 0, 3], "survol": fond[0].lightened(0.14),
		"choisi": [fond[0].lightened(0.2), bord.lightened(0.35), 2, 3], "talents": talents,
		"texte": p["texte"], "titre": p["titre"], "rubrique": p["rubrique"],
	})


func _boite(d: Array, marge: int) -> StyleBoxFlat:
	var boite := StyleBoxFlat.new()
	boite.bg_color = d[0]
	boite.border_color = d[1]
	boite.set_border_width_all(d[2])
	boite.set_corner_radius_all(d[3])
	boite.set_content_margin_all(marge)
	return boite


# --- Commun : quel aspect va à quel type -------------------------------------------

func _composer(p: Dictionary) -> Theme:
	var theme := Theme.new()
	for type in ["Panel", "Fenetre"]:
		theme.set_stylebox("panel", type, p["fenetre"])
	var pleine: StyleBox = p["fenetre"].duplicate()  # la boutique tient au pixel près
	pleine.set_content_margin_all(2)
	theme.set_stylebox("panel", "FenetrePleine", pleine)
	var menu: StyleBox = p["fenetre"].duplicate()  # ses boutons vont jusqu'au bord
	menu.set_content_margin_all(14)
	theme.set_stylebox("panel", "FenetreMenu", menu)
	for type in ["PanelContainer", "Annonce"]:
		theme.set_stylebox("panel", type, p["cadre"])
	theme.set_stylebox("panel", "CadreCarte", p["carte"])
	# Le message sous le cadre de la cible doit finir avant la barre du boss (barre_boss.gd).
	theme.set_constant("separation", "PileCible", 0)
	theme.set_stylebox("panel", "CaseObjet", p["case"])
	theme.set_color("fond", "CaseObjet", RIEN)
	theme.set_color("bord_vide", "CaseObjet", RIEN)
	for type in ["FondSuivi", "FondChat", "BandeauConstruction", "BandeauVue"]:
		theme.set_stylebox("panel", type, p["bandeau"])
	_boutons(theme, p)
	_lignes(theme, p)
	var barres: Dictionary = p["barres"]
	for barre: Array in [["ProgressBar", "experience"], ["BarreVie", "vie"], ["BarreMana", "mana"], ["BarreVitesse", "vitesse"],
			["BarreExperience", "experience"], ["BarreReputation", "reputation"], ["BarreCible", "vie"], ["BarreBoss", "vie"]]:
		theme.set_stylebox("background", barre[0], barres["fond"])
		theme.set_stylebox("fill", barre[0], barres[barre[1]])
	_textes(theme, p)
	_petites_pieces(theme, p)
	return theme


func _boutons(theme: Theme, p: Dictionary) -> void:
	for etat: String in ETATS:
		theme.set_stylebox(etat, "Button", p["bouton"][etat])
		var large: StyleBox = p["bouton"][etat].duplicate()
		large.content_margin_left = 16.0
		large.content_margin_right = 16.0
		theme.set_stylebox(etat, "BoutonCadre", large)
		for case in ["CheckBox", "CheckButton"]:  # une case à cocher n'est pas un bouton encadré
			theme.set_stylebox(etat, case, StyleBoxEmpty.new())
	for type in ["Button", "BoutonCadre", "CheckBox", "CheckButton"]:
		theme.set_stylebox("focus", type, StyleBoxEmpty.new())
		for cle in ["font_color", "font_pressed_color", "font_focus_color"]:
			theme.set_color(cle, type, p["texte"])
		for cle in ["font_hover_color", "font_hover_pressed_color"]:
			theme.set_color(cle, type, Color.WHITE)
		theme.set_color("font_disabled_color", type, p["texte"].darkened(0.3))
	# Au clavier et dans les options : celui qui est choisi se voit.
	theme.set_stylebox("focus", "BoutonCadre", _boite([RIEN, p["rubrique"], 1, 2], 0))
	theme.set_color("font_pressed_color", "BoutonCadre", p["rubrique"])
	theme.set_color("font_hover_pressed_color", "BoutonCadre", p["rubrique"])


# Les objets d'une liste, et les cases des talents.
func _lignes(theme: Theme, p: Dictionary) -> void:
	var l: Array = p["ligne"]
	var normale := _boite(l, 4)
	normale.border_width_bottom = 1
	var survolee: StyleBoxFlat = normale.duplicate()
	survolee.bg_color = p["survol"]
	var appuyee: StyleBoxFlat = normale.duplicate()
	appuyee.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	var etats := {"normal": normale, "hover": survolee, "pressed": appuyee, "hover_pressed": appuyee, "disabled": normale}
	for etat: String in etats:
		theme.set_stylebox(etat, "LigneObjet", etats[etat])
		theme.set_stylebox(etat, "LigneChoix", _boite(p["choisi"], 4) if etat.ends_with("pressed") else etats[etat])
		var mieux: StyleBoxFlat = etats[etat].duplicate()
		mieux.border_width_left = 4
		mieux.border_color = Color("6fd66f")
		theme.set_stylebox(etat, "LigneMieux", mieux)
	for type: String in p["talents"]:
		var paire: Array = p["talents"][type]
		for i in 2:
			var boite: StyleBox = paire[i] if paire[i] is StyleBox else _texture("bouton_" + paire[i], 8, 0)
			theme.set_stylebox(["normal", "hover"][i], type, boite)
			if i == 1:
				theme.set_stylebox("pressed", type, boite)


func _textes(theme: Theme, p: Dictionary) -> void:
	theme.set_color("font_color", "Label", p["texte"])
	theme.set_color("default_color", "RichTextLabel", p["texte"])
	theme.set_color("font_color", "Titre", p["titre"])
	theme.set_color("font_color", "Rubrique", p["rubrique"])
	theme.set_color("font_color", "TooltipLabel", p["texte"])
	theme.set_color("font_shadow_color", "TooltipLabel", RIEN)
	# À gauche, la place du pointeur, qui cacherait le début du texte.
	var bulle: StyleBox = p["bulle"].duplicate()
	bulle.content_margin_left = MARGE_DES_BULLES
	theme.set_stylebox("panel", "TooltipPanel", bulle)


# Onglets, menus, barres de défilement, ligne du chat.
func _petites_pieces(theme: Theme, p: Dictionary) -> void:
	theme.set_stylebox("panel", "PopupMenu", p["bulle"])
	theme.set_stylebox("hover", "PopupMenu", _boite([p["survol"], RIEN, 0, 2], 2))
	for cle in ["font_color", "font_hover_color"]:
		theme.set_color(cle, "PopupMenu", p["texte"])
	for type in ["TabContainer", "TabBar"]:
		theme.set_stylebox("tab_selected", type, _onglet(p["bouton"]["hover"]))
		theme.set_stylebox("tab_unselected", type, _onglet(p["bouton"]["pressed"]))
		theme.set_stylebox("tab_hovered", type, _onglet(p["bouton"]["normal"]))
		theme.set_stylebox("tab_focus", type, StyleBoxEmpty.new())
		theme.set_color("font_selected_color", type, p["titre"])
		theme.set_color("font_hovered_color", type, p["titre"])
		theme.set_color("font_unselected_color", type, p["texte"].darkened(0.2))
	theme.set_stylebox("panel", "TabContainer", _boite([Color(0.0, 0.0, 0.0, 0.25), RIEN, 0, 2], 0))
	for axe in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", axe, _boite([Color(0.0, 0.0, 0.0, 0.4), RIEN, 0, 2], 4))
		theme.set_stylebox("grabber", axe, _boite([p["rubrique"].darkened(0.5), RIEN, 0, 2], 4))
		for partie in ["grabber_highlight", "grabber_pressed"]:
			theme.set_stylebox(partie, axe, _boite([p["rubrique"].darkened(0.25), RIEN, 0, 2], 4))
	for etat in ["normal", "read_only"]:
		theme.set_stylebox(etat, "LineEdit", _boite([Color(0.0, 0.0, 0.0, 0.5), p["rubrique"].darkened(0.4), 1, 2], 5))
	theme.set_stylebox("focus", "LineEdit", _boite([RIEN, p["rubrique"], 1, 2], 5))
	theme.set_color("font_color", "LineEdit", p["texte"])


func _onglet(modele: StyleBox) -> StyleBox:
	var onglet: StyleBox = modele.duplicate()
	onglet.content_margin_left = 18.0
	onglet.content_margin_right = 18.0
	return onglet


# Le cadre dépasse un peu de la fenêtre : il ne mange pas la place de ce qu'elle contient.
func _deborder(cadre: StyleBox) -> StyleBox:
	cadre.set_expand_margin_all(8.0)
	return cadre


## Le thème d'une fenêtre qu'on lit à l'encre, posé sur elle seule (theme_interface.gd).
## Pour du texte seul, comme le journal : une couleur de rareté ne s'y lirait pas.
## Le reste (boutons, cases, listes) lui vient du thème principal.
func _clair(fond: StyleBox, titres: Font) -> Theme:
	var theme := Theme.new()
	for type in ["Panel", "PanelContainer", "Fenetre", "FenetrePleine", "CadreCarte"]:
		theme.set_stylebox("panel", type, fond)
	theme.set_color("font_color", "Label", ENCRE)
	theme.set_color("font_color", "Titre", ENCRE)
	theme.set_color("font_color", "Rubrique", Color("6b3f12"))
	if titres != null:
		theme.set_font("font", "Titre", titres)
	return theme
