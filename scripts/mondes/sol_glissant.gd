extends RefCounted
## =============================================================================
## sol_glissant.gd — Sur la glace vive, ce qui est poussé va plus loin
## =============================================================================
## Marcher, courir et dasher ne changent pas : seule la distance d'une poussée est
## multipliée (controles_ennemi.gd pour un ennemi, bousculade.gd pour le héros).
## Un monde qui a un tel sol entre dans GROUPE et donne :
##   glisse_a(point: Vector3) -> float   le facteur à cet endroit (1 : rien)
## Aucune des trois cartes n'en a : le facteur y vaut toujours 1.

const GROUPE := &"sols_glissants"


static func facteur(corps: Node3D) -> float:
	for sol in corps.get_tree().get_nodes_in_group(GROUPE):
		var ici: float = sol.glisse_a(corps.global_position)
		if ici != 1.0:
			return ici
	return 1.0
