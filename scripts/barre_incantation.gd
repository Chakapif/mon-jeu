extends CanvasLayer
## La barre d'incantation : elle se remplit pendant qu'un sort se prépare
## (capacités avec "incantation_s", voir combat_joueur.gd). Aucun texte.

var barre := ProgressBar.new()


func _ready() -> void:
	name = "BarreIncantation"
	barre.show_percentage = false
	barre.max_value = 1.0
	barre.step = 0.0
	barre.mouse_filter = Control.MOUSE_FILTER_IGNORE  # les clics passent
	barre.anchor_left = 0.5
	barre.anchor_right = 0.5
	barre.anchor_top = 1.0
	barre.anchor_bottom = 1.0
	barre.offset_left = -120.0
	barre.offset_right = 120.0
	barre.offset_top = -170.0
	barre.offset_bottom = -156.0
	add_child(barre)
	montrer(-1.0)


## [param part] : de 0 à 1 ; négative, la barre disparaît.
func montrer(part: float) -> void:
	barre.visible = part >= 0.0
	barre.value = clampf(part, 0.0, 1.0)
