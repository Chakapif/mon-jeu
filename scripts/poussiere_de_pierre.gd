extends RefCounted
## =============================================================================
## poussiere_de_pierre.gd — La poussière d'un mur qui casse, d'une porte qui tombe
## =============================================================================
## De vraies bouffées de fumée (planche animée d'Unity Labs, CC0), éclairées comme le
## décor : grises la nuit, claires au soleil. Elles gonflent vite, puis se défont.
##   Poussiere.souffler(mur, Vector3(0, 2, 0), Vector3(2, 2, 0.6), 24, 2.4)

const PLANCHE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const PIERRE := Color(1.75, 1.66, 1.52)  # la planche est sombre : au-delà de 1, elle s'éclaircit
const TERRE := Color(1.15, 0.95, 0.72)
const SOL := Color(0.92, 0.88, 0.66)  # le brun-gris du sol, sous la lumière mauve du ciel
const FONDU_M := 0.9  # à cette distance du sol, une bouffée commence à se fondre dedans

static var _matieres := {}


## Une seule bouffée, qui s'en va d'elle-même. [param place] et [param demi] : le milieu et
## la demi-taille de l'endroit d'où elle sort, dans le repère de [param parent].
## [param elan] : vers où le coup la pousse, en m/s.
static func souffler(parent: Node3D, place: Vector3, demi: Vector3, grains: int, taille: float,
		elan := Vector3.ZERO, duree := 2.4, couleur := PIERRE) -> CPUParticles3D:
	var nuage := preparer(demi, grains, taille, elan, duree, couleur)
	nuage.position = place
	parent.add_child(nuage)
	nuage.finished.connect(nuage.queue_free)
	nuage.emitting = true
	return nuage


## Système « vraie_poussiere » : les taches plates de ces vieilles gerbes deviennent de vraies
## bouffées. Même nombre, même élan, même taille ; sans lui, rien ne change. Elles naissent au ras
## du sol : elles s'y fondent, au lieu d'être coupées droit.
static func au_lieu_des_taches(gerbes: Array, couleur := SOL) -> void:
	if not Catalogue.systeme_actif("vraie_poussiere"):
		return
	for gerbe: CPUParticles3D in gerbes:
		var image := QuadMesh.new()
		image.size = (gerbe.mesh as QuadMesh).size
		image.material = _matiere_au_sol(couleur)
		gerbe.mesh = image
		gerbe.anim_offset_max = 1.0
		gerbe.anim_speed_min = 0.35
		gerbe.anim_speed_max = 0.6
		gerbe.angular_velocity_min = -14.0
		gerbe.angular_velocity_max = 14.0
		var fondu: Gradient = gerbe.color_ramp.duplicate()
		for k in fondu.get_point_count():  # la planche a déjà sa teinte : ne garder que le fondu
			fondu.set_color(k, Color(1.0, 1.0, 1.0, minf(fondu.get_color(k).a * 1.3, 0.9)))
		gerbe.color_ramp = fondu


## Le même nuage, prêt mais pas parti : mettre « emitting » à vrai quand il faut.
static func preparer(demi: Vector3, grains: int, taille: float, elan := Vector3.ZERO, duree := 2.4,
		couleur := PIERRE) -> CPUParticles3D:
	var nuage := CPUParticles3D.new()
	nuage.name = "Poussiere"
	nuage.emitting = false
	nuage.one_shot = true
	nuage.amount = grains
	nuage.lifetime = duree
	nuage.explosiveness = 0.9
	nuage.lifetime_randomness = 0.35
	nuage.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	nuage.emission_box_extents = demi
	nuage.direction = (elan + Vector3.UP * 0.6).normalized()
	nuage.spread = 60.0
	nuage.initial_velocity_min = taille * 0.25 + elan.length() * 0.3
	nuage.initial_velocity_max = taille * 0.7 + elan.length()
	nuage.damping_min = 1.2
	nuage.damping_max = 2.6
	nuage.gravity = Vector3.DOWN * 0.25
	nuage.angle_max = 360.0
	nuage.angular_velocity_min = -14.0
	nuage.angular_velocity_max = 14.0
	nuage.anim_offset_max = 1.0  # chacune commence ailleurs dans la planche : jamais deux pareilles
	nuage.anim_speed_min = 0.35
	nuage.anim_speed_max = 0.6
	nuage.scale_amount_min = taille * 0.6
	nuage.scale_amount_max = taille * 1.25
	var gonfle := Curve.new()
	gonfle.max_value = 1.5
	gonfle.add_point(Vector2(0.0, 0.3))
	gonfle.add_point(Vector2(0.18, 0.95))
	gonfle.add_point(Vector2(1.0, 1.4))
	nuage.scale_amount_curve = gonfle
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.06, 0.4, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	nuage.color_ramp = fondu
	var image := QuadMesh.new()
	image.material = _matiere(couleur)
	nuage.mesh = image
	nuage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return nuage


static func _matiere_au_sol(couleur: Color) -> StandardMaterial3D:
	var cle := "sol %s" % couleur
	if not _matieres.has(cle):
		var matiere: StandardMaterial3D = _matiere(couleur).duplicate()
		matiere.proximity_fade_enabled = true
		matiere.proximity_fade_distance = FONDU_M
		_matieres[cle] = matiere
	return _matieres[cle]


static func _matiere(couleur: Color) -> StandardMaterial3D:
	if _matieres.has(couleur):
		return _matieres[couleur]
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = PLANCHE
	matiere.albedo_color = couleur
	matiere.vertex_color_use_as_albedo = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	matiere.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP  # la lumière traverse un peu
	matiere.roughness = 1.0
	matiere.metallic_specular = 0.0
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	matiere.particles_anim_h_frames = 8
	matiere.particles_anim_v_frames = 8
	matiere.particles_anim_loop = true
	_matieres[couleur] = matiere
	return matiere
