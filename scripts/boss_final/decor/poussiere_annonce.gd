extends CPUParticles3D
## =============================================================================
## poussiere_annonce.gd — La poussière qui s'échappe des morceaux qui vont tomber
## =============================================================================
## Elle sort de leurs fentes tant qu'ils sont annoncés (« menaces » de dalle_en_morceaux.gd) :
## on voit de loin où le sol va céder. De la cendre, à peine rousse au ras de la braise.
## Réglages : « sol » dans decor.json.

const PAR_MORCEAU := 5

var _dalle: Node3D


func _init(dalle: Node3D, reglages: Dictionary) -> void:
	_dalle = dalle
	name = "PoussiereAnnonce"
	emitting = false
	amount = int(reglages["bouffees_max"])
	lifetime = 1.3
	randomness = 0.5
	emission_shape = EMISSION_SHAPE_POINTS
	direction = Vector3.UP
	spread = 20.0
	initial_velocity_min = 0.35
	initial_velocity_max = 1.1
	gravity = Vector3.ZERO
	damping_min = 0.4
	damping_max = 0.8
	angle_min = -180.0
	angle_max = 180.0
	scale_amount_min = 0.5
	scale_amount_max = 1.3
	scale_amount_curve = Curve.new()
	scale_amount_curve.add_point(Vector2(0.0, 0.35))
	scale_amount_curve.add_point(Vector2(1.0, 1.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grise := Gradient.new()
	var rousse := Color(str(reglages["couleur_braise"])).lerp(Color(0.38, 0.36, 0.35), 0.8)
	grise.set_color(0, Color(rousse, 0.0))
	grise.set_color(1, Color(0.36, 0.35, 0.37, 0.0))
	grise.add_point(0.12, Color(rousse, 0.7))
	grise.add_point(0.45, Color(0.37, 0.36, 0.37, 0.5))
	color_ramp = grise
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/boss_final/decor/poussiere_annonce.gdshader")
	matiere.set_shader_parameter("bruit", preload("res://assets/boss_final/neant/bruit.png"))
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 1.1
	carre.material = matiere
	mesh = carre
	dalle.menaces.connect(_sortir)


func _sortir(numeros: PackedInt32Array) -> void:
	emitting = not numeros.is_empty()
	if numeros.is_empty():
		return
	var points := PackedVector3Array()
	for contour: PackedVector3Array in _dalle.contours(numeros):
		for i in PAR_MORCEAU:
			points.append(contour[randi() % contour.size()] + Vector3.DOWN * 0.1)
	emission_points = points
