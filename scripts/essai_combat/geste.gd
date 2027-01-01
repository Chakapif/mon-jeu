extends SkeletonModifier3D
## Joue un geste de combat PAR-DESSUS l'animation de player.gd : en courant, le
## haut du corps frappe et les jambes continuent de courir. À l'arrêt, tout le
## corps suit le geste.

const BAS := ["root", "hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l",
	"upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
const FONDU := 0.07

## Rotation du buste vers l'ennemi, en radians.
var torsion := 0.0
## Vrai quand le héros court : ses jambes ne suivent alors pas le geste.
var en_course := false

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


func preparer(clips: Array) -> void:
	var source: Node = load("res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb").instantiate()
	var lecteur: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
	var squelette := get_skeleton()
	for nom: String in clips:
		var anim := lecteur.get_animation(nom)
		var pistes := []
		for i in anim.get_track_count():
			var nom_os := String(anim.track_get_path(i).get_concatenated_subnames())
			var os := squelette.find_bone(nom_os)
			var type := anim.track_get_type(i)
			if os < 0 or type == Animation.TYPE_SCALE_3D:
				continue
			# Les esquives décalent "root" : le modèle quitterait sa capsule.
			if type == Animation.TYPE_POSITION_3D and nom_os != "hips":
				continue
			pistes.append([os, i, type == Animation.TYPE_POSITION_3D, nom_os in BAS])
		_clips[nom] = {"anim": anim, "pistes": pistes}
	source.free()


func jouer(nom: String, debut: float, vitesse: float, fin: float, plein := false,
		reste_en_place := false) -> void:
	_pose_avant = _pose.duplicate() if _poids > 0.0 else {}
	_melange = 1.0
	_clip = _clips[nom]
	_temps = debut
	_vitesse = vitesse
	_fin = minf(fin, _clip["anim"].length)
	_plein = plein
	_reste_en_place = reste_en_place


func arreter() -> void:
	_fin = -1.0
	_reste_en_place = false


func figer(duree: float) -> void:
	_fige = duree


func _process(delta: float) -> void:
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
	if absf(torsion) > 0.01:
		for nom in ["spine", "chest"]:
			var os := squelette.find_bone(nom)
			var parent := squelette.get_bone_global_pose(squelette.get_bone_parent(os)).basis \
				.get_rotation_quaternion()
			var tour := Quaternion(Vector3.UP, torsion * 0.5)
			squelette.set_bone_pose_rotation(os,
				parent.inverse() * tour * parent * squelette.get_bone_pose_rotation(os))
