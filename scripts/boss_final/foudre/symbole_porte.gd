extends Node3D
## =============================================================================
## symbole_porte.gd — Le signe électronique d'une porte logique, gravé dans la pierre
## =============================================================================
## Les formes classiques des schémas (américaines), debout : le courant entre par les
## traits du bas et sort par celui du haut. Un petit rond avant la sortie : elle est
## inversée. Ni texte, ni aide, ni réponse : c'est au joueur de réfléchir.
## Une seule entrée : NON. Deux : celle de gauche, puis celle de droite.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")

## Largeur et hauteur, pour une échelle de 1.
const TAILLE := Vector2(1.7, 2.36)
## À gauche et à droite du milieu : les traits d'entrée.
const ENTREE_X := 0.38
const ROND := 0.19
const TRAIT := 0.075
## Le corps de chaque porte, et si sa sortie est inversée.
const FIGURES := {
	Logique.NON: ["triangle", true],
	"ou": ["pointe", false],
	"et": ["dome", false],
	"non_et": ["dome", true],
	"non_ou": ["pointe", true],
	"ou_exclusif": ["pointe_double", false],
	"egal": ["pointe_double", true],
}

var nom := ""

var _echelle := 1.0


func _init(le_nom: String, echelle := 1.0) -> void:
	nom = le_nom
	_echelle = echelle


func _ready() -> void:
	var agrandi := Transform2D.IDENTITY.scaled(Vector2.ONE * _echelle)
	add_child(Formes.gravure(traits(nom).map(func(un_trait: PackedVector2Array) -> PackedVector2Array:
		return agrandi * un_trait), TRAIT * _echelle, Formes.couleur("case")))


func taille() -> Vector2:
	return TAILLE * _echelle


## Où arrive le fil d'une entrée (0 : gauche ou seule, 1 : droite), depuis le milieu.
func pied(cote: int) -> Vector2:
	return Vector2(0.0 if nom == Logique.NON else (cote * 2 - 1) * ENTREE_X, -TAILLE.y / 2.0) * _echelle


## Les traits du dessin, y vers le haut. Un trait fermé finit où il commence.
static func traits(le_nom: String) -> Array:
	var dessin := []
	var figure: String = FIGURES[le_nom][0]
	var sommet := 0.6
	var pieds := -0.7  # où les entrées rejoignent le corps
	match figure:
		"triangle":
			dessin.append(PackedVector2Array([Vector2(-0.7, -0.7), Vector2(0.7, -0.7), Vector2(0.0, 0.6), Vector2(-0.7, -0.7)]))
		"dome":
			sommet = 0.7
			var dome := PackedVector2Array([Vector2(-0.7, 0.0), Vector2(-0.7, -0.7), Vector2(0.7, -0.7)])
			dome.append_array(_arc(Vector2.ZERO, 0.7, 0.0, PI))
			dessin.append(dome)
		_:
			sommet = 0.75
			pieds = -0.577
			var creux := _courbe(Vector2(-0.75, -0.8), Vector2(0.0, -0.2), Vector2(0.75, -0.8))
			var pointe := creux.duplicate()
			pointe.append_array(_courbe(Vector2(0.75, -0.8), Vector2(0.75, 0.15), Vector2(0.0, 0.75)).slice(1))
			pointe.append_array(_courbe(Vector2(0.0, 0.75), Vector2(-0.75, 0.15), Vector2(-0.75, -0.8)).slice(1))
			dessin.append(pointe)
			if figure == "pointe_double":
				pieds -= 0.26
				dessin.append(Transform2D(0.0, Vector2(0.0, -0.26)) * creux)
	if FIGURES[le_nom][1]:
		dessin.append(_arc(Vector2(0.0, sommet + ROND), ROND, -PI / 2.0, PI * 1.5))
		sommet += 2.0 * ROND
	dessin.append(PackedVector2Array([Vector2(0.0, sommet), Vector2(0.0, TAILLE.y / 2.0)]))
	for x: float in ([0.0] if le_nom == Logique.NON else [-ENTREE_X, ENTREE_X]):
		dessin.append(PackedVector2Array([Vector2(x, -TAILLE.y / 2.0), Vector2(x, pieds)]))
	return dessin


static func _arc(centre: Vector2, rayon: float, depuis: float, vers: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 25:
		points.append(centre + Vector2.from_angle(lerpf(depuis, vers, i / 24.0)) * rayon)
	return points


static func _courbe(depuis: Vector2, par: Vector2, vers: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		points.append(depuis.lerp(par, t).lerp(par.lerp(vers, t), t))
	return points
