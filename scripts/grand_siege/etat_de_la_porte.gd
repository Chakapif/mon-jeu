extends CanvasLayer
## =============================================================================
## etat_de_la_porte.gd — La dernière porte à l'écran : ce qu'il lui reste, et ce qu'on y joue
## =============================================================================
## Une barre à gauche, sous l'heure de la nuit, du premier au dernier moment : si cette porte cède,
## la nuit est perdue, et le héros avec elle. Le haut de l'écran, au milieu, reste à la cible et
## aux boss. Avant l'assaut, une phrase le dit, sous eux. Les feux du parvis le montrent aussi,
## mais on ne les voit pas du mur.

const BarreBoss := preload("res://scripts/barre_boss.gd")
const PLACE := Vector2(20, 134)  # heure_de_la_nuit.gd finit au-dessus
const LARGEUR := 236.0
const PHRASE_HAUT := 122.0       # sous le cadre de la cible et ses messages
const PLEINE := Color(0.72, 0.68, 0.60)
const BASSE := Color(0.62, 0.16, 0.10)
const PHRASE_S := 16.0

var _barre := ProgressBar.new()
var _remplie := StyleBoxFlat.new()
var _phrase := Label.new()
var _reste := 0.0


func _init() -> void:
	name = "EtatDeLaPorte"
	layer = 3


func _ready() -> void:
	var colonne := VBoxContainer.new()
	colonne.position = PLACE
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 2)
	add_child(colonne)
	var titre := _ecrire(Label.new(), 15)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	titre.text = "Porte de la grande salle"
	colonne.add_child(titre)
	_barre.custom_minimum_size = Vector2(LARGEUR, 12.0)
	_barre.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_barre.show_percentage = false
	_barre.max_value = 1.0
	_barre.step = 0.001
	_barre.value = 1.0
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.03, 0.03, 0.04, 0.75)
	fond.border_color = Color(0.0, 0.0, 0.0, 0.9)
	fond.set_border_width_all(1)
	_barre.add_theme_stylebox_override("background", fond)
	_remplie.bg_color = PLEINE
	_barre.add_theme_stylebox_override("fill", _remplie)
	colonne.add_child(_barre)
	_ecrire(_phrase, 22)
	_phrase.visible = false
	_phrase.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_phrase.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_phrase.offset_top = PHRASE_HAUT
	_phrase.add_to_group(BarreBoss.GROUPE_DESSOUS)  # une barre de boss la fait descendre
	add_child(_phrase)
	set_process(false)


func _ecrire(texte: Label, taille: int) -> Label:
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.add_theme_font_size_override("font_size", taille)
	texte.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	texte.add_theme_constant_override("outline_size", 6)
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return texte


## [param part] : ce qu'il reste à la porte, de 0 à 1.
func montrer(part: float) -> void:
	_barre.value = part
	_remplie.bg_color = BASSE.lerp(PLEINE, smoothstep(0.2, 0.7, part))


func part_montree() -> float:
	return _barre.value


func phrase() -> String:
	return _phrase.text if _phrase.visible else ""


func dire(texte: String) -> void:
	_phrase.text = texte
	_phrase.modulate.a = 1.0
	_phrase.visible = texte != ""
	_reste = PHRASE_S
	set_process(_phrase.visible)


func _process(delta: float) -> void:
	_reste -= delta
	_phrase.modulate.a = clampf(_reste, 0.0, 1.0)
	if _reste <= 0.0:
		_phrase.visible = false
		set_process(false)
