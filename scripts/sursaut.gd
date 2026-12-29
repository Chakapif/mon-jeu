extends SkeletonModifier3D
## Un coup reçu, ajouté par-dessus le geste en cours : il ne l'arrête pas et ne le
## remplace pas. Il rejoue l'écart entre chaque image du clip et sa première image.

var temps := INF  ## secondes depuis le coup ; au-delà de la durée du clip : rien

var _clip: Animation
var _pistes := {}  # piste -> os
var _depart := {}  # piste -> rotation de la première image


func preparer(squelette: Skeleton3D, clip: Animation) -> void:
	_clip = clip
	active = false
	for piste in clip.get_track_count():
		if clip.track_get_type(piste) != Animation.TYPE_ROTATION_3D:
			continue
		var os := squelette.find_bone(clip.track_get_path(piste).get_concatenated_subnames())
		if os >= 0:
			_pistes[piste] = os
			_depart[piste] = clip.rotation_track_interpolate(piste, 0.0).inverse()


func partir() -> void:
	temps = 0.0
	active = true


func _process(delta: float) -> void:
	if not active:
		return
	temps += delta
	active = temps < _clip.length


func _process_modification_with_delta(_delta: float) -> void:
	var squelette := get_skeleton()
	if squelette == null or temps >= _clip.length:
		return
	for piste: int in _pistes:
		var ecart: Quaternion = _depart[piste] * _clip.rotation_track_interpolate(piste, temps)
		var os: int = _pistes[piste]
		squelette.set_bone_pose_rotation(os, squelette.get_bone_pose_rotation(os) * ecart)
