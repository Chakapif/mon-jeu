extends CanvasLayer
## Grande barre de vie du boss, sous le cadre de cible (qui finit à y = 90).
## Remplie par boss.gd et dragon_combat.gd ; visible seulement pendant le combat.
## À plusieurs, elles se rangent l'une sous l'autre dans l'ordre d'apparition. Un style
## d'interface aux lettres plus hautes les agrandit : la suivante descend d'autant.

const GROUPE := &"barres_boss"
## Textes du haut de l'écran à garder sous les barres : les mettre dans ce groupe.
const GROUPE_DESSOUS := &"sous_les_barres_boss"
const HAUT := 96.0
const HAUTEUR := 48.0
const ECART := 4.0

static var _apparitions := 0

var d_un_boss := true  ## faux pour la barre du château : ce n'est pas un combat de boss
var _rang := 0  # ordre d'apparition

var cadre: PanelContainer
var _nom: Label
var _barre: ProgressBar


func _init() -> void:
	name = "BarreBoss"
	visible = false
	cadre = PanelContainer.new()
	cadre.set_anchors_preset(Control.PRESET_CENTER_TOP)
	cadre.offset_left = -320.0
	cadre.offset_right = 320.0
	cadre.offset_top = HAUT
	cadre.offset_bottom = HAUT + HAUTEUR
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 2)
	cadre.add_child(contenu)
	_nom = Label.new()
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nom.add_theme_font_size_override("font_size", 18)
	contenu.add_child(_nom)
	_barre = ProgressBar.new()
	_barre.custom_minimum_size = Vector2(0.0, 16.0)
	_barre.show_percentage = false
	_barre.theme_type_variation = &"BarreBoss"
	contenu.add_child(_barre)
	add_child(cadre)
	add_to_group(GROUPE)
	visibility_changed.connect(_sur_visibilite)
	cadre.minimum_size_changed.connect(func() -> void:
		if visible and is_inside_tree():
			_ranger())


## Une autre couleur que le rouge des boss : la barre du château.
func colorer(couleur: Color) -> void:
	var plein := StyleBoxFlat.new()
	plein.bg_color = couleur
	_barre.add_theme_stylebox_override("fill", plein)


func _enter_tree() -> void:
	_ranger()


func _exit_tree() -> void:
	_ranger(self)


func _sur_visibilite() -> void:
	_apparitions += 1
	_rang = _apparitions
	if is_inside_tree():
		_ranger()


# Range toutes les barres visibles, sauf "partie" qui quitte la carte, puis les
# textes qui se tiennent dessous.
func _ranger(partie: CanvasLayer = null) -> void:
	var barres := get_tree().get_nodes_in_group(GROUPE).filter(
		func(barre: CanvasLayer) -> bool: return barre.visible and barre != partie)
	barres.sort_custom(func(a: CanvasLayer, b: CanvasLayer) -> bool: return a._rang < b._rang)
	var haut := HAUT
	for barre: CanvasLayer in barres:
		var hauteur := maxf(HAUTEUR, barre.cadre.get_combined_minimum_size().y)
		barre.cadre.offset_top = haut
		barre.cadre.offset_bottom = haut + hauteur
		haut += hauteur + ECART
	for texte: Control in get_tree().get_nodes_in_group(GROUPE_DESSOUS):
		if not texte.has_meta("place_sans_barre"):
			texte.set_meta("place_sans_barre", texte.offset_top)
		var place: float = texte.get_meta("place_sans_barre")
		if not barres.is_empty():
			place = maxf(place, haut - texte.anchor_top * texte.get_parent_area_size().y)
		texte.offset_top = place


func definir(nom: String, pv_max: int) -> void:
	_nom.text = nom
	_nom.modulate = Color.WHITE
	_barre.max_value = pv_max
	_barre.value = pv_max


func actualiser(pv: int) -> void:
	_barre.value = pv


func enerver() -> void:
	_nom.text += " (furieux)"
	_nom.modulate = Color(1.0, 0.5, 0.3)


func valeur() -> int:
	return int(_barre.value)
