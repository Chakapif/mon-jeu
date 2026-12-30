extends RefCounted
## =============================================================================
## mur_entre.gd — Un coup de près ne passe pas à travers un mur, une porte ou une herse
## =============================================================================
##     if not MurEntre.arrete(ennemi, heros): ...le coup porte
## Une distance ne suffit pas : devant une porte fermée, une brute de trois mètres touche le
## sol de l'autre côté. Deux regards, à la poitrine et à la tête : un muret, un buisson ou une
## marche ne protègent pas. Un personnage ou un arbre n'arrête rien.
## Système « murs_arretent_les_coups » : éteint, rien ne change. Coût : deux rayons par coup, et
## par pas pour celui qui est déjà à portée.

const Calques := preload("res://scripts/calques.gd")
const SYSTEME := "murs_arretent_les_coups"
const HAUTEURS := [1.0, 1.6]  # m au-dessus des pieds


## Vrai si un décor plein sépare [param attaquant] de [param heros].
static func arrete(attaquant: Node3D, heros: Node3D) -> bool:
	if not Catalogue.systeme_actif(SYSTEME):
		return false
	var exclus: Array[RID] = []
	for corps: Node in [attaquant] + attaquant.get_tree().get_nodes_in_group("joueur"):  # le héros est sur le calque du décor
		if corps is CollisionObject3D:
			exclus.append(corps.get_rid())
	var espace := attaquant.get_world_3d().direct_space_state
	for haut: float in HAUTEURS:
		var rayon := PhysicsRayQueryParameters3D.create(attaquant.global_position + Vector3.UP * haut,
			heros.global_position + Vector3.UP * haut, Calques.DECOR, exclus)
		if espace.intersect_ray(rayon).is_empty():
			return false
	return true
