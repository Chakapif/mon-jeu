extends TextureRect
## Une case du sac, vide ou occupée : fond et bord toujours visibles (bord de la
## couleur de rareté si occupée), info-bulle au nom coloré, clic droit.

signal utilise(cle: String)

const FOND := Color(1.0, 1.0, 1.0, 0.07)
const BORD_VIDE := Color(0.62, 0.62, 0.66)

var cle := ""
var couleur := Color.WHITE  # teinte l'icône et le bord (self_modulate)


func _draw() -> void:
	var cadre := Rect2(Vector2.ZERO, size)
	draw_rect(cadre, FOND)
	draw_rect(cadre.grow(-1.0), BORD_VIDE if texture == null else Color.WHITE, false, 2.0)


func _gui_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.button_index == MOUSE_BUTTON_RIGHT and clic.pressed and cle != "":
		accept_event()
		utilise.emit(cle)


func _make_custom_tooltip(texte: String) -> Object:
	var etiquette := Label.new()
	etiquette.text = texte
	etiquette.add_theme_color_override("font_color", couleur)
	return etiquette
