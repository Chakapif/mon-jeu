extends RefCounted
## poudre.gd — La neige qui vole : sous un sabot, d'une branche, d'un coup dans le sol.

const Feu := preload("res://scripts/mondes/feu.gd")
const BLANC := Color(0.9, 0.94, 1.0, 0.62)

static var _maille: QuadMesh


## Un jet qui dure : à allumer et éteindre avec « emitting ».
static func jet(nombre: int, vie_s: float, taille_m: float, vitesse: float) -> CPUParticles3D:
	if _maille == null:
		var matiere := StandardMaterial3D.new()
		matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		matiere.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		matiere.vertex_color_use_as_albedo = true
		matiere.albedo_color = BLANC
		matiere.albedo_texture = Feu.lueur()
		_maille = QuadMesh.new()
		_maille.size = Vector2.ONE
		_maille.material = matiere
	var p := CPUParticles3D.new()
	p.mesh = _maille
	p.amount = maxi(nombre, 1)
	p.lifetime = vie_s
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3(0.0, -5.0, 0.0)
	p.damping_min = 0.6
	p.damping_max = 1.6
	p.initial_velocity_min = vitesse * 0.35
	p.initial_velocity_max = vitesse
	p.scale_amount_min = taille_m * 0.5
	p.scale_amount_max = taille_m * 1.4
	var gonfle := Curve.new()
	gonfle.add_point(Vector2(0.0, 0.35))
	gonfle.add_point(Vector2(0.4, 1.0))
	gonfle.add_point(Vector2(1.0, 1.25))
	p.scale_amount_curve = gonfle
	var s_efface := Gradient.new()
	s_efface.set_color(0, Color.WHITE)
	s_efface.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	p.color_ramp = s_efface
	p.emitting = false
	return p


## Une gerbe d'un seul coup, qui se retire toute seule.
static func gerbe(parent: Node3D, ou: Vector3, nombre: int, taille_m: float, vitesse: float, rayon_m := 0.8) -> void:
	var p := jet(nombre, 0.95, taille_m, vitesse)
	p.one_shot = true
	p.explosiveness = 0.94
	p.emission_sphere_radius = rayon_m
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = ou
	p.emitting = true
