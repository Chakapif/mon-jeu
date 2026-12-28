extends HBoxContainer
## =============================================================================
## barre_ameliorations.gd — Les cartes du joueur, en haut à gauche
## =============================================================================
## Une petite icône par carte, dans l'ordre où il les a prises, avec leur nombre à
## partir de deux. Une carte qui dort (autre tenue, autre arme) est pâle. L'info-
## bulle dit ce qu'elle fait. Créée par main.gd.

const POSITION := Vector2(16, 100)  # sous les barres de vie
const COTE := 38.0
const ENDORMIE := Color(1.0, 1.0, 1.0, 0.3)

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	name = "BarreAmeliorations"
	position = POSITION
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_joueur.ameliorations.change.connect(_actualiser)
	_joueur.style_change.connect(_actualiser)
	_actualiser()


func _actualiser() -> void:
	for ancienne in get_children():
		remove_child(ancienne)
		ancienne.queue_free()
	for id in _joueur.ameliorations.acquises():
		add_child(_creer_case(Catalogue.obtenir_amelioration(id), _joueur.ameliorations.nombre(id)))


func _creer_case(definition: Dictionary, nombre: int) -> Panel:
	var case := Panel.new()
	case.custom_minimum_size = Vector2.ONE * COTE
	case.tooltip_text = "%s\n%s" % [definition["nom"], Ameliorations.texte_effet(definition)]
	if not _joueur.ameliorations.eveillee(definition):
		case.modulate = ENDORMIE
		case.tooltip_text += "\nEndormie. Se réveille avec : %s" % Ameliorations.texte_style(definition)
	# "Pass" : l'info-bulle s'affiche, et un clic tourne quand même la caméra.
	case.mouse_filter = Control.MOUSE_FILTER_PASS
	var icone := TextureRect.new()
	icone.texture = load(definition["icone"])
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case.add_child(icone)
	if nombre > 1:
		var compte := Label.new()
		compte.text = "×%d" % nombre
		compte.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		compte.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		compte.grow_vertical = Control.GROW_DIRECTION_BEGIN
		compte.mouse_filter = Control.MOUSE_FILTER_IGNORE
		compte.add_theme_font_size_override("font_size", 15)
		compte.add_theme_constant_override("outline_size", 5)
		compte.add_theme_color_override("font_outline_color", Color.BLACK)
		case.add_child(compte)
	return case
