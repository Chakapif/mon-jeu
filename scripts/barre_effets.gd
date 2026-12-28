extends CanvasLayer
## =============================================================================
## barre_effets.gd — Les potions qui agissent, à droite des barres de vie
## =============================================================================
## Système « potions_en_plus », créé par main.gd. Une icône par effet, avec les
## secondes qui restent et un voile qui tourne, le même que sur les sorts. Il ne
## fait que montrer ce que dit effets_potions.gd, et ne prend jamais la souris.

const VoileRecharge := preload("res://scripts/voile_recharge.gd")
const EffetsPotions := preload("res://scripts/effets_potions.gd")
const PLACE := Vector2(248, 14)  # la barre de vie finit à 236 (hud.tscn)
const TAILLE := 44.0
const TAILLE_NOM := 12

var rangee := HBoxContainer.new()
var _effets: EffetsPotions
var _voiles := {}  # id de la potion -> VoileRecharge


func _init(effets: EffetsPotions) -> void:
	name = "BarreEffets"
	layer = 0
	_effets = effets
	rangee.position = PLACE
	rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rangee.add_theme_constant_override("separation", 6)
	add_child(rangee)


func _ready() -> void:
	_effets.commence.connect(_refaire.unbind(1))
	_effets.fini.connect(_refaire.unbind(2))
	_refaire()


func _process(_delta: float) -> void:
	for id: String in _voiles:
		_voiles[id].definir(_effets.restant(id), EffetsPotions.duree(id))


func _refaire() -> void:
	_voiles.clear()
	for ancien in rangee.get_children():
		rangee.remove_child(ancien)
		ancien.queue_free()
	for id: String in _effets.en_cours():
		rangee.add_child(_case(id))


func _case(id: String) -> Control:
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 0)
	var fond := ColorRect.new()
	fond.color = Color(0.0, 0.0, 0.0, 0.5)
	fond.custom_minimum_size = Vector2(TAILLE, TAILLE)
	fond.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icone := TextureRect.new()
	icone.texture = load(Catalogue.obtenir_objet(id)["icone"])
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(icone)
	_voiles[id] = VoileRecharge.new(18)
	fond.add_child(_voiles[id])
	colonne.add_child(fond)
	var nom := Label.new()
	nom.text = EffetsPotions.effet(id)["nom"]
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nom.add_theme_font_size_override("font_size", TAILLE_NOM)
	nom.add_theme_color_override("font_outline_color", Color.BLACK)
	nom.add_theme_constant_override("outline_size", 4)
	colonne.add_child(nom)
	return colonne
