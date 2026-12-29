extends "res://scripts/panneau_metier.gd"
## Le dessin du geste du graveur (geste_trace.gd) : un disque de pierre, neuf points, la
## rune qui s'allume, puis le trait du joueur. Le temps qui reste est le cercle du bord.

const COTE := 250.0
const RAYON := 96.0     # du centre à un point du tour
const PIERRE := Color("#26282b")
const CREUX := Color("#111214")
const FAUTE := Color("#d8512a")

var _couleur: Color


func _init(quel: RefCounted, couleur: Color) -> void:
	geste = quel
	_couleur = couleur
	taille = Vector2(COTE, COTE)
	consigne = "Regarde bien la rune"


func _process(delta: float) -> void:
	super(delta)
	if geste.en_pause():
		_ligne.text = "Une rune pure" if geste.notes[-1] == "parfaite" else "La rune tient" if geste.notes[-1] == "bonne" else "La pierre se fend"
	elif not geste.en_lecon():
		_ligne.text = "Refais-la d'un trait, le clic droit tenu"


## La souris dans le repère de la rune : 1 est la distance du centre au tour.
func dans_la_rune(ecran: Vector2) -> Vector2:
	return (_dessin.get_global_transform().affine_inverse() * ecran - _dessin.size / 2.0) / RAYON


func _dessiner(sur: Control) -> void:
	var centre := sur.size / 2.0
	sur.draw_circle(centre, COTE * 0.49, CREUX)
	sur.draw_circle(centre, COTE * 0.47, PIERRE)
	sur.draw_arc(centre, COTE * 0.48, -PI / 2.0, -PI / 2.0 + TAU * geste.reste(), 72, Color(_couleur, 0.8), 3.0, true)
	for point in geste.POINTS:
		sur.draw_circle(centre + geste.place(point) * RAYON, 7.0, CREUX)
		sur.draw_circle(centre + geste.place(point) * RAYON, 3.5, Color("#6b665c"))
	var faits: int = geste.montres if geste.en_lecon() else geste.passes
	var lignes := PackedVector2Array()
	for i in mini(faits, geste.rune.size()):
		lignes.append(centre + geste.place(geste.rune[i]) * RAYON)
	if not geste.en_lecon() and geste.main() != Vector2.INF and not geste.en_pause():
		if not lignes.is_empty():
			lignes.append(centre + geste.main() * RAYON)
	_graver(sur, lignes)
	if geste.mauvais >= 0:
		sur.draw_circle(centre + geste.place(geste.mauvais) * RAYON, 11.0, FAUTE)


# Trois passes, de la lueur large au cœur clair : une entaille allumée.
func _graver(sur: Control, lignes: PackedVector2Array) -> void:
	if lignes.size() == 1:
		sur.draw_circle(lignes[0], 9.0, Color(_couleur, 0.6))
	if lignes.size() < 2:
		return
	for passe: Array in [[16.0, 0.16], [8.0, 0.4], [3.0, 1.0]]:
		sur.draw_polyline(lignes, Color(_couleur.lightened(0.5) if passe[0] < 4.0 else _couleur, passe[1]), passe[0], true)
	for bout in lignes:
		sur.draw_circle(bout, 5.0, _couleur.lightened(0.3))
