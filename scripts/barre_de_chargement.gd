extends VBoxContainer
## =============================================================================
## barre_de_chargement.gd — « Chargement… », et une barre qui avance
## =============================================================================
## Au milieu de l'écran d'accueil (accueil.gd), puis de l'écran noir (prechauffage.gd).

var _barre := ProgressBar.new()


func _init(titre := "") -> void:
	name = "Barre"
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 12)
	if titre != "":
		var texte := Label.new()
		texte.text = titre
		texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(texte)
	_barre.custom_minimum_size = Vector2(360.0, 10.0)
	_barre.max_value = 1.0
	_barre.step = 0.0
	_barre.show_percentage = false
	add_child(_barre)


## [param part] : de 0 à 1. Elle ne recule jamais.
func avancer(part: float) -> void:
	_barre.value = maxf(_barre.value, part)


func part() -> float:
	return _barre.value
