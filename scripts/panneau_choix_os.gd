extends PanelContainer
## =============================================================================
## panneau_choix_os.gd — Le corps est dépecé : que garde-t-on ?
## =============================================================================
## Créé par equarrisseur.gd. Un bouton par part possible : combien, de quoi, et ce que cela
## permet de forger. Aucun temps à tenir : il reste là tant que le héros ne s'éloigne pas.

signal choisi(option: Dictionary)

const Metiers := preload("res://scripts/metiers.gd")
const PanneauMetier := preload("res://scripts/panneau_metier.gd")
const BAS := 190.0       # au-dessus de la barre de sorts, comme le panneau du travail
const LARGEUR := 440.0
const PALE := Color("#a39a86")


func _init(options: Array) -> void:
	name = "ChoixDesOs"
	add_to_group("panneaux")
	PanneauMetier.habiller(self, &"FenetrePleine")
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 12)
	add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = LARGEUR
	colonne.add_theme_constant_override("separation", 4)
	marge.add_child(colonne)
	var titre := Label.new()
	titre.text = "Que gardes-tu ?"
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PanneauMetier.habiller(titre, &"Rubrique")
	colonne.add_child(titre)
	for option: Dictionary in options:
		colonne.add_child(_bouton(option))
		var usage := Label.new()
		usage.text = Metiers.a_quoi_sert(option["id"])
		usage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		usage.add_theme_font_size_override("font_size", 12)
		usage.add_theme_color_override("font_color", PALE)
		colonne.add_child(usage)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -BAS
	offset_top = -BAS


func _bouton(option: Dictionary) -> Button:
	var objet := Catalogue.obtenir_objet(option["id"])
	var bouton := Button.new()
	bouton.name = "Garder_" + String(option["id"])
	bouton.text = "%d × %s" % [option["quantite"], objet["nom"]]
	bouton.icon = load(objet["icone"])
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.add_theme_constant_override("icon_max_width", 24)
	var couleur := Color(Catalogue.obtenir_rarete(objet["rarete"])["couleur"])
	for etat: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		bouton.add_theme_color_override(etat, couleur)
	PanneauMetier.habiller(bouton, &"LigneObjet")
	bouton.pressed.connect(func() -> void: choisi.emit(option))
	return bouton
