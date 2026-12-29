extends Node3D
## =============================================================================
## arene_vide.gd — Une arène de pierre à la dérive, sans personne
## =============================================================================
## Le premier monde derrière le portail du sorcier : un rond de dalles de 25 m, douze
## pierres levées au bord, le vide autour. C'est là que se branche un boss : son repère
## « Boss » est au milieu, « Arrivee » et « Retour » d'un même côté (passage_monde.gd).
##     retenir()     le combat commence, le portail de retour s'éteint, jusqu'à liberer()
## La forme vient d'outils/arene_vide.py.

const Calques := preload("res://scripts/calques.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const MODELE := preload("res://assets/lieux/arene_vide/arene_vide.glb")
const RAYON := 23.6       # m : au-delà, les dalles manquent
const LEVEES := 12
const LEVEES_A := 22.6

var _retient := false


func _ready() -> void:
	var modele: Node3D = MODELE.instantiate()
	add_child(modele)
	Matieres.habiller(modele)
	var sol := StaticBody3D.new()
	sol.collision_layer = Calques.DECOR
	sol.collision_mask = 0
	add_child(sol)
	_forme(sol, RAYON, 3.0, Vector3(0.0, -1.5, 0.0))
	for i in LEVEES:
		var angle := i * TAU / LEVEES
		_forme(sol, 0.95, 5.0, Vector3(cos(angle) * LEVEES_A, 2.5, sin(angle) * LEVEES_A))


func _forme(corps: StaticBody3D, rayon: float, haut: float, ou: Vector3) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = rayon
	forme.shape.height = haut
	forme.position = ou
	corps.add_child(forme)


# --- Pour le boss ---------------------------------------------------------------------

## Le combat commence : on ne repart plus.
func retenir() -> void:
	_retient = true


func liberer() -> void:
	_retient = false


func retour_permis() -> bool:
	return not _retient
