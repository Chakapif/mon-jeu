extends SkeletonModifier3D
## =============================================================================
## foule_bras.gd — Un ennemi qui tend les bras vers le héros
## =============================================================================
## Posé sur le squelette d'un ennemi qui colle (foule_signes.gd). Godot l'appelle après
## l'animation : le corps continue ses gestes, seuls les bras se tournent vers la poitrine
## du héros. Le bras droit porte l'arme : il reste libre quand un coup est parti.

const BRAS := [["ArmUpper_L", "ArmLower_L", "Hand_L"], ["ArmUpper_R", "ArmLower_R", "Hand_R"]]
const POITRINE_M := 1.15
const TENDRE_S := 0.15
const LAISSER := 0.08  # un peu de l'animation d'origine : les bras tremblent

var tendu := false

var _ennemi: Node3D
var _heros: Node3D
var _os: Array = []      # par bras : épaule, coude, main
var _forces := [0.0, 0.0]
var _vise := 0.0


func _init(ennemi: Node3D, heros: Node3D) -> void:
	name = "BrasTendus"
	active = false
	_ennemi = ennemi
	_heros = heros


## Faux si ce squelette n'a pas de bras connus.
static func possible(squelette: Skeleton3D) -> bool:
	return squelette != null and squelette.find_bone(BRAS[0][0]) >= 0 and squelette.find_bone(BRAS[1][2]) >= 0


func tendre(oui: bool) -> void:
	tendu = oui
	if oui:
		active = true


func force(bras: int) -> float:
	return _forces[bras]


## De -1 à 1 : à quel point le bras gauche pointe vers la poitrine du héros.
func vise_a() -> float:
	return _vise



func _process_modification_with_delta(delta: float) -> void:
	var squelette := get_skeleton()
	if _os.is_empty():
		for bras: Array in BRAS:
			_os.append(bras.map(func(os: String) -> int: return squelette.find_bone(os)))
	var cible: Vector3 = squelette.global_transform.affine_inverse() * (_heros.global_position + Vector3.UP * POITRINE_M)
	for bras in 2:
		var libre: bool = not tendu or bras == 1 and _ennemi._impact_dans >= 0.0
		_forces[bras] = move_toward(_forces[bras], 0.0 if libre else 1.0, delta / TENDRE_S)
		if _forces[bras] > 0.0:
			_tourner(squelette, _os[bras], cible, _forces[bras] * (1.0 - LAISSER))
	var epaule := squelette.get_bone_global_pose(_os[0][0]).origin
	_vise = (squelette.get_bone_global_pose(_os[0][2]).origin - epaule).normalized().dot((cible - epaule).normalized())
	if not tendu and _forces.max() <= 0.0:
		active = false


func _tourner(squelette: Skeleton3D, os: Array, cible: Vector3, part: float) -> void:
	for i in 2:
		var pose := squelette.get_bone_global_pose(os[i])
		var bout := squelette.get_bone_global_pose(os[i + 1]).origin
		var tour := Quaternion.IDENTITY.slerp(Quaternion((bout - pose.origin).normalized(), (cible - pose.origin).normalized()), part)
		squelette.set_bone_global_pose(os[i], Transform3D(Basis(tour) * pose.basis, pose.origin))
