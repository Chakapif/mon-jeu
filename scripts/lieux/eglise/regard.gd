extends RefCounted
## =============================================================================
## regard.gd — Ce que le joueur voit vraiment d'un corps, à l'écran
## =============================================================================
## Un corps est vu si un seul de ses points est dans le cadre de la caméra, sans mur ni
## poteau devant. Les arbres et les poteaux n'arrêtent pas la caméra, mais ils cachent.
##     Regard.voit(camera, ennemi, 1.9, [heros.get_rid()])
## La longue-vue met le jeu en pause : rien ne se calcule, donc personne n'avance.

const Calques := preload("res://scripts/calques.gd")
## Hauteur (part de la taille) et écart de côté (m) des points regardés.
const POINTS := [Vector2(0.95, 0.0), Vector2(0.72, 0.38), Vector2(0.72, -0.38), Vector2(0.45, 0.0), Vector2(0.08, 0.0)]


static func voit(camera: Camera3D, corps: Node3D, taille: float, sauf: Array[RID] = []) -> bool:
	if camera == null:
		return false
	var de := camera.global_position
	var cote := camera.global_basis.x
	var monde := corps.get_world_3d().direct_space_state
	for point: Vector2 in POINTS:
		var la := corps.global_position + Vector3.UP * point.x * taille + cote * point.y
		if not camera.is_position_in_frustum(la):
			continue
		var rayon := PhysicsRayQueryParameters3D.create(de, la, Calques.OBSTACLES, sauf)
		if monde.intersect_ray(rayon).is_empty():
			return true
	return false
