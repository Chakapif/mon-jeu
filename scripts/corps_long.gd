extends RefCounted
## =============================================================================
## corps_long.gd — Ce qui tient hors d'un corps long, couché sur le sol
## =============================================================================
## Pour un gros ennemi (ennemi.gd) qui sait dire axe_visee(), distance_bord() et
## avant(). Le héros et les ennemis ordinaires n'ont pas de choc avec lui : un
## corps rond les écraserait par le dessus. Ils sont sortis à plat.
## Même règle que Cethiel (boss.gd), qui garde la sienne.

const Bulle := preload("res://scripts/bulle_monde.gd")
const MARGE := 0.4          # m entre un corps et le bord du gros
const VITESSE_HEROS := 14.0  # m/s : plus vite qu'il ne marche
const VITESSE_ENNEMIS := 8.0


## Distance à plat de [param point] à un corps en forme de gélule.
static func distance_bord(axe: PackedVector3Array, rayon: float, point: Vector3) -> float:
	return _proche(axe, point).distance_to(Vector2(point.x, point.z)) - rayon


## Sort [param heros] du corps, par le flanc le plus proche, ou par un autre côté
## si un mur le retient.
static func ecarter(gros: Node3D, heros: CharacterBody3D, delta: float) -> void:
	var manque := _manque(gros, heros)
	if manque <= 0.0:
		return
	var dehors := _dehors(gros, heros)
	var devant: Vector3 = gros.avant()
	var pas := minf(manque, VITESSE_HEROS * delta)
	for direction: Vector3 in [dehors, -dehors, devant, -devant]:
		var depart := heros.global_position
		glisser(heros, direction * pas)
		if heros.global_position.distance_to(depart) > pas * 0.5:
			return


## Sort les autres ennemis du corps, sans que lui bouge. Un ennemi à l'arrêt (un boss en
## coulisses) n'est plus dans le monde physique : rien à pousser.
static func degager(gros: Node3D, delta: float) -> void:
	for autre: Node in gros.get_tree().get_nodes_in_group("ennemis"):
		var corps := autre as CharacterBody3D
		if corps == null or corps == gros or not corps.can_process() or not corps.est_vivant() \
				or corps.get_parent() == gros or Bulle.distance_a_plat(gros.global_position, corps.global_position) > 10.0:
			continue
		var manque := _manque(gros, corps)
		if manque > 0.0:
			corps.move_and_collide(_dehors(gros, corps) * minf(manque, VITESSE_ENNEMIS * delta))


## Avance de [param pas] ; contre un obstacle, le longe.
static func glisser(corps: CharacterBody3D, pas: Vector3) -> void:
	var choc := corps.move_and_collide(pas)
	if choc != null:
		corps.move_and_collide(choc.get_remainder().slide(choc.get_normal()))


# De combien il est entré ; au-dessus ou loin en dessous, il ne gêne pas.
static func _manque(gros: Node3D, corps: Node3D) -> float:
	var haut := corps.global_position.y - gros.global_position.y
	if haut < -2.0 or haut > gros.hauteur_visee:
		return 0.0
	return MARGE - gros.distance_bord(corps.global_position)


static func _dehors(gros: Node3D, corps: Node3D) -> Vector3:
	var ici := Vector2(corps.global_position.x, corps.global_position.z)
	var ecart := ici - _proche(gros.axe_visee(), corps.global_position)
	if ecart.length() < 0.05:  # sur l'axe : par le côté
		return (gros.avant() as Vector3).cross(Vector3.UP).normalized()
	ecart = ecart.normalized()
	return Vector3(ecart.x, 0.0, ecart.y)


static func _proche(axe: PackedVector3Array, point: Vector3) -> Vector2:
	return Geometry2D.get_closest_point_to_segment(Vector2(point.x, point.z),
		Vector2(axe[0].x, axe[0].z), Vector2(axe[1].x, axe[1].z))
