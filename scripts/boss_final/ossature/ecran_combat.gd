extends CanvasLayer
## =============================================================================
## ecran_combat.gd — Le peu qui s'écrit pendant le combat final : le temps, et une phrase
## =============================================================================
##   montrer_le_temps("Temps restant", 47.0)   à chaque pas ; INF ou moins de 0 : rien
##   dire("Trop lent : ...")                   en grand, puis elle s'efface
## Dans les dernières secondes le temps rougeoie et bat, une fois par seconde.
## Textes et nombres : « ecran » dans data/boss_final/ossature.json.

const BarreBoss := preload("res://scripts/barre_boss.gd")
const OR := Color("e8dcc0")
const BRAISE := Color("ff7a35")

var fiche: Dictionary
var _temps: Label
var _phrase: Label
var _fondu: Tween


func _init(reglage: Dictionary) -> void:
	name = "EcranCombat"
	layer = 4
	fiche = reglage
	_temps = _texte(26)
	_temps.offset_top = BarreBoss.HAUT
	_temps.offset_bottom = BarreBoss.HAUT + 40.0
	_temps.add_to_group(BarreBoss.GROUPE_DESSOUS)
	_phrase = _texte(44)
	_phrase.anchor_top = 0.3
	_phrase.anchor_bottom = 0.3


func _texte(taille: int) -> Label:
	var texte := Label.new()
	texte.anchor_right = 1.0
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texte.add_theme_font_size_override("font_size", taille)
	texte.add_theme_constant_override("outline_size", 8)
	texte.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.9))
	texte.modulate = OR
	texte.visible = false
	add_child(texte)
	return texte


## [param quoi] : ce que ce temps compte.
func montrer_le_temps(quoi: String, reste: float) -> void:
	_temps.visible = reste > 0.0 and is_finite(reste)
	if not _temps.visible:
		return
	var secondes := ceili(reste)
	_temps.text = "%s  %d:%02d" % [quoi, secondes / 60, secondes % 60]
	var presse := secondes <= int(fiche["bat_a_s"])
	# Plein à chaque nouvelle seconde, puis il retombe.
	var battement := pow(1.0 - (secondes - reste), 3.0) if presse else 0.0
	_temps.modulate = BRAISE.lerp(Color.WHITE, battement * 0.5) if presse else OR
	_temps.pivot_offset = _temps.size / 2.0
	_temps.scale = Vector2.ONE * ((1.25 if presse else 1.0) + battement * float(fiche["battement"]))


func temps_affiche() -> String:
	return _temps.text if _temps.visible else ""


func phrase_affichee() -> String:
	return _phrase.text if _phrase.visible else ""


## En grand, pour un moment. La suivante remplace celle-ci.
func dire(phrase: String) -> void:
	if phrase == "":
		return
	get_node("/root/Debug").noter("boss final", "à l'écran : « %s »" % phrase)
	if _fondu != null:
		_fondu.kill()
	_phrase.text = phrase
	_phrase.visible = true
	_phrase.modulate.a = 0.0
	_fondu = create_tween()
	_fondu.tween_property(_phrase, "modulate:a", 1.0, 0.25)
	_fondu.tween_interval(float(fiche["phrase_s"]))
	_fondu.tween_property(_phrase, "modulate:a", 0.0, 0.6)
	_fondu.tween_callback(_phrase.hide)
