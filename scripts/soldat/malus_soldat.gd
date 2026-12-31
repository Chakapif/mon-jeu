extends Control
## =============================================================================
## malus_soldat.gd — « Vous n'avez rien à faire là ! » : le malus du Soldat du futur
## =============================================================================
## Une case carrée en haut à droite, à gauche de la minimap, sur la ligne des malus (la
## seconde ; la première est aux bonus), avec un bord rouge. Le temps qui reste dessous, rien
## tant qu'il est permanent. Au survol : le nom, la phrase, l'effet. Le nombre se lit dans
## « fragile.part_recue » (soldat_du_futur.json). Il ne fait que montrer : soldat_du_futur.gd
## dit quand il est là et combien de temps il reste.

const TAILLE := 40.0
const ECART := 6.0
const LIGNE := 16.0  # le temps écrit sous une case
const ROUGE := Color(0.85, 0.16, 0.12)

var _soldat: Node
var _case: Panel
var _reste: Label
var _grand: Label


func _init(soldat: Node) -> void:
	name = "MalusDuSoldat"
	_soldat = soldat
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	var fiche: Dictionary = _soldat.reglages["malus"]
	_case = Panel.new()
	_case.name = "Case"
	_case.size = Vector2(TAILLE, TAILLE)
	_case.mouse_filter = Control.MOUSE_FILTER_PASS
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.05, 0.04, 0.04, 0.75)
	fond.border_color = ROUGE
	fond.set_border_width_all(2)
	fond.set_corner_radius_all(3)
	_case.add_theme_stylebox_override("panel", fond)
	_case.tooltip_text = "\n".join(lignes())
	add_child(_case)
	var icone := TextureRect.new()
	icone.texture = load(fiche["icone"])
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case.add_child(icone)
	_reste = _etiquette(12)
	_reste.size = Vector2(TAILLE + 20.0, LIGNE)
	add_child(_reste)
	_grand = _etiquette(40)
	_grand.text = fiche["nom"]
	_grand.add_theme_color_override("font_color", Color(1.0, 0.85, 0.8))
	_grand.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_grand.visible = false
	add_child(_grand)


func _etiquette(taille: int) -> Label:
	var etiquette := Label.new()
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	etiquette.add_theme_constant_override("outline_size", 4 if taille < 20 else 8)
	return etiquette


## Le nom, la phrase, puis chaque effet, les nombres tirés des réglages.
func lignes() -> Array[String]:
	var fiche: Dictionary = _soldat.reglages["malus"]
	var plus := roundi((float(_soldat.reglages["fragile"]["part_recue"]) - 1.0) * 100.0)
	var meteorites: Dictionary = _soldat.reglages["meteorites"]
	return [str(fiche["nom"]), str(fiche["phrase"]), str(fiche["degats"]) % plus,
		str(fiche["meteorites"]) % [roundi((float(meteorites["plus_souvent"]) - 1.0) * 100.0), roundi((float(meteorites["plus_pres"]) - 1.0) * 100.0)]]


## [param reste] : secondes avant qu'il parte ; INF tant qu'il est permanent.
func montrer(oui: bool, reste := INF) -> void:
	visible = oui
	if not oui:
		return
	_reste.text = "" if reste == INF else "%.1f s" % reste
	_placer()


## Une fois, quand on devient le Soldat : le nom en grand, qui s'efface.
func annoncer() -> void:
	_grand.visible = true
	_grand.modulate.a = 1.0
	_grand.position.y = size.y * 0.22
	_grand.position.x = (size.x - _grand.get_combined_minimum_size().x) / 2.0
	_grand.size.x = _grand.get_combined_minimum_size().x
	var fondu := _grand.create_tween()
	fondu.tween_interval(float(_soldat.reglages["malus"]["annonce_s"]))
	fondu.tween_property(_grand, "modulate:a", 0.0, 0.8)
	fondu.tween_callback(_grand.hide)


# À gauche de la minimap, sur la seconde ligne ; sans elle, dans le coin.
func _placer() -> void:
	var zone := get_tree().get_first_node_in_group("zone_minimap") as Control
	var droite := size.x - ECART
	var haut := ECART
	if zone != null and zone.is_visible_in_tree():
		var cadre := zone.get_global_rect()
		droite = cadre.position.x - ECART
		haut = cadre.position.y
	_case.position = Vector2(droite - TAILLE, haut + TAILLE + LIGNE + ECART)
	_reste.position = _case.position + Vector2(-10.0, TAILLE)
