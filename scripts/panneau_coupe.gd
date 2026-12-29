extends "res://scripts/panneau_metier.gd"
## Le dessin du geste de l'équarrisseur (geste_coupe.gd) : l'os, sa jointure, la lame.
## La couleur de l'os dit ce qu'il donne.

const TEINTES := {
	"os_long": [Color("#cfc2a3"), Color("#7d7058")],
	"os_calcine": [Color("#4a3d35"), Color("#e0672c")],
	"os_foudroye": [Color("#aeb8c2"), Color("#6fbcff")],
	"crane_intact": [Color("#e4dabd"), Color("#8d8064")],
}  # matière -> [os, fêlures]
const BORD := 34.0
const EPAISSEUR := 11.0

var _os: Color
var _felure: Color


func _init(quel: RefCounted, matiere: String) -> void:
	geste = quel
	essais = quel.coupes
	consigne = "Clic droit quand la lame passe sur la jointure"
	_os = TEINTES.get(matiere, TEINTES["os_long"])[0]
	_felure = TEINTES.get(matiere, TEINTES["os_long"])[1]


func _dessiner(sur: Control) -> void:
	var large := sur.size.x - 2.0 * BORD
	var y := 58.0
	var en_x := func(part: float) -> float: return BORD + large * part
	# L'os : un fût plus fin au milieu, deux têtes à chaque bout.
	var haut := PackedVector2Array()
	var bas := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var demi := EPAISSEUR * (0.72 + 0.5 * pow(absf(t - 0.5) * 2.0, 3.0))
		haut.append(Vector2(en_x.call(t), y - demi))
		bas.append(Vector2(en_x.call(t), y + demi))
	bas.reverse()
	for tete: Vector2 in [Vector2(BORD - 2, y - 9), Vector2(BORD - 2, y + 9),
			Vector2(sur.size.x - BORD + 2, y - 8), Vector2(sur.size.x - BORD + 2, y + 10)]:
		sur.draw_circle(tete + Vector2(0, 2), 13.0, _os.darkened(0.45), true, -1.0, true)
		sur.draw_circle(tete, 12.0, _os, true, -1.0, true)
	var teintes := PackedColorArray()
	for i in haut.size():
		teintes.append(_os.lightened(0.12))
	for i in bas.size():
		teintes.append(_os.darkened(0.5))
	sur.draw_polygon(haut + bas, teintes)
	for i in 6:  # fêlures le long du fût, toujours les mêmes
		var x: float = en_x.call(0.1 + i * 0.155)
		sur.draw_polyline(PackedVector2Array([Vector2(x, y - 5 + i % 3), Vector2(x + 11, y - 1), Vector2(x + 24, y - 4 + i % 4)]),
			Color(_felure, 0.55), 1.0, true)
	# La jointure : large et pâle, puis étroite et vive au centre.
	var milieu: float = en_x.call(geste.jointure)
	for bande: Array in [[geste.demi_bonne, 0.28], [geste.demi_parfaite, 0.75]]:
		var demi: float = bande[0] * large
		sur.draw_rect(Rect2(milieu - demi, y - EPAISSEUR - 5.0, 2.0 * demi, 2.0 * EPAISSEUR + 10.0), Color(1.0, 0.86, 0.55, bande[1]))
	sur.draw_polyline(PackedVector2Array([Vector2(milieu - 2, y - 13), Vector2(milieu + 3, y - 4), Vector2(milieu - 3, y + 4),
		Vector2(milieu + 2, y + 13)]), Color("#3a2a1c"), 2.0, true)
	_dessiner_la_lame(sur, en_x.call(geste.lame), y - 14.0 + (13.0 if geste.en_pause() else 0.0))


# La pointe en bas ; plantée dans l'os quand on vient de trancher.
func _dessiner_la_lame(sur: Control, x: float, y: float) -> void:
	var clair := Color("#dfe4e8")
	var sombre := Color("#6b737c")
	sur.draw_polygon(PackedVector2Array([Vector2(x - 6, y - 32), Vector2(x, y - 34), Vector2(x, y), Vector2(x - 5, y - 9)]),
		PackedColorArray([sombre, sombre, clair, clair]))
	sur.draw_polygon(PackedVector2Array([Vector2(x, y - 34), Vector2(x + 6, y - 32), Vector2(x + 5, y - 9), Vector2(x, y)]),
		PackedColorArray([sombre.darkened(0.3), sombre.darkened(0.3), sombre, clair]))
	sur.draw_rect(Rect2(x - 9, y - 37, 18, 4), Color("#5b4a2f"))
	sur.draw_rect(Rect2(x - 3, y - 44, 6, 8), Color("#33251a"))
