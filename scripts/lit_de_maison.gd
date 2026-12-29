extends StaticBody3D
## =============================================================================
## lit_de_maison.gd — Le lit de la maison : après une mort, on repart d'à côté
## =============================================================================
## Posé par maison.gd (système « lit_et_coffre »). retour_au_spawn.gd le cherche par son
## groupe. Le lit est contre un mur : on se lève du côté libre.

const Calques := preload("res://scripts/calques.gd")
const GROUPE := &"lit_de_maison"
const MODELE := "res://assets/maison/lit.glb"
## Un grand lit, resserré : il tient contre un mur en laissant la place de se lever.
const ECHELLE := Vector3(0.78, 0.9, 0.97)
const TAILLE := Vector3(1.17, 0.62, 1.98)
## Du milieu de la case au milieu du lit, et à l'endroit où l'on se lève.
const PLACE := Vector3(-0.42, 0.0, 0.0)
const COTE_LIBRE := Vector3(0.6, 0.05, 0.0)


func _ready() -> void:
	add_to_group(GROUPE)
	var modele: Node3D = load(MODELE).instantiate()
	modele.scale = ECHELLE
	modele.position = PLACE
	add_child(modele)
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = TAILLE
	forme.position = PLACE + Vector3.UP * TAILLE.y / 2.0
	add_child(forme)


func lever() -> Vector3:
	return to_global(COTE_LIBRE)
