extends RefCounted
## =============================================================================
## arrivee_teleportation.gd — Où mène une téléportation, et y a-t-il un sol ?
## =============================================================================
## Commun aux styles de Jeanzantest (pouvoirs.gd) et à l'arbre de talents de la carte
## d'essai (sorts_talents.gd). Ne déplace personne : il répond, l'appelant agit.

const Calques := preload("res://scripts/calques.gd")
const NIVEAU_EAU := -0.55
## Au-dessus et au-dessous des pieds, jusqu'où chercher le sol.
const MONTEE := 1.2
const DESCENTE := 2.5
## Une pente plus raide n'est pas un sol (composante verticale de sa normale).
const PENTE_MIN := 0.6


## Pas à pas, en suivant le sol. Un mur, un arbre, un vide, une pente trop raide ou
## l'eau l'arrêtent juste avant.
static func chercher(joueur: CharacterBody3D, direction: Vector3, distance: float) -> Vector3:
	var espace := joueur.get_world_3d().direct_space_state
	var exclus: Array[RID] = [joueur.get_rid()]
	var obstacles := (joueur.collision_mask | Calques.OBSTACLES | Calques.FEU) & ~Calques.PERSONNAGES
	var ici := joueur.global_position
	var dans_l_eau := ici.y < NIVEAU_EAU
	var fait := 0.0
	while fait < distance:
		var pas := minf(0.5, distance - fait)
		for hauteur in [0.5, 1.5]:
			var depuis: Vector3 = ici + Vector3.UP * hauteur
			var vue := PhysicsRayQueryParameters3D.create(depuis, depuis + direction * (pas + 0.45), obstacles, exclus)
			if not espace.intersect_ray(vue).is_empty():
				return ici
		var suivant := ici + direction * pas
		var sol := sol_sous(joueur, suivant)
		if sol.is_empty() or sol.normal.y < PENTE_MIN or (sol.position.y < NIVEAU_EAU and not dans_l_eau):
			return ici
		ici = Vector3(suivant.x, sol.position.y + 0.02, suivant.z)
		fait += pas
	return ici


## Le sol sous [param point] (le résultat du rayon), {} s'il n'y en a pas à portée de pas.
static func sol_sous(joueur: CharacterBody3D, point: Vector3, descente := DESCENTE) -> Dictionary:
	return joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * MONTEE, point + Vector3.DOWN * descente, Calques.DECOR, [joueur.get_rid()]))
