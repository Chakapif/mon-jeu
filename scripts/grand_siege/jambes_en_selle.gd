extends SkeletonModifier3D
## =============================================================================
## jambes_en_selle.gd — À cheval, le haut du corps se bat et les jambes restent en selle
## =============================================================================
## Posé en premier sous un squelette (le héros, le roi) : après l'animation et avant le reste, il
## remet les cuisses et les jambes de part et d'autre du cheval, quel que soit le geste. « tourne » :
## le buste se tourne de tant de radians vers ce qu'il frappe.

const COTES := {"l": 1.0, "r": -1.0}

## Degrés : la cuisse levée devant, écartée, et le genou plié.
var levee := 62.0
var ecart := 26.0
var genou := 68.0
var tourne := 0.0
## D'autres os à tenir, après les jambes : nom -> [degrés autour de x, autour de z], depuis sa pose
## debout (les bras du roi).
var tenus := {}

var _tourne := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var os := get_skeleton()
	if os == null:
		return
	for cote: String in COTES:
		var s: float = COTES[cote]
		_poser(os, "upperleg." + cote, Basis(Vector3.BACK, deg_to_rad(ecart) * s) * Basis(Vector3.RIGHT, deg_to_rad(-levee)))
		_poser(os, "lowerleg." + cote, Basis(Vector3.BACK, deg_to_rad(ecart * 0.25) * s) * Basis(Vector3.RIGHT, deg_to_rad(genou - levee)))
		_poser(os, "foot." + cote, Basis(Vector3.BACK, 0.0))
	for nom: String in tenus:
		var d: Array = tenus[nom]
		_poser(os, nom, Basis(Vector3.BACK, deg_to_rad(d[1])) * Basis(Vector3.RIGHT, deg_to_rad(d[0])))
	_tourne = lerp_angle(_tourne, tourne, minf(delta * 12.0, 1.0))
	if absf(_tourne) > 0.01:
		var buste := os.find_bone("chest")
		if buste >= 0:
			var place := os.get_bone_global_pose(buste)
			os.set_bone_global_pose(buste, Transform3D(Basis(Vector3.UP, _tourne) * place.basis, place.origin))


# L'os garde sa place ; il est tourné, depuis sa pose debout, dans le repère du corps (+y en haut, +z
# devant) : la même recette pour tous les squelettes.
func _poser(os: Skeleton3D, nom: String, rotation_du_corps: Basis) -> void:
	var i := os.find_bone(nom)
	if i < 0:
		return
	var ici := os.get_bone_global_pose(i).origin
	os.set_bone_global_pose(i, Transform3D(rotation_du_corps * os.get_bone_global_rest(i).basis.orthonormalized(), ici))
