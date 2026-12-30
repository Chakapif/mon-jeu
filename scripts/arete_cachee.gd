extends RefCounted
## =============================================================================
## arete_cachee.gd — Un corps qui pousse et n'avance plus, sans aucun mur
## =============================================================================
## Quand un CharacterBody3D arrive pile sur l'arête d'un socle ou d'un triangle du terrain,
## Godot 4.8 l'arrête et ne lui signale que le sol : pas de mur, donc rien à longer, et il
## pousse sans fin. Vu à la porte ouest du château, environ une poursuite sur quinze.
## Le remède : un pas en arrière, un peu de travers, et il l'aborde autrement.
##
##     if AreteCachee.retient(corps): direction = AreteCachee.degagement(corps.velocity)

const RECUL_S := 0.2
const TRAVERS := 0.6  # radians au plus, d'un côté ou de l'autre


## À lire juste après move_and_slide(). Faux s'il avance, attend, tombe ou touche un mur.
static func retient(corps: CharacterBody3D) -> bool:
	var voulue := Vector2(corps.velocity.x, corps.velocity.z).length()
	var reelle := corps.get_real_velocity()
	if not corps.is_on_floor() or voulue < 0.5 or Vector2(reelle.x, reelle.z).length() > voulue * 0.1:
		return false
	for i in corps.get_slide_collision_count():
		var choc := corps.get_slide_collision(i)
		for c in choc.get_collision_count():
			if absf(choc.get_normal(c).y) <= 0.7:
				return false
	return true


static func degagement(elan: Vector3) -> Vector3:
	return Vector3(-elan.x, 0.0, -elan.z).normalized().rotated(Vector3.UP, randf_range(-TRAVERS, TRAVERS))
