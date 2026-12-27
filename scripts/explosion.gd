extends RefCounted
## =========================================================================
## explosion.gd — Dégâts de zone et ligne de vue (sorts)
## =========================================================================
## Ne connaît pas le lanceur : on lui dit quel camp toucher. Le joueur vise le
## groupe "ennemis" ; un squelette mage viserait le groupe "joueur", et ne
## blesserait donc pas les siens. Dégâts seulement, aucun effet durable.

const Effets := preload("res://scripts/effets_sorts.gd")
const Calques := preload("res://scripts/calques.gd")

## Hauteur, au-dessus des pieds, du point visé sur une cible.
const HAUTEUR_CORPS := Vector3(0.0, 1.0, 0.0)


## Blesse les vivants du groupe [param groupe_cibles] à moins de [param rayon]
## de [param centre] et qu'aucun mur n'en sépare. [param epargne] : celui que le
## projectile a touché de plein fouet, déjà servi. [param monde] reçoit l'effet
## visuel.
static func declencher(monde: Node3D, centre: Vector3, rayon: float, degats: int,
		groupe_cibles: String, epargne: Node = null, chemin_effet := "") -> void:
	Effets.explosion(monde, centre, rayon, chemin_effet)
	for cible in monde.get_tree().get_nodes_in_group(groupe_cibles):
		if cible == epargne:
			continue
		var corps: Vector3 = cible.global_position + HAUTEUR_CORPS
		var epaisseur := 0.0
		if cible.has_method("distance_bord"):
			epaisseur = Vector2(corps.x - centre.x, corps.z - centre.z).length() - cible.distance_bord(centre)
		if corps.distance_to(centre) - epaisseur <= rayon and voit(monde, centre, corps, cible):
			blesser(cible, degats)


## Vrai si aucun mur ni arbre ne sépare les deux points. [param cible] ne compte pas
## comme obstacle.
static func voit(monde: Node3D, depuis: Vector3, vers: Vector3, cible: Node = null) -> bool:
	return obstacle(monde, depuis, vers, cible).is_empty()


## Premier mur ou arbre entre les deux points ({} s'il n'y en a pas).
static func obstacle(monde: Node3D, depuis: Vector3, vers: Vector3, cible: Node = null) -> Dictionary:
	# Le joueur est sur le calque du décor : il est retiré des obstacles.
	var exclus: Array[RID] = []
	for joueur in monde.get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	if cible is CollisionObject3D:
		exclus.append(cible.get_rid())
	var requete := PhysicsRayQueryParameters3D.create(depuis, vers, Calques.OBSTACLES, exclus)
	return monde.get_world_3d().direct_space_state.intersect_ray(requete)


static func blesser(cible: Node, degats: int) -> void:
	if cible.has_method("subir_degats"):
		cible.subir_degats(degats)
	elif cible.is_in_group("joueur"):
		var combat := cible.get_node_or_null("CombatJoueur")
		if combat != null:
			combat.recevoir_degats(degats)
