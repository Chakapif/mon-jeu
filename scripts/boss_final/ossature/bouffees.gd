extends RefCounted
## =============================================================================
## bouffees.gd — Fumée, flammes et éclairs des cinq forces
## =============================================================================
## Les images animées de Unity Labs dans les particules de Godot, et les éclairs d'ArcFlux.
## Partagé par force_element.gd (elles viennent), dechirure.gd (elles le déchirent), et la vapeur
## du Sorcier (corps_sorcier.gd).

const PLANCHE := preload("res://scripts/beaux_sorts/planche.gdshader")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const EXPLOSION := preload("res://assets/effets/unity_labs/explosion_5x5.webp")
const FLAMME := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const ARCS := preload("res://assets/effets/arcflux_fx/palettes/blue.tres")
const VENT := preload("res://scripts/boss_final/ossature/vent.gdshader")
const BRUIT := preload("res://assets/boss_final/neant/bruit.png")

static var _filets: ArrayMesh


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


## Des filets de vent qui tournent autour de +Y, dans un rouleau de 1 m de rayon et 2 m de haut.
static func tourbillon(ou: Node3D, couleur: Color, opacite: float) -> MeshInstance3D:
	if _filets == null:
		_filets = _tresser()
	var habit := ShaderMaterial.new()
	habit.shader = VENT
	habit.set_shader_parameter("bruit", BRUIT)
	habit.set_shader_parameter("couleur", couleur)
	habit.set_shader_parameter("opacite", opacite)
	var vent := MeshInstance3D.new()
	vent.mesh = _filets
	vent.material_override = habit
	vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ou.add_child(vent)
	return vent


# Quatorze rubans minces, chacun à sa hauteur, sur un bout de tour. UV.x : le long ; UV.y : en
# travers ; UV2.x : son numéro.
static func _tresser() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	const RUBANS := 14
	const TRANCHES := 20
	for k in RUBANS:
		var debut := hasard.randf() * TAU
		var tour := hasard.randf_range(1.6, 3.8)
		var bas := lerpf(-1.0, 1.0, (k + hasard.randf()) / RUBANS)
		var monte := hasard.randf_range(0.1, 0.5)
		var rayon := hasard.randf_range(0.55, 1.0)
		var large := hasard.randf_range(0.03, 0.1)
		for i in TRANCHES + 1:
			var t := float(i) / TRANCHES
			var ici := Vector3.RIGHT.rotated(Vector3.UP, debut + tour * t) * rayon * lerpf(0.85, 1.1, t) + Vector3.UP * (bas + monte * t)
			for cote in 2:
				outil.set_uv(Vector2(t, cote))
				outil.set_uv2(Vector2(k, 0.0))
				outil.add_vertex(ici + Vector3.UP * large * sin(PI * t) * (cote - 0.5))
			if i < TRANCHES:
				var a := (k * (TRANCHES + 1) + i) * 2
				for rang: int in [a, a + 1, a + 3, a, a + 3, a + 2]:
					outil.add_index(rang)
	return outil.commit()


## Un éclair de l'extension ArcFlux, d'un point à un autre du monde.
static func eclair(parent: Node3D, depart: Vector3, arrivee: Vector3, largeur: float, couleurs: ArcfluxPalette = ARCS) -> void:
	var arc := ArcfluxBolt3D.new()
	arc.autoplay = false
	arc.free_on_finish = true
	arc.palette = couleurs
	arc.width = largeur
	arc.segment_length = clampf(depart.distance_to(arrivee) / 48.0, 0.1, 0.8)
	arc.restrikes = 1
	arc.flicker_time = 0.12
	arc.leader_time = 0.03
	arc.afterglow = 0.35
	arc.impact_sparks = 0
	arc.source_flare = false
	arc.impact_flare = false
	arc.flare_occlusion_mask = 0
	arc.light_enabled = false  # à l'appelant d'éclairer, s'il le veut
	parent.add_child(arc)
	arc.strike(depart, arrivee)
