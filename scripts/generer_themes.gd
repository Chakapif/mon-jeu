extends SceneTree
## Écrit les ressources themes/*.tres à partir des palettes ci-dessous.
##   godot --headless --path . -s res://scripts/generer_themes.gd
## Ce n'est qu'un raccourci : un .tres peut aussi être fait à la main dans
## l'éditeur, puis déclaré dans scripts/bdd/data/themes.json.
##
## Règle commune : les boutons sont foncés à texte clair (les icônes blanches
## des cases restent visibles) ; les panneaux peuvent être clairs ou foncés.

const DOSSIER := "res://themes"
const VIE := Color(0.72, 0.12, 0.12)
const MANA := Color(0.14, 0.36, 0.78)
const EXPERIENCE := Color(0.48, 0.24, 0.68)
const REPUTATION := Color(0.08, 0.42, 0.38)

# panneau / bouton : [fond, bord, épaisseur, arrondi]
const PALETTES := {
	"sobre": {
		"panneau": [Color(0.1, 0.1, 0.1, 0.8), Color(0, 0, 0, 0), 0, 3],
		"bouton": [Color(0.1, 0.1, 0.1, 0.8), Color(0, 0, 0, 0), 0, 3],
		"texte": Color(0.875, 0.875, 0.875), "texte_bouton": Color(0.95, 0.95, 0.95),
	},
	"bois": {
		"panneau": [Color("e9d6a8"), Color("6b4423"), 6, 8],
		"bouton": [Color("6b4423"), Color("c99a5b"), 3, 8],
		"texte": Color("2e1c0c"), "texte_bouton": Color("fff1d6"),
	},
	"pierre": {
		"panneau": [Color("3d424a"), Color("9aa3ad"), 5, 2],
		"bouton": [Color("2b2f36"), Color("7d8792"), 3, 2],
		"texte": Color("eef1f5"), "texte_bouton": Color("f2f4f7"),
	},
}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	for nom in PALETTES:
		var erreur := ResourceSaver.save(_composer(PALETTES[nom]), "%s/%s.tres" % [DOSSIER, nom])
		print(nom, " : ", error_string(erreur))
	quit()


func _composer(p: Dictionary) -> Theme:
	var theme := Theme.new()
	var panneau := _boite(p["panneau"], 8)
	for type in ["Panel", "PanelContainer"]:
		theme.set_stylebox("panel", type, panneau)
	# Info-bulles foncées dans tous les thèmes : les objets y sont écrits à la
	# couleur de leur rareté, dont le blanc.
	theme.set_stylebox("panel", "TooltipPanel", _boite(p["bouton"], 8))
	theme.set_color("font_color", "TooltipLabel", p["texte_bouton"])
	theme.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0))
	for axe in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", axe, _boite([Color(0, 0, 0, 0.3), p["bouton"][1], 0, 3], 4))
		for partie in ["grabber", "grabber_highlight", "grabber_pressed"]:
			theme.set_stylebox(partie, axe, _boite([p["bouton"][0], p["bouton"][1], 1, 3], 4))
	theme.set_color("font_color", "Label", p["texte"])

	var fond: Array = p["bouton"]
	var bord: Color = fond[1]
	var survol := [fond[0].lightened(0.08), bord.lightened(0.35), fond[2], fond[3]]
	var appui := [fond[0].darkened(0.3), bord, fond[2], fond[3]]
	var eteint := [fond[0].lerp(Color(0.3, 0.3, 0.3, fond[0].a), 0.35), bord.darkened(0.35), fond[2], fond[3]]
	theme.set_stylebox("normal", "Button", _boite(fond, 4))
	theme.set_stylebox("hover", "Button", _boite(survol, 4))
	theme.set_stylebox("pressed", "Button", _boite(appui, 4))
	theme.set_stylebox("hover_pressed", "Button", _boite(appui, 4))
	theme.set_stylebox("disabled", "Button", _boite(eteint, 4))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for cle in ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color"]:
		theme.set_color(cle, "Button", p["texte_bouton"])
	var gris: Color = p["texte_bouton"].darkened(0.12)
	theme.set_color("font_disabled_color", "Button", gris)

	_variante(theme, "TexteBouton", "Label")
	theme.set_color("font_color", "TexteBouton", p["texte_bouton"])
	_variante(theme, "TexteSurMonde", "Label")
	theme.set_color("font_color", "TexteSurMonde", Color.WHITE)
	theme.set_color("font_outline_color", "TexteSurMonde", Color.BLACK)
	theme.set_constant("outline_size", "TexteSurMonde", 4)

	var cadre: Color = p["panneau"][1]
	var rayon: int = mini(p["panneau"][3], 6)
	var barres := {"ProgressBar": EXPERIENCE, "BarreVie": VIE, "BarreMana": MANA,
		"BarreExperience": EXPERIENCE, "BarreReputation": REPUTATION}
	for type in barres:
		if type != "ProgressBar":
			_variante(theme, type, "ProgressBar")
		var liseré := 0 if cadre.a == 0.0 else 2
		theme.set_stylebox("background", type,
			_boite([Color(0.12, 0.1, 0.12, 0.85), cadre, liseré, rayon], 0))
		var plein := _boite([barres[type], cadre, liseré, rayon], 0)
		theme.set_stylebox("fill", type, plein)
	return theme


func _variante(theme: Theme, nom: String, base: String) -> void:
	theme.add_type(nom)
	theme.set_type_variation(nom, base)


func _boite(d: Array, marge: int) -> StyleBoxFlat:
	var boite := StyleBoxFlat.new()
	boite.bg_color = d[0]
	boite.border_color = d[1]
	boite.set_border_width_all(d[2])
	boite.set_corner_radius_all(d[3])
	boite.set_content_margin_all(marge)
	return boite
