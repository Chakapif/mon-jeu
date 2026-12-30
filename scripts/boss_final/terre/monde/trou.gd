extends Node3D
## =============================================================================
## trou.gd — Un trou dans le sable : il s'ouvre, s'effrite, puis se comble
## =============================================================================
## Ce qu'on voit seulement : qui tombe dedans, et quand, c'est phase_sol.gd. Le sol est
## percé par monde_terre.gd, qui lit « ouvert » ; ici, l'entonnoir, sa lèvre et les mottes.

const PAROI := preload("res://scripts/boss_final/terre/monde/trou.gdshader")
const OUVRE_S := 0.28
const COMBLE_S := 0.7
const FOND_M := 5.5
## Le profil, du bord au fond : [part du rayon, part de la profondeur]. Il se ferme au fond, dans
## le noir : de près comme de biais, on ne voit jamais le vide sous l'île.
const PROFIL := [[1.16, -0.012], [1.03, 0.0], [0.93, 0.05], [0.8, 0.17], [0.66, 0.38], [0.55, 0.65], [0.46, 1.0], [0.0, 1.0]]
const COTES := 40

## De 0, fermé, à 1.
var ouvert := 0.0
var rayon := 2.6
var se_comble := false

var _habit: ShaderMaterial
var _mottes: CPUParticles3D

static var _formes := {}


## [param monde] : monde_terre.gd, pour ses couleurs.
func creuser(monde: Node3D, le_rayon: float) -> void:
	rayon = le_rayon
	_habit = ShaderMaterial.new()
	_habit.shader = PAROI
	_habit.set_shader_parameter("grain", load(monde.DOSSIER + "sable_grain.webp"))
	_habit.set_shader_parameter("bruit", monde.BRUIT)
	for nom: String in ["clair", "sombre"]:
		_habit.set_shader_parameter(nom, Color(str(monde.version()["sable"][nom])))
	var paroi := MeshInstance3D.new()
	paroi.mesh = _forme(rayon)
	paroi.material_override = _habit
	paroi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paroi)
	_semer_les_mottes(monde.couleur_du_sable())
	_regler(0.0)
	create_tween().tween_method(_regler, 0.0, 1.0, OUVRE_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## Le sable le comble, puis il disparaît.
func combler() -> void:
	if se_comble:
		return
	se_comble = true
	_mottes.emitting = false
	var fin := create_tween()
	fin.tween_method(_regler, ouvert, 0.0, COMBLE_S).set_ease(Tween.EASE_IN)
	fin.tween_callback(queue_free)


func _regler(part: float) -> void:
	ouvert = part
	_habit.set_shader_parameter("ouvert", maxf(part, 0.001))


static func _forme(rayon: float) -> ArrayMesh:
	if _formes.has(rayon):
		return _formes[rayon]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PROFIL.size():
		for j in COTES + 1:
			var angle := float(j) / COTES * TAU
			var r: float = rayon * PROFIL[i][0]
			outil.set_uv(Vector2(float(j) / COTES, maxf(PROFIL[i][1], 0.0)))
			outil.add_vertex(Vector3(sin(angle) * r, -FOND_M * PROFIL[i][1] - 0.06, cos(angle) * r))
	for i in PROFIL.size() - 1:
		for j in COTES:
			var a := i * (COTES + 1) + j
			var b := a + COTES + 1
			for k: int in [a, b, a + 1, a + 1, b, b + 1]:
				outil.add_index(k)
	outil.generate_normals()
	_formes[rayon] = outil.commit()
	return _formes[rayon]


# Le bord s'effrite : des mottes s'en détachent et roulent vers le fond.
func _semer_les_mottes(teinte: Color) -> void:
	_mottes = CPUParticles3D.new()
	_mottes.amount = 26
	_mottes.lifetime = 1.0
	_mottes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_mottes.emission_ring_axis = Vector3.UP
	_mottes.emission_ring_radius = rayon * 0.98
	_mottes.emission_ring_inner_radius = rayon * 0.9
	_mottes.emission_ring_height = 0.05
	_mottes.direction = Vector3.UP
	_mottes.spread = 60.0
	_mottes.initial_velocity_min = 0.1
	_mottes.initial_velocity_max = 0.7
	_mottes.radial_accel_min = -3.5
	_mottes.radial_accel_max = -1.5
	_mottes.gravity = Vector3(0.0, -7.0, 0.0)
	_mottes.angle_max = 360.0
	_mottes.scale_amount_min = 0.35
	_mottes.scale_amount_max = 1.3
	var motte := SphereMesh.new()
	motte.radius = 0.055
	motte.height = 0.085
	motte.radial_segments = 6
	motte.rings = 3
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = teinte.darkened(0.15)
	matiere.roughness = 1.0
	motte.material = matiere
	_mottes.mesh = motte
	_mottes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mottes)
