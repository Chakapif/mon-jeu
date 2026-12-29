extends "res://scripts/panneau_metier.gd"
## Le dessin du geste du forgeron (geste_chauffe.gd) : la pièce prend la couleur du
## fer chaud, et une réglette montre où frapper.

const COULEURS_DU_FER := {
	0.0: Color("#2a2522"), 0.25: Color("#571408"), 0.45: Color("#ab240a"), 0.6: Color("#e4500d"),
	0.72: Color("#ff8f22"), 0.86: Color("#ffdc7a"), 1.0: Color("#fffaf0"),
}
const COTE := 66.0
const BORD := 24.0
const REGLETTE := 13.0

var _fer := Gradient.new()
var _bande := GradientTexture1D.new()
var _image: Texture2D


func _init(quel: RefCounted, cle: String) -> void:
	geste = quel
	essais = quel.coups()
	consigne = "Garde le clic droit pour chauffer, lâche à l'orange vif"
	_fer.offsets = PackedFloat32Array(COULEURS_DU_FER.keys())
	_fer.colors = PackedColorArray(COULEURS_DU_FER.values())
	_bande.gradient = _fer
	var icone := str(Catalogue.obtenir_objet(cle).get("icone", ""))
	if icone != "" and ResourceLoader.exists(icone):
		_image = load(icone)


func _dessiner(sur: Control) -> void:
	var chaleur: float = geste.chaleur
	var couleur := _fer.sample(chaleur)
	var centre := Vector2(sur.size.x / 2.0, COTE / 2.0)
	# La lueur : plusieurs disques très pâles, elle grandit avec la chaleur.
	for i in 6:
		sur.draw_circle(centre, COTE * (0.28 + 0.11 * i) * (0.6 + chaleur), Color(couleur, 0.10 * chaleur))
	if _image != null:
		var carre := Rect2(centre - Vector2.ONE * COTE / 2.0, Vector2.ONE * COTE)
		sur.draw_texture_rect(_image, Rect2(carre.position + Vector2(1.5, 2.5), carre.size), false, Color(0, 0, 0, 0.7))
		sur.draw_texture_rect(_image, carre, false, couleur.lightened(0.12))
	var y := COTE + 7.0
	var large := sur.size.x - 2.0 * BORD
	sur.draw_rect(Rect2(BORD - 2, y - 2, large + 4, REGLETTE + 4), Color("#0c0a09"))
	sur.draw_texture_rect(_bande, Rect2(BORD, y, large, REGLETTE), false)
	for bornes: Array in [geste.bonne, geste.parfaite]:
		var epais := 1.5 if bornes == geste.bonne else 3.0
		for borne: float in bornes:
			var x := BORD + large * borne
			sur.draw_line(Vector2(x, y - 5), Vector2(x, y + REGLETTE + 5), Color("#1a1208"), epais + 2.0)
			sur.draw_line(Vector2(x, y - 5), Vector2(x, y + REGLETTE + 5), Color("#fff0c8"), epais)
	var ici := BORD + large * chaleur
	sur.draw_colored_polygon(PackedVector2Array([Vector2(ici - 7, y - 11), Vector2(ici + 7, y - 11), Vector2(ici, y + 1)]), Color("#f4ead2"))
