extends StaticBody3D
## =============================================================================
## piece_de_maison.gd — Le corps d'une pièce de la maison, quand elle peut se casser
## =============================================================================
## Posé par maison.gd si le système « maison_attaquee » est allumé. Un ennemi arrêté par
## elle la frappe (forcer()), et une charge la casse : elle répond comme un mur cassable
## (mur_cassable.gd). Ce qui arrive est décidé par maison_attaquee.gd.

const Plan := preload("res://scripts/plan_maison.gd")

var attaque: Node3D


func forcer(delta: float, ennemi: Node3D) -> bool:
	return attaque.forcer(get_meta("place"), delta, ennemi)


## Un sol ou un toit ne se frappe pas.
func est_perce() -> bool:
	return not get_meta("place").z in Plan.BORDS


func assez_large_pour_un_gros() -> bool:
	return true


func casse_ici(_point: Vector3) -> bool:
	return true


func encaisser(force: int, _point: Vector3, direction: Vector3) -> bool:
	return attaque.encaisser(get_meta("place"), force, direction)
