extends PanelContainer
## =============================================================================
## panneau_metier.gd — Le petit panneau d'un geste d'adresse
## =============================================================================
## La base des panneaux de geste (panneau_coupe.gd, panneau_chauffe.gd...) : un cadre au-dessus de la barre
## de sorts, une consigne, le dessin, et une marque par essai. Il ne décide rien : il
## lit le geste à chaque image.
##
## habiller() demande un aspect du thème par son nom (« FenetrePleine », « Titre »…).
## Tant que le thème du jeu ne l'a pas, l'aspect de repli est ici.

const BAS := 190.0       # au-dessus de la barre de sorts
const DESSIN := Vector2(470.0, 104.0)  # sauf si « taille » en dit une autre
const DITS := {"parfaite": "Parfait", "bonne": "Bien", "ratee": "Raté", "froide": "Trop froid", "brulee": "Brûlé"}
const COULEURS := {
	"parfaite": Color("#ffd98a"), "bonne": Color("#cfc3a4"),
	"ratee": Color("#8c4036"), "froide": Color("#6d7f91"), "brulee": Color("#d8512a"),
}
const VIDE := Color("#3c362d")
const TITRE := Color("#e8c987")

var geste: RefCounted
var essais := 0
var consigne := ""
var taille := DESSIN
var _ligne: Label
var _dessin: Control
var _mot: Label


static func habiller(noeud: Control, aspect: StringName) -> void:
	var theme_du_jeu := ThemeDB.get_project_theme()
	if theme_du_jeu != null and String(aspect) in theme_du_jeu.get_type_variation_list(noeud.get_class()):
		noeud.theme_type_variation = aspect
	elif noeud is PanelContainer:
		var fond := StyleBoxFlat.new()
		fond.bg_color = Color("#15151a")
		fond.border_color = Color("#4a4436")
		fond.set_border_width_all(1)
		fond.set_corner_radius_all(4)
		noeud.add_theme_stylebox_override("panel", fond)
	elif noeud is Label:
		noeud.add_theme_color_override("font_color", TITRE)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	habiller(self, &"FenetrePleine")
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -BAS
	offset_top = -BAS
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 10)
	marge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marge.add_child(colonne)
	_ligne = Label.new()
	_ligne.text = consigne
	_ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	habiller(_ligne, &"Rubrique")
	colonne.add_child(_ligne)
	_dessin = Control.new()
	_dessin.custom_minimum_size = taille
	_dessin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dessin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessin.draw.connect(func() -> void:
		_dessiner(_dessin)
		_dessiner_les_essais(_dessin))
	colonne.add_child(_dessin)
	_mot = Label.new()  # à droite des losanges
	_mot.add_theme_font_size_override("font_size", 14)
	_mot.position = Vector2(taille.x / 2.0 + essais * 13.0 + 10.0, taille.y - 18.0)
	_dessin.add_child(_mot)


func _process(_delta: float) -> void:
	_mot.text = DITS[geste.notes[-1]] if geste.en_pause() else ""
	if geste.en_pause():
		_mot.add_theme_color_override("font_color", COULEURS[geste.notes[-1]])
	_dessin.queue_redraw()


func _dessiner(_sur: Control) -> void:
	pass


# Un losange de fer par essai, à la couleur de ce qu'on y a fait.
func _dessiner_les_essais(sur: Control) -> void:
	for i in essais:
		var c := Vector2(sur.size.x / 2.0 + (i - (essais - 1) / 2.0) * 26.0, sur.size.y - 7.0)
		var bouts := PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)])
		sur.draw_colored_polygon(bouts, COULEURS[geste.notes[i]] if i < geste.notes.size() else VIDE)
		sur.draw_polyline(bouts + PackedVector2Array([bouts[0]]), Color("#7a6a48"), 1.2, true)
