extends Node3D
## =============================================================================
## eclats_dalle.gd — Les éclats de roche qui partent avec un morceau de dalle qui tombe
## =============================================================================
## Un seul départ par chute, quel que soit le nombre de morceaux. Ils tombent toujours vers le
## bas du monde. Un corps très lourd qui se pose sur un îlot en fait partir aussi, d'en dessous.
## Réglages : « sol » dans decor.json.

const Roche := preload("res://scripts/effets_zone/roche.gd")
const PAR_MORCEAU := 6
const LOURD := 0.6        # la vitesse qu'un corps donne à l'îlot, en m/s : à partir de là, il en casse
const AUTOUR_M := 5.0

var _dalle: Node3D
var _prets: Array[CPUParticles3D] = []
var _tour := 0


func _init(dalle: Node3D, reglages: Dictionary) -> void:
	_dalle = dalle
	name = "Eclats"
	var pierre := ShaderMaterial.new()
	pierre.shader = preload("res://scripts/boss_final/decor/caillou.gdshader")
	pierre.set_shader_parameter("couleur", Color(str(reglages["couleur_roche"])))
	pierre.set_shader_parameter("roche", preload("res://assets/boss_final/neant/roche.webp"))
	var petits := Curve.new()  # aucun ne disparaît d'un coup
	for point: Vector2 in [Vector2(0.0, 1.0), Vector2(0.75, 1.0), Vector2(1.0, 0.0)]:
		petits.add_point(point)
	for i in 3:  # trois chutes peuvent se suivre de près
		var gerbe := CPUParticles3D.new()
		gerbe.emitting = false
		gerbe.one_shot = true
		gerbe.explosiveness = 0.8
		gerbe.lifetime = 1.6
		gerbe.amount = int(reglages["eclats_max"])
		gerbe.mesh = Roche.bloc(i)
		gerbe.material_override = pierre
		gerbe.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		gerbe.direction = Vector3.UP
		gerbe.spread = 70.0
		gerbe.initial_velocity_min = 0.5
		gerbe.initial_velocity_max = 3.2
		gerbe.gravity = Vector3.DOWN * 14.0
		gerbe.scale_amount_min = 0.05
		gerbe.scale_amount_max = 0.38
		gerbe.scale_amount_curve = petits
		gerbe.angle_min = -180.0
		gerbe.angle_max = 180.0
		gerbe.angular_velocity_min = -300.0
		gerbe.angular_velocity_max = 300.0
		gerbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gerbe)
		_prets.append(gerbe)
	dalle.tombes.connect(_partir)
	dalle.ilot_detache.connect(func(ilot: Node3D) -> void: ilot.foule.connect(_fouler.bind(ilot)))


func _partir(numeros: PackedInt32Array) -> void:
	var points := PackedVector3Array()
	for contour: PackedVector3Array in _dalle.contours(numeros):
		for i in PAR_MORCEAU:
			points.append(contour[randi() % contour.size()] + Vector3.DOWN * randf() * 0.6)
	_lancer(points)


func _fouler(corps: Node3D, fort: float, ilot: Node3D) -> void:
	if fort < LOURD:
		return
	var points := PackedVector3Array()
	var ici: Vector3 = _dalle.to_local(corps.global_position)
	for contour: PackedVector3Array in _dalle.contours(ilot.numeros):
		var point: Vector3 = ilot.transform * (contour[randi() % contour.size()] + Vector3.DOWN * randf_range(0.4, 1.0))
		if point.distance_to(ici) < AUTOUR_M:
			points.append(point)
	_lancer(points)


func _lancer(points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	var gerbe := _prets[_tour]
	_tour = (_tour + 1) % _prets.size()
	gerbe.emission_points = points
	gerbe.restart()
