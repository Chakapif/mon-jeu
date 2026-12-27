extends TextureRect
## Une case du sac, vide ou occupée : fond et bord toujours visibles (bord de la
## couleur de rareté si occupée), info-bulle au nom coloré, clic droit.

signal utilise(cle: String)

const VoileRecharge := preload("res://scripts/voile_recharge.gd")
const FOND := Color(1.0, 1.0, 1.0, 0.07)
const BORD_VIDE := Color(0.62, 0.62, 0.66)

var cle := ""
var couleur := Color.WHITE  # teinte l'icône et le bord (self_modulate)
## Renvoie (secondes restantes, durée) avant de resservir ; vide : toujours prêt.
var recharge := Callable()
var _voile: VoileRecharge


func _ready() -> void:
	set_process(recharge.is_valid())


# Lue ici : la case suit son objet, même refaite pendant l'attente.
func _process(_delta: float) -> void:
	var attente: Vector2 = recharge.call()
	if _voile == null:
		if attente.x <= 0.0:
			return
		_voile = VoileRecharge.new(int(size.y * 0.36))
		add_child(_voile)
		move_child(_voile, 0)  # sous la quantité
	_voile.definir(attente.x, attente.y)


func _draw() -> void:
	var cadre := Rect2(Vector2.ZERO, size)
	draw_rect(cadre, FOND)
	draw_rect(cadre.grow(-1.0), BORD_VIDE if texture == null else Color.WHITE, false, 2.0)


func _gui_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.button_index == MOUSE_BUTTON_RIGHT and clic.pressed and cle != "":
		accept_event()
		utilise.emit(cle)


# Se glisse vers la barre d'objets.
func _get_drag_data(_position: Vector2) -> Variant:
	if cle == "":
		return null
	var apercu := TextureRect.new()
	apercu.texture = texture
	apercu.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	apercu.size = size
	apercu.modulate = couleur
	set_drag_preview(apercu)
	return {"objet": cle}


func _make_custom_tooltip(texte: String) -> Object:
	var etiquette := Label.new()
	etiquette.text = texte
	etiquette.add_theme_color_override("font_color", couleur)
	return etiquette
