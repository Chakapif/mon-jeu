extends RefCounted
## =============================================================================
## bouffee.gd — Là où le Sorcier reparaît : une bouffée de noir, et quelques braises violettes
## =============================================================================
## Rien ne blesse ici. Elle s'efface toute seule. Réglages : « bouffee » dans sorcier.json.

static var _rond: GradientTexture2D


## [param centre] : le milieu de son corps, dans le monde ; [param taille] : sa hauteur.
static func souffler(parent: Node3D, centre: Vector3, taille: float, fiche: Dictionary) -> void:
	var duree := float(fiche["duree_s"])
	var racine := Node3D.new()
	racine.name = "Bouffee"
	racine.top_level = true
	parent.add_child(racine, true)
	racine.global_position = centre
	_nuee(racine, int(fiche["fumees"]), taille * 0.42, taille, duree, Color(fiche["noir"]), BaseMaterial3D.BLEND_MODE_MIX)
	_nuee(racine, int(fiche["braises"]), taille * 0.025, taille, duree * 0.7, Color(fiche["lueur"]), BaseMaterial3D.BLEND_MODE_ADD)
	parent.get_tree().create_timer(duree + 0.2, false, true).timeout.connect(racine.queue_free)


static func _nuee(racine: Node3D, combien: int, large: float, taille: float, duree: float, teinte: Color, melange: BaseMaterial3D.BlendMode) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = melange
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = _image()
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * large
	grain.material = matiere
	var nuee := CPUParticles3D.new()
	nuee.one_shot = true
	nuee.explosiveness = 0.95
	nuee.amount = combien
	nuee.lifetime = duree
	nuee.mesh = grain
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	nuee.emission_box_extents = Vector3(0.18, 0.42, 0.18) * taille
	nuee.direction = Vector3.UP
	nuee.spread = 180.0
	nuee.gravity = Vector3.ZERO
	nuee.initial_velocity_min = taille * 0.1
	nuee.initial_velocity_max = taille * 0.55
	nuee.damping_min = taille * 0.4
	nuee.damping_max = taille * 0.6
	nuee.scale_amount_min = 0.5
	nuee.scale_amount_max = 1.2
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fondu := Gradient.new()
	fondu.set_color(0, teinte)
	fondu.set_color(1, Color(teinte, 0.0))
	nuee.color_ramp = fondu
	racine.add_child(nuee)
	nuee.emitting = true


static func _image() -> GradientTexture2D:
	if _rond == null:
		_rond = GradientTexture2D.new()
		_rond.gradient = Gradient.new()
		_rond.gradient.set_color(0, Color.WHITE)
		_rond.gradient.set_color(1, Color(1, 1, 1, 0))
		_rond.fill = GradientTexture2D.FILL_RADIAL
		_rond.fill_from = Vector2(0.5, 0.5)
		_rond.fill_to = Vector2(1.0, 0.5)
	return _rond
