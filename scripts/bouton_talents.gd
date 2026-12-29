extends Button
## =============================================================================
## bouton_talents.gd — Le bouton « Talents » en bas à droite, avec sa pastille
## =============================================================================
## Rangé dans BarreActions, à côté du sac et de la carte. La pastille montre les
## points à placer et disparaît quand il n'y en a plus.

const ThemeInterface := preload("res://scripts/theme_interface.gd")
const ICONE := "res://assets/icones/interface/talents.svg"

var pastille := Label.new()
var _talents: RefCounted  # talents.gd


# [param modele] : un bouton voisin, pour garder la même allure.
func _init(talents: RefCounted, modele: Button) -> void:
	_talents = talents
	name = "BoutonTalents"
	text = "Talents"
	tooltip_text = "Talents (N)"
	icon = load(ICONE)
	expand_icon = modele.expand_icon
	texture_filter = modele.texture_filter
	custom_minimum_size = modele.custom_minimum_size
	focus_mode = modele.focus_mode
	add_theme_constant_override("icon_max_width", modele.get_theme_constant("icon_max_width"))
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color("#c8372d")
	fond.set_corner_radius_all(9)
	fond.content_margin_left = 5
	fond.content_margin_right = 5
	pastille.name = "Pastille"
	pastille.add_theme_stylebox_override("normal", fond)
	pastille.add_theme_font_size_override("font_size", 12)
	pastille.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pastille.custom_minimum_size = Vector2(18, 18)
	pastille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pastille)
	if ThemeInterface.actif():
		# Sur le bas de l'icône : à droite, elle cachait la fin du mot.
		pastille.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 3)
		pastille.grow_vertical = Control.GROW_DIRECTION_BEGIN
	else:
		# Dans l'angle du haut ; elle s'élargit vers la gauche, dans le bouton.
		pastille.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 2)
		pastille.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	talents.change.connect(_compter)
	_compter()


func _compter() -> void:
	var points: int = _talents.points_restants()
	pastille.text = str(points)
	pastille.visible = points > 0
