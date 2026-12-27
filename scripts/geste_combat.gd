extends SkeletonModifier3D
## =========================================================================
## geste_combat.gd — Un geste joué PAR-DESSUS l'animation de player.gd
## =========================================================================
## En courant, le haut du corps frappe et les jambes continuent de courir ; à
## l'arrêt, tout le corps suit le geste. Ajouté au squelette du chevalier par
## combat_automatique.gd.
##
## Les clips viennent de Skeleton_Warrior.glb, qui partage le squelette du
## chevalier. Les esquives y déplacent l'os "root" : on l'ignore, sinon le modèle
## quitterait sa capsule.

const SOURCE := preload("res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb")
const BAS := ["root", "hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l",
	"upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
const FONDU := 0.07
const DUREE_FLEXION := 0.1
## Pli des genoux et du buste quand il s'accroupit (radians).
const PLI := 0.75
const BUSTE := 0.28

## Rotation du buste vers l'ennemi, en radians.
var torsion := 0.0
## Vrai quand le héros court : ses jambes ne suivent alors pas le geste.
var en_course := false
## Vrai : genoux pliés, buste penché derrière le bouclier.
var accroupi := false

var _animations := {}
var _clips := {}     # nom -> {"anim", "pistes": [[os, piste, est_une_position, est_en_bas]]}
var _clip := {}
var _temps := 0.0
var _vitesse := 1.0
var _fin := 0.0
var _plein := false
var _reste_en_place := false
var _poids := 0.0
var _jambes := 0.0
var _fige := 0.0
var _pose := {}      # os -> dernière rotation posée
var _pose_avant := {}
var _melange := 0.0
var _flexion := 0.0


func _ready() -> void:
	var modele := SOURCE.instantiate()
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	for nom in lecteur.get_animation_list():
		_animations[nom] = lecteur.get_animation(nom)
	modele.free()


# Les pistes utiles d'un clip, cherchées une seule fois.
func _relever(nom: String) -> Dictionary:
	if _clips.has(nom):
		return _clips[nom]
	var anim: Animation = _animations[nom]
	var pistes := []
	for i in anim.get_track_count():
		var nom_os := String(anim.track_get_path(i).get_concatenated_subnames())
		var os := get_skeleton().find_bone(nom_os)
		var type := anim.track_get_type(i)
		if os < 0 or type == Animation.TYPE_SCALE_3D:
			continue
		if type == Animation.TYPE_POSITION_3D and nom_os != "hips":
			continue
		pistes.append([os, i, type == Animation.TYPE_POSITION_3D, nom_os in BAS])
	_clips[nom] = {"anim": anim, "pistes": pistes}
	return _clips[nom]


## Joue [param nom] de [param debut] à [param fin] (secondes du clip).
## [param plein] : tout le corps, même en courant. [param reste_en_place] : garde
## la dernière pose jusqu'au prochain geste ou à arreter().
func jouer(nom: String, debut: float, vitesse: float, fin: float, plein := false,
		reste_en_place := false) -> void:
	_pose_avant = _pose.duplicate() if _poids > 0.0 else {}
	_melange = 1.0
	_clip = _relever(nom)
	_temps = debut
	_vitesse = vitesse
	_fin = minf(fin, _clip["anim"].length)
	_plein = plein
	_reste_en_place = reste_en_place


## Vrai tant qu'un geste n'est pas arrivé à sa fin.
func occupe() -> bool:
	return not _clip.is_empty() and (_temps < _fin or _reste_en_place)


func arreter() -> void:
	_fin = -1.0
	_reste_en_place = false


## Arrête l'image un court instant (micro-arrêt à l'impact).
func figer(duree: float) -> void:
	_fige = duree


func _process(delta: float) -> void:
	_flexion = move_toward(_flexion, 1.0 if accroupi else 0.0, delta / DUREE_FLEXION)
	_jambes = move_toward(_jambes, 0.0 if en_course and not _plein else 1.0, delta / 0.12)
	if _fige > 0.0:
		_fige -= delta
		return
	_melange = maxf(_melange - delta / FONDU, 0.0)
	if _clip.is_empty():
		return
	if _temps < _fin or _reste_en_place:
		_temps = minf(_temps + delta * _vitesse, _fin)
		_poids = minf(_poids + delta / FONDU, 1.0)
	else:
		_poids = maxf(_poids - delta / 0.14, 0.0)
		if _poids == 0.0:
			_clip = {}
			_pose = {}


func _process_modification() -> void:
	var squelette := get_skeleton()
	if not _clip.is_empty() and _poids > 0.0:
		var anim: Animation = _clip["anim"]
		for piste in _clip["pistes"]:
			var os: int = piste[0]
			var poids := _poids * (_jambes if piste[3] else 1.0)
			if poids <= 0.0:
				continue
			if piste[2]:
				squelette.set_bone_pose_position(os, squelette.get_bone_pose_position(os).lerp(
					anim.position_track_interpolate(piste[1], _temps), poids))
				continue
			var rotation_os := anim.rotation_track_interpolate(piste[1], _temps)
			if _melange > 0.0 and _pose_avant.has(os):
				rotation_os = rotation_os.slerp(_pose_avant[os], _melange)
			_pose[os] = rotation_os
			squelette.set_bone_pose_rotation(os,
				squelette.get_bone_pose_rotation(os).slerp(rotation_os, poids))
	if _flexion > 0.0:
		_s_accroupir(squelette)
	if absf(torsion) > 0.01:
		for nom in ["spine", "chest"]:
			_tourner(squelette, nom, Vector3.UP, torsion * 0.5)


# Tourne un os autour d'un axe du modèle, quel que soit le repère de l'os.
func _tourner(squelette: Skeleton3D, nom: String, axe: Vector3, angle: float) -> void:
	var os := squelette.find_bone(nom)
	var parent := squelette.get_bone_global_pose(squelette.get_bone_parent(os)).basis \
		.get_rotation_quaternion()
	squelette.set_bone_pose_rotation(os,
		parent.inverse() * Quaternion(axe, angle) * parent * squelette.get_bone_pose_rotation(os))


# Le genou avance, le tibia revient, le pied reste à plat, et le bassin descend
# d'autant : les pieds ne quittent pas le sol.
func _s_accroupir(squelette: Skeleton3D) -> void:
	var pli := PLI * _flexion
	var avant := _hauteur_des_pieds(squelette)
	for cote in ["l", "r"]:
		_tourner(squelette, "upperleg." + cote, Vector3.RIGHT, -pli)
		_tourner(squelette, "lowerleg." + cote, Vector3.RIGHT, pli * 2.0)
		_tourner(squelette, "foot." + cote, Vector3.RIGHT, -pli)
	var bassin := squelette.find_bone("hips")
	squelette.set_bone_pose_position(bassin, squelette.get_bone_pose_position(bassin)
		- Vector3.UP * (_hauteur_des_pieds(squelette) - avant))
	_tourner(squelette, "spine", Vector3.RIGHT, BUSTE * _flexion)
	_tourner(squelette, "head", Vector3.RIGHT, -BUSTE * _flexion)


func _hauteur_des_pieds(squelette: Skeleton3D) -> float:
	return minf(squelette.get_bone_global_pose(squelette.find_bone("foot.l")).origin.y,
		squelette.get_bone_global_pose(squelette.find_bone("foot.r")).origin.y)
