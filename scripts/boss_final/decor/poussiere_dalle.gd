extends CPUParticles3D
## =============================================================================
## poussiere_dalle.gd — La poussière qui tombe des bords d'une dalle (gestes/dalle.gd)
## =============================================================================
## Elle part du tour de la dalle et de chaque trou, et tombe toujours vers le bas du monde,
## même quand la dalle est retournée. Grise au départ, elle finit de la couleur du bord.

const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const PAS_M := 0.7        # un point de départ tous les tant de mètres
const DEHORS_M := 0.2     # le vide se cherche à cette distance du bord

var _dalle: Node3D
var _vu := -1


## [param reglages] : « sol » de decor.json.
func _init(dalle: Node3D, reglages: Dictionary) -> void:
	_dalle = dalle
	name = "Poussiere"
	# Le tour d'un disque de cette surface : une dalle plus grande en perd autant par mètre.
	amount = maxi(roundi(float(reglages["poussieres_par_m"]) * 2.0 * sqrt(PI * dalle.surface())), 1)
	lifetime = 3.0
	preprocess = 3.0
	emission_shape = EMISSION_SHAPE_POINTS
	direction = Vector3.DOWN
	spread = 25.0
	initial_velocity_min = 0.1
	initial_velocity_max = 0.5
	gravity = Vector3(0.0, -1.5, 0.0)
	scale_amount_min = 0.35
	scale_amount_max = 1.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disparait := Gradient.new()
	disparait.set_color(0, Color(0.62, 0.61, 0.60, 0.75))
	disparait.set_color(1, Color(Color(str(reglages["couleur_bord"])), 0.0))
	color_ramp = disparait
	var rond := GradientTexture2D.new()
	rond.gradient = Gradient.new()
	rond.gradient.set_color(0, Color.WHITE)
	rond.gradient.set_color(1, Color(1, 1, 1, 0))
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1.0, 0.5)
	rond.width = 32
	rond.height = 32
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true  # sinon un grain pas encore parti se voit, au milieu de la dalle
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = rond
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * 0.2
	grain.material = matiere
	mesh = grain


func _process(_delta: float) -> void:
	if _vu == _dalle.changements:
		return
	_vu = _dalle.changements
	var points := PackedVector3Array()
	if _dalle is DalleEnMorceaux:
		for bord: Array in _dalle.bords_libres():
			_semer(points, bord[0], bord[1], bord[2])
		emitting = not points.is_empty()
		emission_points = points
		return
	for case: Vector2i in _dalle.cases():
		for morceau: PackedVector3Array in _dalle.morceaux_de(case):
			var milieu := Vector3.ZERO
			for point in morceau:
				milieu += point / morceau.size()
			for i in morceau.size():
				var a := morceau[i]
				var b := morceau[(i + 1) % morceau.size()]
				var dehors := (b - a).cross(Vector3.UP).normalized()
				if dehors.dot(a - milieu) < 0.0:
					dehors = -dehors
				if _dalle.porte((a + b) / 2.0 + dehors * DEHORS_M):
					continue
				_semer(points, a, b, dehors)
	# Un long côté peut longer le vide d'un bout, et du sol de l'autre.
	points = PackedVector3Array(Array(points).filter(func(point: Vector3) -> bool: return not _dalle.porte(point)))
	emitting = not points.is_empty()
	emission_points = points


static func _semer(points: PackedVector3Array, a: Vector3, b: Vector3, dehors: Vector3) -> void:
	for pas in ceili(a.distance_to(b) / PAS_M):
		points.append(a.lerp(b, (pas + 0.5) / ceilf(a.distance_to(b) / PAS_M)) + dehors * 0.05 + Vector3.DOWN * 0.3)
