extends SkeletonModifier3D
## La pose d'un archer sur le corps d'un garde, qui n'a pas ce geste : le bras gauche tend l'arc vers
## la cible, le droit tire la corde. Par-dessus l'animation en cours (archer.gd). [member tension] :
## 0, les bras de l'animation ; 1, la corde à la joue.

const GAUCHE := ["Upperarm.L_25", "Forearm.L_23", "Hand.L_22"]
const DROITE := ["Upperarm.R_50", "Forearm.R_48", "Hand.R_47"]

var vers := Vector3.FORWARD   # dans le monde
var tension := 0.0
var main_gauche := Transform3D.IDENTITY  # dans le monde : là où est l'arc
var main_droite := Vector3.ZERO

var _g: Array[int] = []
var _d: Array[int] = []


func _os(noms: Array) -> Array[int]:
	var os := get_skeleton()
	var rangs: Array[int] = []
	for nom: String in noms:
		var rang := os.find_bone(nom)
		rangs.append(rang if rang >= 0 else os.find_bone(nom.replace(".", "_")))
	return rangs


func _process_modification() -> void:
	var os := get_skeleton()
	if os == null:
		return
	if _g.is_empty():
		_g = _os(GAUCHE)
		_d = _os(DROITE)
	if _g.has(-1) or _d.has(-1):
		return
	if tension > 0.0:
		var a_droite := vers.cross(Vector3.UP).normalized()
		_tourner(_g[0], _g[1], vers)
		_tourner(_g[1], _g[2], vers)
		_tourner(_d[0], _d[1], (-vers * 0.55 + a_droite * 0.75 + Vector3.UP * 0.12).normalized())
		_tourner(_d[1], _d[2], (vers * 0.75 - a_droite * 0.85 + Vector3.UP * 0.22).normalized())
	main_gauche = os.global_transform * os.get_bone_global_pose(_g[2])
	main_droite = (os.global_transform * os.get_bone_global_pose(_d[2])).origin


# Tourne l'os pour que le suivant soit dans cette direction du monde.
func _tourner(os_a: int, os_b: int, sens: Vector3) -> void:
	var os := get_skeleton()
	var pose := os.get_bone_global_pose(os_a)
	var la := os.get_bone_global_pose(os_b).origin - pose.origin
	var voulu := os.global_transform.basis.orthonormalized().inverse() * sens
	if la.length() < 0.0001 or absf(la.normalized().dot(voulu.normalized())) > 0.99999:
		return
	var tour := Quaternion(la.normalized(), voulu.normalized())
	pose.basis = Basis(Quaternion.IDENTITY.slerp(tour, tension)) * pose.basis
	os.set_bone_global_pose(os_a, pose)
