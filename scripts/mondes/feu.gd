extends RefCounted
## feu.gd — Une flamme qui éclaire et vacille, posée sous un nœud.
##     Feu.allumer($Navire/Feu)

## [param taille] : 1 pour un feu de camp.
static func allumer(feu: Node3D, taille_du_feu := 1.0) -> void:
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(1.0, 0.56, 0.24)
	lumiere.light_energy = 3.2
	lumiere.omni_range = 11.0 * maxf(taille_du_feu, 1.0)
	lumiere.position.y = 0.9 * taille_du_feu
	feu.add_child(lumiere)
	var vacille := feu.create_tween().set_loops()
	for force: float in [2.6, 3.5, 2.9, 3.7, 3.0]:
		vacille.tween_property(lumiere, "light_energy", force, 0.13)
	for couche: Array in [[26, 0.55, 0.75, Color(1.0, 0.45, 0.12), 0.5], [12, 1.6, 0.05, Color(1.0, 0.62, 0.25), 1.7]]:
		var flammes := CPUParticles3D.new()
		var carre := QuadMesh.new()
		carre.size = Vector2.ONE * float(couche[2]) * taille_du_feu
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = lueur()
		carre.material = m
		flammes.mesh = carre
		flammes.amount = couche[0]
		flammes.lifetime = couche[1]
		flammes.preprocess = couche[1]
		flammes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		flammes.emission_sphere_radius = 0.20 * taille_du_feu
		flammes.direction = Vector3.UP
		flammes.spread = 12.0
		flammes.gravity = Vector3.ZERO
		flammes.initial_velocity_min = float(couche[4]) * taille_du_feu
		flammes.initial_velocity_max = float(couche[4]) * 2.0 * taille_du_feu
		var degrade := Gradient.new()
		degrade.colors = PackedColorArray([Color(couche[3], 0.0), Color(couche[3], 0.55), Color(couche[3].darkened(0.5), 0.0)])
		degrade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		flammes.color_ramp = degrade
		var taille := Curve.new()
		taille.add_point(Vector2(0, 0.6))
		taille.add_point(Vector2(0.3, 1.0))
		taille.add_point(Vector2(1, 0.15))
		flammes.scale_amount_curve = taille
		flammes.position.y = 0.15 * taille_du_feu
		feu.add_child(flammes)


## Une tache de lumière ronde, sans bord net.
static func lueur() -> GradientTexture2D:
	var degrade := Gradient.new()
	degrade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	degrade.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var image := GradientTexture2D.new()
	image.gradient = degrade
	image.fill = GradientTexture2D.FILL_RADIAL
	image.fill_from = Vector2(0.5, 0.5)
	image.fill_to = Vector2(0.5, 0.0)
	image.width = 64
	image.height = 64
	return image
