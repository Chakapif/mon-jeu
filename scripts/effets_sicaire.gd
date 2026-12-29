extends RefCounted
## =============================================================================
## effets_sicaire.gd — Ce qu'on voit des coups du Sicaire
## =============================================================================
## Affichage seulement. La Piqûre est discrète : quelques gouttes. Tout l'effet est
## gardé pour les plaies qui se rouvrent : une entaille par plaie, l'une après
## l'autre, et ce qui en jaillit. Elles dépassent du héros, qui est juste devant : plus
## il y a de plaies, plus elles sont longues. Du sang, ou de la poussière d'os sur un
## squelette.

const DUREE := 1.1
const ENTRE_DEUX_ENTAILLES := 0.045
const MOITIE := 0.75  # m, la moitié d'une entaille
const SANG := Color(0.23, 0.012, 0.01)
const POUDRE := Color(0.62, 0.56, 0.45)
const LAME := Color(0.72, 0.06, 0.04)
const LAME_OS := Color(0.95, 0.86, 0.66)

static var _entaille: ArrayMesh
static var _flou: GradientTexture2D


static func piquer(monde: Node3D, point: Vector3, vers: Vector3, en_os: bool) -> void:
	_jaillir(_racine(monde, "Piqure"), point, vers, 7, 2.6, 1.0, en_os)


static func rouvrir(monde: Node3D, point: Vector3, vers: Vector3, combien: int, en_os: bool) -> void:
	var racine := _racine(monde, "PlaiesRouvertes")
	var travers := vers.cross(Vector3.UP).normalized()
	var longueur := 0.9 + 0.17 * combien
	for i in combien:
		# Elles se croisent : une montante, une descendante.
		var penche := deg_to_rad(28.0 + 9.0 * i) * (1.0 if i % 2 == 0 else -1.0)
		var ici := point - vers * 0.15 + travers * (0.2 * (i - (combien - 1) / 2.0)) \
			+ Vector3.UP * (0.12 * (i % 3) + 0.15)
		_ouvrir(racine, ici, vers, penche, longueur, i * ENTRE_DEUX_ENTAILLES, en_os)
	_jaillir(racine, point + Vector3.UP * 0.25, vers, 16 * combien, 3.6 + 0.8 * combien, 1.5, en_os)
	_embrumer(racine, point + Vector3.UP * 0.25, vers, 3 + 2 * combien, en_os)


# Une ligne mince, plus épaisse au milieu, qui s'ouvre d'un bout à l'autre puis s'éteint.
static func _ouvrir(racine: Node3D, point: Vector3, vers: Vector3, penche: float, longueur: float,
		attente: float, en_os: bool) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = LAME_OS if en_os else LAME
	var ligne := MeshInstance3D.new()
	ligne.mesh = _maillage()
	ligne.material_override = matiere
	ligne.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(ligne)
	ligne.global_transform = Transform3D(Basis.looking_at(vers) * Basis(Vector3.BACK, penche), point)
	ligne.scale = Vector3(0.02, longueur, 1.0)
	var geste := ligne.create_tween()
	geste.tween_interval(maxf(attente, 0.001))
	geste.tween_property(ligne, "scale:x", longueur, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	geste.tween_property(matiere, "albedo_color:a", 0.0, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	geste.parallel().tween_property(ligne, "scale:y", 0.15, 0.28)
	geste.tween_callback(ligne.hide)


# Des gouttes éclairées comme le reste, qui retombent.
static func _jaillir(racine: Node3D, point: Vector3, vers: Vector3, nombre: int, elan: float, taille: float,
		en_os: bool) -> void:
	var goutte := SphereMesh.new()
	goutte.radius = 0.028
	goutte.height = 0.075
	goutte.radial_segments = 6
	goutte.rings = 3
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = POUDRE if en_os else SANG
	matiere.roughness = 0.95 if en_os else 0.25
	goutte.material = matiere
	var gouttes := CPUParticles3D.new()
	gouttes.mesh = goutte
	gouttes.one_shot = true
	gouttes.explosiveness = 0.85
	gouttes.amount = maxi(nombre, 1)
	gouttes.lifetime = 0.7
	gouttes.direction = -vers + Vector3.UP * 0.9
	gouttes.spread = 60.0
	gouttes.initial_velocity_min = elan * 0.35
	gouttes.initial_velocity_max = elan
	gouttes.gravity = Vector3.DOWN * 14.0
	gouttes.scale_amount_min = 0.4 * taille
	gouttes.scale_amount_max = 1.3 * taille
	gouttes.particle_flag_align_y = true
	racine.add_child(gouttes)
	gouttes.global_position = point
	gouttes.emitting = true


# Un voile sombre qui s'ouvre et se dissipe, pour donner du corps au coup.
static func _embrumer(racine: Node3D, point: Vector3, vers: Vector3, nombre: int, en_os: bool) -> void:
	if _flou == null:
		_flou = GradientTexture2D.new()
		_flou.gradient = Gradient.new()
		_flou.gradient.set_color(0, Color.WHITE)
		_flou.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		_flou.fill = GradientTexture2D.FILL_RADIAL
		_flou.fill_from = Vector2(0.5, 0.5)
		_flou.fill_to = Vector2(0.5, 0.0)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = _flou
	matiere.albedo_color = POUDRE.darkened(0.25) if en_os else SANG
	var voile := QuadMesh.new()
	voile.size = Vector2(0.55, 0.55)
	voile.material = matiere
	var grossit := Curve.new()
	grossit.add_point(Vector2(0.0, 0.35))
	grossit.add_point(Vector2(1.0, 1.0))
	var pali := Gradient.new()
	pali.set_color(0, Color(1.0, 1.0, 1.0, 0.55))
	pali.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var brume := CPUParticles3D.new()
	brume.mesh = voile
	brume.one_shot = true
	brume.explosiveness = 0.95
	brume.amount = nombre
	brume.lifetime = 0.6
	brume.direction = -vers + Vector3.UP * 0.4
	brume.spread = 80.0
	brume.initial_velocity_min = 0.6
	brume.initial_velocity_max = 2.4
	brume.damping_min = 2.0
	brume.damping_max = 4.0
	brume.gravity = Vector3.DOWN * 0.8
	brume.scale_amount_min = 0.8
	brume.scale_amount_max = 1.8
	brume.scale_amount_curve = grossit
	brume.color_ramp = pali
	racine.add_child(brume)
	brume.global_position = point
	brume.emitting = true


static func _maillage() -> ArrayMesh:
	if _entaille != null:
		return _entaille
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 13:
		var bosse := sin(i / 12.0 * PI)
		for cote: float in [1.0, -1.0]:
			outil.add_vertex(Vector3(lerpf(-MOITIE, MOITIE, i / 12.0), 0.12 * bosse + 0.035 * bosse * cote, 0.0))
	_entaille = outil.commit()
	return _entaille


static func _racine(monde: Node3D, nom: String) -> Node3D:
	var racine := Node3D.new()
	racine.name = nom
	racine.add_to_group("effets_sorts")
	monde.add_child(racine, true)
	monde.get_tree().create_timer(DUREE, false, true).timeout.connect(racine.queue_free)
	return racine
