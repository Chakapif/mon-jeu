extends RefCounted
## =========================================================================
## explosion.gd — Dégâts de zone et ligne de vue (sorts)
## =========================================================================
## Ne connaît pas le lanceur : on lui dit quel camp toucher. Le joueur vise le
## groupe "ennemis" ; un squelette mage viserait le groupe "joueur", et ne
## blesserait donc pas les siens. Dégâts seulement, aucun effet durable.

const Effets := preload("res://scripts/effets_sorts.gd")
const Calques := preload("res://scripts/calques.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")

## Hauteur, au-dessus des pieds, du point visé sur une cible.
const HAUTEUR_CORPS := Vector3(0.0, 1.0, 0.0)
## Hauteurs d'un corps sur pied : le haut de sa silhouette, et le point visé en
## second quand le sol cache le buste.
const TAILLE_CORPS := 2.0
const HAUTEUR_TETE := Vector3(0.0, 1.7, 0.0)


## Blesse les vivants du groupe [param groupe_cibles] à moins de [param rayon]
## de [param centre] et qu'aucun mur n'en sépare. [param epargne] : celui que le
## projectile a touché de plein fouet, déjà servi. [param monde] reçoit l'effet
## visuel. La distance se compte jusqu'au bord du corps. Renvoie les blessés,
## chacun sous la forme [nœud, distance, dégâts]. [param contre] : voir force_contre().
static func declencher(monde: Node3D, centre: Vector3, rayon: float, degats: int,
		groupe_cibles: String, epargne: Node = null, chemin_effet := "", contre := {}) -> Array:
	Effets.explosion(monde, centre, rayon, chemin_effet,
		"ennemi" if groupe_cibles == "joueur" else "joueur")
	return blesser_autour(monde, centre, rayon, degats, groupe_cibles, epargne, contre)


## La même sans l'effet visuel, pour qui montre le sien.
static func blesser_autour(monde: Node3D, centre: Vector3, rayon: float, degats: int,
		groupe_cibles: String, epargne: Node = null, contre := {}) -> Array:
	var blesses: Array = []
	for cible in monde.get_tree().get_nodes_in_group(groupe_cibles):
		if cible == epargne:
			continue
		var ecart := distance_au_corps(centre, cible)
		if ecart <= rayon and _exposee(monde, centre, cible):
			blesses.append([cible, ecart, blesser(cible, force_contre(cible, degats, contre), true, "", true)])
	return blesses


## La même pour ces [param cibles]-là, [param nombre] au plus : les plus proches du centre
## d'abord. Une cible à l'abri ne prend la place de personne.
static func blesser_les_plus_proches(monde: Node3D, centre: Vector3, rayon: float, degats: int,
		cibles: Array, nombre: int, contre := {}) -> Array:
	var ecarts := {}
	for cible: Node3D in cibles:
		var ecart := distance_au_corps(centre, cible)
		if ecart <= rayon and _exposee(monde, centre, cible):
			ecarts[cible] = ecart
	var proches := ecarts.keys()
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return ecarts[a] < ecarts[b])
	return proches.slice(0, nombre).map(func(cible: Node3D) -> Array:
		return [cible, ecarts[cible], blesser(cible, force_contre(cible, degats, contre), true, "", true)])


# Aucun mur ne la cache, au moins par la tête.
static func _exposee(monde: Node3D, centre: Vector3, cible: Node3D) -> bool:
	var pieds := cible.global_position
	return voit(monde, centre, pieds + HAUTEUR_CORPS, cible) or voit(monde, centre, pieds + HAUTEUR_TETE, cible)


## [param degats] contre cette cible-là. [param contre] : ce que le lanceur fait de plus
## à chaque famille d'ennemis, {} pour rien (Styles.contre).
static func force_contre(cible: Node, degats: int, contre: Dictionary) -> int:
	if contre.is_empty() or cible.get("donnees") == null or cible.get("sans_contre") == true:
		return degats
	return roundi(degats * float(contre.get(cible.donnees.get("famille", ""), 1.0)))


## Distance d'un point au bord du corps de [param cible]. Sans "distance_bord"
## (le joueur), au buste.
static func distance_au_corps(point: Vector3, cible: Node3D) -> float:
	var pieds := cible.global_position
	if not cible.has_method("distance_bord"):
		return point.distance_to(pieds + HAUTEUR_CORPS)
	var a_plat: float = maxf(cible.distance_bord(point), 0.0)
	var en_hauteur := point.y - clampf(point.y, pieds.y, pieds.y + TAILLE_CORPS)
	return Vector2(a_plat, en_hauteur).length()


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


## Renvoie la force du coup : plus que [param degats] s'il est critique.
## [param critiquable] : faux quand le coup ne vient pas du héros (une météorite).
## [param cause] : ce que dira l'écran de fin si le héros en meurt.
## [param en_zone] : voir CoupDonne.porter().
static func blesser(cible: Node, degats: int, critiquable := true, cause := "", en_zone := false) -> int:
	if cible.has_method("subir_degats"):
		return CoupDonne.porter(cible, degats, critiquable, en_zone)
	if cible.is_in_group("joueur"):
		var combat := cible.get_node_or_null("CombatJoueur")
		if combat != null:
			combat.recevoir_degats(degats, false, cause)
	return degats
