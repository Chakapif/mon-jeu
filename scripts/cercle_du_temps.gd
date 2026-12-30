extends Control
## Un cercle qui se vide : ce qu'il reste d'un temps compté. Posé sur une touche allumée par
## emplacement_sort.gd (quatre_coups.gd).

const OR := Color(1.0, 0.8, 0.25)
const FOND := Color(0.0, 0.0, 0.0, 0.6)
const EPAISSEUR := 5.0
const CONTOUR := 3.0

## De 1 (tout le temps) à 0 (fini, caché).
var part := 0.0:
	set(valeur):
		if valeur == part:
			return
		part = valeur
		visible = part > 0.0
		queue_redraw()


func _init() -> void:
	name = "CercleDuTemps"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


# Il part du haut et se vide dans le sens des aiguilles d'une montre.
func _draw() -> void:
	var rayon := (minf(size.x, size.y) - EPAISSEUR) / 2.0 - CONTOUR
	draw_arc(size / 2.0, rayon, 0.0, TAU, 48, FOND, EPAISSEUR + CONTOUR, true)
	draw_arc(size / 2.0, rayon, -PI / 2.0 - TAU * part, -PI / 2.0, 48, OR, EPAISSEUR, true)
