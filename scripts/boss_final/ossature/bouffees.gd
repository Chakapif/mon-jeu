extends RefCounted
## =============================================================================
## bouffees.gd — Des bouffées de fumée animées, dans les particules de Godot
## =============================================================================
## Les images animées de Unity Labs. Partagé : la vapeur du Sorcier (corps_sorcier.gd) s'en sert.

const PLANCHE := preload("res://scripts/beaux_sorts/planche.gdshader")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")


## De la fumée à trois teintes : [sombre, milieu, clair]. [param clarte] : moins de 1, elle
## s'efface sans devenir sombre.
static func poudre(teintes: Array, opacite: float, clarte := 1.0) -> ShaderMaterial:
	var habit := planche(FUMEE, Vector2(8, 8), opacite)
	habit.set_shader_parameter("energie", clarte)
	habit.set_shader_parameter("recolore", 1.0)
	for i in 3:
		habit.set_shader_parameter(["sombre", "milieu", "clair"][i], Color(teintes[i]))
	return habit


static func planche(images: Texture2D, cases: Vector2, opacite: float) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = PLANCHE
	habit.set_shader_parameter("planche", images)
	habit.set_shader_parameter("cases", cases)
	habit.set_shader_parameter("opacite", opacite)
	habit.set_shader_parameter("relief", 0.9)  # le sol ne la tranche pas
	return habit


## Des images animées, chacune lue une fois dans sa vie. Toutes d'un coup, ou [param sans_fin].
static func souffler(ou: Node3D, habit: ShaderMaterial, nombre: int, vie_s: float, tailles: Vector2, sans_fin := false) -> CPUParticles3D:
	var bouffee := CPUParticles3D.new()
	bouffee.mesh = QuadMesh.new()
	bouffee.material_override = habit
	bouffee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bouffee.amount = nombre
	bouffee.lifetime = vie_s
	bouffee.one_shot = not sans_fin
	bouffee.explosiveness = 0.0 if sans_fin else 1.0
	bouffee.spread = 180.0
	bouffee.gravity = Vector3.ZERO
	bouffee.angle_max = 360.0
	bouffee.anim_speed_min = 1.0
	bouffee.anim_speed_max = 1.0
	bouffee.scale_amount_min = tailles.x
	bouffee.scale_amount_max = tailles.y
	bouffee.color_ramp = Gradient.new()
	bouffee.color_ramp.offsets = PackedFloat32Array([0.0, 0.08, 0.6, 1.0])
	bouffee.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	ou.add_child(bouffee)
	bouffee.emitting = true
	return bouffee
