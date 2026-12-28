extends SkeletonModifier3D
## =============================================================================
## corps_sonne.gd — La tête qui tombe et le buste qui tourne d'un corps étourdi
## =============================================================================
## Posé et réglé par signe_etourdi.gd. Il passe après l'animation, quelle qu'elle soit, et
## penche la tête et le buste par-dessus. Couché, le corps ne titube plus.

const COUCHE := 0.35  # de la verticale du torse à la tête : en dessous, il est par terre
const DEBOUT := 0.75

var tete := -1
var torse := -1
var reglages := {}
var force := 0.0             ## de 0 à 1
var part := 1.0              ## de 1, au début, à 0
var temps := 0.0
var avant := Vector3.BACK    ## où il regarde, dans le monde

var _place := Vector3.INF    # sa tête, dans le squelette


## Dans le monde. Les os penchés ne se lisent qu'ici : Godot rend aux autres ceux d'avant.
func ou_est_la_tete() -> Vector3:
	var squelette := get_skeleton()
	var place := _place
	if place == Vector3.INF or squelette.has_node("HerosVisible"):
		place = HerosVisible.pose(squelette, squelette.get_bone_name(tete)).origin
	return squelette.get_global_transform_interpolated() * place


func _process_modification_with_delta(_delta: float) -> void:
	var squelette := get_skeleton()
	if squelette == null or tete < 0 or force <= 0.0:
		return
	var vers_lui := squelette.global_basis.orthonormalized().inverse()
	var haut := vers_lui * Vector3.UP
	var devant := vers_lui * Vector3(avant.x, 0.0, avant.z).normalized()
	var cote := haut.cross(devant)  # tourner autour de lui penche vers l'avant
	var tour: float = TAU * temps / float(reglages["tour_s"])
	var debout := 1.0
	if torse >= 0:
		var dos := squelette.get_bone_global_pose(tete).origin - squelette.get_bone_global_pose(torse).origin
		debout = smoothstep(COUCHE, DEBOUT, dos.normalized().dot(haut))
		var angle: float = deg_to_rad(reglages["torse_degres"]) * force * debout
		_tourner(squelette, torse, Quaternion(cote, angle * (0.9 + 0.6 * cos(tour)))
			* Quaternion(devant, angle * sin(tour)))
	# Elle pend, se relève à mesure qu'il se reprend, et se secoue de temps en temps.
	var toutes: float = reglages["secoue_toutes_s"]
	var secousse := pow(maxf(sin(TAU * temps / toutes), 0.0), 6.0) * sin(temps * 26.0)
	var pend: float = deg_to_rad(reglages["tombe_degres"]) * lerpf(0.35, 1.0, part) * debout
	_tourner(squelette, tete, Quaternion(haut, deg_to_rad(reglages["secoue_degres"]) * secousse * force)
		* Quaternion(devant, 0.4 * pend * sin(tour * 0.7) * force) * Quaternion(cote, pend * force))
	_place = squelette.get_bone_global_pose(tete).origin


# Autour de l'os, dans le repère du squelette ; ce qui tient à lui suit.
static func _tourner(squelette: Skeleton3D, os: int, angle: Quaternion) -> void:
	var pose := squelette.get_bone_global_pose(os)
	pose.basis = Basis(angle) * pose.basis
	squelette.set_bone_global_pose(os, pose)
