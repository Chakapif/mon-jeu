extends PanelContainer
## =============================================================================
## panneau_metier.gd — Le petit panneau du travail en cours
## =============================================================================
## La base de panneau_coupe.gd et panneau_chauffe.gd : un cadre au-dessus de la barre de
## sorts, ce qui se fait, le dessin, et une marque par coup. Il ne demande rien au joueur :
## il lit le travail (geste_travail.gd) à chaque image.
##
## habiller() demande un aspect du thème par son nom (« FenetrePleine », « Titre »…).
## Tant que le thème du jeu ne l'a pas, l'aspect de repli est ici.

const BAS := 190.0       # au-dessus de la barre de sorts
const DESSIN := Vector2(470.0, 104.0)
const FAIT := Color("#ffd98a")
const VIDE := Color("#3c362d")
const TITRE := Color("#e8c987")
const BORD := 24.0       # de chaque côté de la réglette
const REGLETTE := 13.0   # son épaisseur

var geste: RefCounted
var titre := ""
var _dessin: Control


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
	var ligne := Label.new()
	ligne.text = titre
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	habiller(ligne, &"Rubrique")
	colonne.add_child(ligne)
	_dessin = Control.new()
	_dessin.custom_minimum_size = DESSIN
	_dessin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessin.draw.connect(func() -> void:
		_dessiner(_dessin)
		_dessiner_les_coups(_dessin))
	colonne.add_child(_dessin)


func _process(_delta: float) -> void:
	_dessin.queue_redraw()


func _dessiner(_sur: Control) -> void:
	pass


# La réglette : où en est le travail, rien d'autre. [param bande] : ses couleurs, de gauche à droite.
func _dessiner_l_avancement(sur: Control, y: float, bande: Texture2D) -> void:
	var large := sur.size.x - 2.0 * BORD
	sur.draw_rect(Rect2(BORD - 2, y - 2, large + 4, REGLETTE + 4), Color("#0c0a09"))
	sur.draw_texture_rect(bande, Rect2(BORD, y, large, REGLETTE), false)
	var ici: float = large * geste.part()
	sur.draw_rect(Rect2(BORD + ici, y, large - ici, REGLETTE), Color("#15110e"))  # ce qui reste à faire


# Un losange de fer par coup, doré quand il est porté.
func _dessiner_les_coups(sur: Control) -> void:
	for i in geste.coups:
		var c := Vector2(sur.size.x / 2.0 + (i - (geste.coups - 1) / 2.0) * 26.0, sur.size.y - 7.0)
		var bouts := PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)])
		sur.draw_colored_polygon(bouts, FAIT if i < geste.faits else VIDE)
		sur.draw_polyline(bouts + PackedVector2Array([bouts[0]]), Color("#7a6a48"), 1.2, true)
