extends CanvasLayer
## Grande barre de vie du boss, sous le cadre de cible (qui finit à y = 90).
## Remplie par boss.gd ; visible seulement pendant le combat.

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
	cadre.offset_top = 96.0
	cadre.offset_bottom = 144.0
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
	var plein := StyleBoxFlat.new()
	plein.bg_color = Color(0.75, 0.1, 0.1)
	_barre.add_theme_stylebox_override("fill", plein)
	contenu.add_child(_barre)
	add_child(cadre)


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
