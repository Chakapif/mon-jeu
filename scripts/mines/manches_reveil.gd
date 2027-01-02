extends CanvasLayer
## =============================================================================
## manches_reveil.gd — On ouvre les yeux dans le tombeau
## =============================================================================
## Au début d'une partie : le noir, une voix, puis la lueur des torches. Rien n'est bloqué,
## on peut déjà bouger. Les phrases : nain.json, « reveil ».

const Assaut := preload("res://scripts/assaut.gd")
const NOIR_S := 2.6
const LEVER_S := 2.4


func _init() -> void:
	name = "Reveil"
	layer = 40


func _ready() -> void:
	var noir := ColorRect.new()
	noir.color = Color.BLACK
	noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	noir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(noir)
	var voix := Label.new()
	voix.text = "« %s »" % Assaut.phrase("reveil")
	voix.set_anchors_preset(Control.PRESET_FULL_RECT)
	voix.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	voix.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	voix.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	voix.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voix.add_theme_font_size_override("font_size", 30)
	voix.add_theme_color_override("font_color", Color(1.0, 0.86, 0.62))
	voix.modulate.a = 0.0
	add_child(voix)
	var suite := create_tween()
	suite.tween_property(voix, "modulate:a", 1.0, 0.6)
	suite.tween_interval(NOIR_S - 0.6)
	suite.tween_property(noir, "color:a", 0.0, LEVER_S).set_ease(Tween.EASE_IN)
	suite.parallel().tween_property(voix, "modulate:a", 0.0, LEVER_S * 0.6).set_delay(LEVER_S * 0.4)
	suite.tween_callback(queue_free)
