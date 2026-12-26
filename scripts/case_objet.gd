extends TextureRect
## Une case du sac : icône, info-bulle au nom coloré par la rareté, clic droit.

signal utilise(cle: String)

var cle := ""
var couleur := Color.WHITE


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
