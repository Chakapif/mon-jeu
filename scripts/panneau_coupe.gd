extends "res://scripts/panneau_metier.gd"
## Le dessin du dépeçage : l'os, et la réglette qui se remplit. Rien n'y bouge d'autre :
## une lame qui glisserait ferait croire qu'il faut cliquer.
## La couleur de l'os dit ce qu'il donne.

const TEINTES := {
	"os_long": [Color("#cfc2a3"), Color("#7d7058")],
	"os_calcine": [Color("#4a3d35"), Color("#e0672c")],
	"os_foudroye": [Color("#aeb8c2"), Color("#6fbcff")],
	"crane_intact": [Color("#e4dabd"), Color("#8d8064")],
}  # matière -> [os, fêlures]
const LONG := 230.0  # de l'os dessiné
const EPAISSEUR := 9.0

var _os: Color
var _felure: Color
var _bande := GradientTexture1D.new()


func _init(quel: RefCounted, matiere: String) -> void:
	geste = quel
	titre = "Dépeçage"
	_os = TEINTES.get(matiere, TEINTES["os_long"])[0]
	_felure = TEINTES.get(matiere, TEINTES["os_long"])[1]
	_bande.gradient = Gradient.new()
	_bande.gradient.colors = PackedColorArray([_os.darkened(0.55), _os])


func _dessiner(sur: Control) -> void:
	var gauche := (sur.size.x - LONG) / 2.0
	var y := 34.0
	# L'os : un fût plus fin au milieu, deux têtes à chaque bout.
	var haut := PackedVector2Array()
	var bas := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var demi := EPAISSEUR * (0.72 + 0.5 * pow(absf(t - 0.5) * 2.0, 3.0))
		haut.append(Vector2(gauche + LONG * t, y - demi))
		bas.append(Vector2(gauche + LONG * t, y + demi))
	bas.reverse()
	for tete: Vector2 in [Vector2(gauche - 2, y - 8), Vector2(gauche - 2, y + 8),
			Vector2(gauche + LONG + 2, y - 7), Vector2(gauche + LONG + 2, y + 9)]:
		sur.draw_circle(tete + Vector2(0, 2), 11.0, _os.darkened(0.45), true, -1.0, true)
		sur.draw_circle(tete, 10.0, _os, true, -1.0, true)
	var teintes := PackedColorArray()
	for i in haut.size():
		teintes.append(_os.lightened(0.12))
	for i in bas.size():
		teintes.append(_os.darkened(0.5))
	sur.draw_polygon(haut + bas, teintes)
	for i in 6:  # fêlures le long du fût, toujours les mêmes
		var x := gauche + LONG * (0.1 + i * 0.145)
		sur.draw_polyline(PackedVector2Array([Vector2(x, y - 4 + i % 3), Vector2(x + 9, y - 1), Vector2(x + 19, y - 3 + i % 4)]),
			Color(_felure, 0.55), 1.0, true)
	_dessiner_l_avancement(sur, 73.0, _bande)
