extends CanvasLayer
## Grande barre de vie du boss, sous le cadre de cible (qui finit à y = 90).
## Remplie par boss.gd et dragon_combat.gd ; visible seulement pendant le combat.
## À plusieurs, elles se rangent l'une sous l'autre dans l'ordre d'apparition. Un style
## d'interface aux lettres plus hautes les agrandit : la suivante descend d'autant.
##
## Système « petites_barres » (carte d'essai) : ceux que cite petites_barres.json n'ont plus
## cette grande barre, mais une petite, à droite du cadre de la cible, hors du combat. Son
## bord s'éclaire quand c'est lui la cible ; un clic dessus le prend pour cible.

const GROUPE := &"barres_boss"
## Textes du haut de l'écran à garder sous les barres : les mettre dans ce groupe.
const GROUPE_DESSOUS := &"sous_les_barres_boss"
const HAUT := 96.0
const HAUTEUR := 48.0
const ECART := 4.0

const SYSTEME_PETITES := "petites_barres"
const REGLAGES_PETITES := "res://scripts/bdd/data/petites_barres.json"
const GROUPE_PETITES := &"petites_barres_boss"

static var _apparitions := 0
static var _reglages := {}

var d_un_boss := true  ## faux pour la barre du château : ce n'est pas un combat de boss
var _rang := 0  # ordre d'apparition

var cadre: PanelContainer
var _nom: Label
var _barre: ProgressBar
var petite := false       ## une petite barre à droite de la cible
var _qui := Callable()    # () -> le nœud que l'on vise
var _part: Label          # « 78 % »
var _fond: StyleBoxFlat   # son bord s'éclaire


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


## À appeler juste après la création. [param id] : celui de pnjs.json, ou « dragon_volant » ;
## [param qui] : () -> le nœud que le joueur peut viser. Sans effet si le système est éteint ou
## si ce boss garde sa grande barre.
func rapetisser(id: String, qui: Callable) -> void:
	if not Catalogue.systeme_actif(SYSTEME_PETITES):
		return
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES_PETITES))
	if not id in _reglages["qui"]:
		return
	petite = true
	_qui = qui
	add_to_group(GROUPE_PETITES)  # et toujours dans GROUPE : c'est un combat de boss (combats_dynamiques.gd)
	_fond = StyleBoxFlat.new()
	_fond.bg_color = Color(0.05, 0.04, 0.04, 0.7)
	_fond.set_border_width_all(1)
	_fond.border_color = Color(str(_reglages["bord"]))
	_fond.set_content_margin_all(2)
	cadre.add_theme_stylebox_override("panel", _fond)
	cadre.mouse_filter = Control.MOUSE_FILTER_STOP
	cadre.gui_input.connect(_sur_souris)
	# Le nom et la part de vie se lisent sur la barre elle-même.
	_nom.get_parent().remove_child(_nom)
	_barre.custom_minimum_size.y = float(_reglages["hauteur_px"]) - 4.0
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_barre.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_part = Label.new()
	for texte: Label in [_nom, _part]:
		_barre.add_child(texte)
		texte.set_anchors_preset(Control.PRESET_FULL_RECT)
		texte.offset_left = 6.0
		texte.offset_right = -6.0
		texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		texte.add_theme_font_size_override("font_size", int(_reglages["texte_px"]))
		texte.add_theme_constant_override("outline_size", 4)
		texte.add_theme_color_override("font_outline_color", Color.BLACK)
		texte.clip_text = true
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_nom.offset_right = -46.0
	_part.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


# À droite du cadre de la cible, l'une sous l'autre, dans l'ordre d'apparition.
func _process(_delta: float) -> void:
	if not petite or not visible:
		return
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var demi := 130.0  # la demi-largeur du cadre de la cible, même caché
	if ciblage != null and ciblage._cadre.cadre.visible:
		demi = maxf(demi, ciblage._cadre.cadre.size.x / 2.0)
	var rang := 0
	for autre: CanvasLayer in get_tree().get_nodes_in_group(GROUPE_PETITES):
		rang += int(autre != self and autre.visible and autre._rang < _rang)
	var hauteur: float = _reglages["hauteur_px"]
	cadre.offset_left = demi + float(_reglages["a_droite_px"])
	cadre.offset_right = cadre.offset_left + float(_reglages["largeur_px"])
	cadre.offset_top = float(_reglages["haut_px"]) + rang * (hauteur + float(_reglages["ecart_px"]))
	cadre.offset_bottom = cadre.offset_top + hauteur
	var visee: bool = ciblage != null and _qui.is_valid() and ciblage.cible_actuelle() != null \
			and ciblage.cible_actuelle() == _qui.call()
	_fond.border_color = Color(str(_reglages["bord_vise" if visee else "bord"]))
	_fond.set_border_width_all(2 if visee else 1)
	_part.text = "%d %%" % ceili(100.0 * _barre.value / maxf(_barre.max_value, 1.0))


func _sur_souris(evenement: InputEvent) -> void:
	if not (evenement is InputEventMouseButton and evenement.pressed and evenement.button_index == MOUSE_BUTTON_LEFT):
		return
	cadre.accept_event()
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var lui: Variant = _qui.call() if _qui.is_valid() else null
	if ciblage != null and is_instance_valid(lui) and lui.est_vivant():
		ciblage.choisir(lui)
		get_node("/root/Debug").noter("cible", "%s, par sa petite barre" % _nom.text)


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
		func(barre: CanvasLayer) -> bool: return barre.visible and barre != partie and not barre.petite)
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


## Un texte de plus sur la ligne du nom, à droite : la barre garde sa taille.
func a_cote_du_nom(texte: Label) -> void:
	texte.add_theme_font_size_override("font_size", 18)
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nom.add_child(texte)
	texte.set_anchors_preset(Control.PRESET_FULL_RECT)


func enerver() -> void:
	if not petite:  # en petit, la couleur le dit
		_nom.text += " (furieux)"
	_nom.modulate = Color(1.0, 0.5, 0.3)


func valeur() -> int:
	return int(_barre.value)
