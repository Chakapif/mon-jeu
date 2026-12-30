extends CanvasLayer
## =============================================================================
## heure_de_la_nuit.gd — Où en est la nuit : la lune va vers l'aube, et le temps qui reste
## =============================================================================
## Sous la vie du héros, toute la nuit : une ligne, la lune qui avance, le soleil au bout, et le
## temps avant l'aube. L'heure est celle du jeu : la pause l'arrête, le feu du signal l'avance.
## À l'approche de l'aube, la nuit le dit aussi en une phrase (nuit.json, « heure »).

const LARGE := 236.0
const NUIT := Color(0.55, 0.62, 0.74)
const AUBE := Color(0.96, 0.70, 0.38)

var _texte := Label.new()
var _ligne := Control.new()
var _part := 0.0      # 0 : la nuit tombe ; 1 : l'aube


func _init() -> void:
	name = "HeureDeLaNuit"
	layer = 3


func _ready() -> void:
	var colonne := VBoxContainer.new()
	colonne.position = Vector2(20, 84)
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 0)
	add_child(colonne)
	_texte.add_theme_font_size_override("font_size", 19)
	_texte.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_texte.add_theme_constant_override("outline_size", 6)
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_child(_texte)
	_ligne.custom_minimum_size = Vector2(LARGE, 18)
	_ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ligne.draw.connect(_dessiner)
	colonne.add_child(_ligne)


## Ce qui est écrit pour [param reste] secondes avant l'aube.
static func en_clair(reste: float) -> String:
	if reste <= 0.0:
		return "L'aube est là"
	if reste <= 60.0:
		return "L'aube dans %d s" % ceili(reste)
	return "L'aube dans %d min" % ceili(reste / 60.0)


## [param heure] et [param aube], en secondes depuis le début de la nuit.
func montrer(heure: float, aube: float) -> void:
	var texte := en_clair(aube - heure)
	var part := snappedf(clampf(heure / maxf(aube, 1.0), 0.0, 1.0), 0.004)
	if texte == _texte.text and part == _part:
		return
	_part = part
	_texte.text = texte
	_texte.add_theme_color_override("font_color", NUIT.lerp(AUBE, _pres_de_l_aube()))
	_ligne.queue_redraw()


func texte() -> String:
	return _texte.text


func _pres_de_l_aube() -> float:
	return smoothstep(0.72, 0.95, _part)


func _dessiner() -> void:
	var y := 9.0
	var ici := 8.0 + _part * (LARGE - 26.0)
	var bout := Vector2(LARGE - 10.0, y)
	_ligne.draw_line(Vector2(2, y), Vector2(LARGE - 2, y), Color(0, 0, 0, 0.7), 5.0)
	_ligne.draw_line(Vector2(3, y), Vector2(LARGE - 3, y), Color(NUIT, 0.35), 2.0)
	_ligne.draw_line(Vector2(3, y), Vector2(ici, y), NUIT.lerp(AUBE, _pres_de_l_aube()), 3.0)
	# Le soleil, au bout : éteint, puis il chauffe.
	var soleil := AUBE.darkened(0.55 * (1.0 - _pres_de_l_aube()))
	_ligne.draw_circle(bout, 7.5, Color(0, 0, 0, 0.75))
	_ligne.draw_circle(bout, 5.0, soleil)
	for i in 8:
		var sens := Vector2.from_angle(i * TAU / 8.0)
		_ligne.draw_line(bout + sens * 6.0, bout + sens * 8.5, soleil, 1.5)
	# La lune, en croissant.
	if _part < 1.0:
		_ligne.draw_circle(Vector2(ici, y), 7.0, Color(0.02, 0.03, 0.05, 0.95))
		_ligne.draw_circle(Vector2(ici, y), 5.8, Color(0.88, 0.92, 1.0))
		_ligne.draw_circle(Vector2(ici + 2.6, y - 1.2), 4.6, Color(0.02, 0.03, 0.05))
