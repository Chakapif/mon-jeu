extends Node3D
## =============================================================================
## pont_pierre.gd — Un vieux pont de pierre : ses matières, ses feux, ses éclats
## =============================================================================
## La forme vient d'outils/pont_pierre.py (collisions comprises). Ici, les textures du
## terrain du jeu sur ses pierres, deux braseros sur ses bornes, et ce qui saute quand une
## lame s'y plante. Le pont va le long de son axe X ; son origine est au sol de ses bouts.
##     pont.allumer(true)          les feux et leurs fumées, qu'on voit de loin
##     pont.voler_en_eclats(point) un morceau de pavé arraché

const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const PONT := preload("res://assets/lieux/pont_pierre/pont_pierre.glb")
const BRASERO := preload("res://assets/lieux/pont_pierre/brasero.glb")
const FEU := preload("res://assets/effets/particules/fire_01.png")
const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const POUSSIERE := preload("res://assets/effets/particules/smoke_05.png")
const PARTICULE_DOUCE := preload("res://scripts/particule_douce.gdshader")
const BORNES := [Vector3(-13.7, 1.95, 3.55), Vector3(13.7, 1.95, -3.55)]
const ALLUME_S := 2.5
const LUEUR := Color("ff8a3c")

var _feux: Array[Node3D] = []
var _allume := false
var _temps := 0.0
var _force := 0.0
var _attise := 0.0


func _ready() -> void:
	add_child(PONT.instantiate())
	Matieres.habiller(self)
	for place: Vector3 in BORNES:
		_feux.append(_brasero(place))


func allumer(oui: bool) -> void:
	_allume = oui
	for feu in _feux:
		for particules: CPUParticles3D in feu.find_children("*", "CPUParticles3D", true, false):
			particules.emitting = oui


## [param part] : de 0 à 1, des flammes plus hautes et plus rouges, une fumée plus large.
func attiser(part: float) -> void:
	_attise = part
	for feu in _feux:
		var flammes: CPUParticles3D = feu.get_node("Flammes")
		flammes.scale_amount_min = 1.0 + 0.5 * part
		flammes.scale_amount_max = 1.0 + 0.9 * part
		flammes.initial_velocity_max = 1.7 + 1.6 * part
		flammes.color = Color.WHITE.lerp(Color(1.0, 0.5, 0.35), part)
		feu.get_node("Fumee").scale_amount_max = 1.0 + 0.8 * part
		feu.get_node("Lampe").light_color = LUEUR.lerp(Color("ff4a1c"), part)


func _process(delta: float) -> void:
	_temps += delta
	_force = move_toward(_force, 1.0 if _allume else 0.0, delta / ALLUME_S)
	for i in _feux.size():
		var lampe: OmniLight3D = _feux[i].get_node("Lampe")
		lampe.visible = _force > 0.01
		lampe.light_energy = _force * (1.0 + 0.8 * _attise) * (2.6 + 0.5 * sin(_temps * 9.0 + i * 2.0) + 0.35 * sin(_temps * 23.0 + i))
		var braises: StandardMaterial3D = _feux[i].get_meta("braises")
		braises.emission_energy_multiplier = _force * (1.5 + 0.3 * sin(_temps * 5.0 + i))


## Des éclats de pavé et un nuage de poussière, dans [param vers].
func voler_en_eclats(point: Vector3, vers := Vector3.UP) -> void:
	var racine := Node3D.new()
	add_child(racine)
	racine.global_position = point
	var caillou := BoxMesh.new()
	caillou.size = Vector3(0.16, 0.09, 0.12)
	caillou.material = Matieres.pierre("pierre")
	var eclats := _particules(racine, caillou, 26, 1.1)
	eclats.direction = (vers + Vector3.UP * 1.4).normalized()
	eclats.spread = 38.0
	eclats.initial_velocity_min = 3.0
	eclats.initial_velocity_max = 7.5
	eclats.gravity = Vector3.DOWN * 14.0
	eclats.angular_velocity_min = -500.0
	eclats.angular_velocity_max = 500.0
	eclats.particle_flag_rotate_y = true
	eclats.scale_amount_min = 0.25
	eclats.scale_amount_max = 1.3
	eclats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var nuage := _particules(racine, _bouffee(1.5, POUSSIERE), 12, 1.3)
	nuage.color = Color(0.42, 0.39, 0.35, 0.55)
	nuage.spread = 70.0
	nuage.initial_velocity_min = 0.6
	nuage.initial_velocity_max = 2.2
	nuage.gravity = Vector3.UP * 0.25
	nuage.damping_min = 1.5
	nuage.damping_max = 2.5
	nuage.scale_amount_curve = _courbe([0.35, 1.0, 1.35])
	nuage.color_ramp = _fondu(Color.WHITE)
	for particules: CPUParticles3D in [eclats, nuage]:
		particules.one_shot = true
		particules.explosiveness = 0.95
		particules.emitting = true
	get_tree().create_timer(2.6, false).timeout.connect(racine.queue_free)


# --- Les feux --------------------------------------------------------------------------

func _brasero(place: Vector3) -> Node3D:
	var racine := Node3D.new()
	add_child(racine)
	racine.position = place
	var cuve: Node3D = BRASERO.instantiate()
	racine.add_child(cuve)
	Matieres.habiller(cuve)
	for maille: MeshInstance3D in cuve.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh.surface_get_material(0).resource_name == "charbon":
			var braises: StandardMaterial3D = maille.get_surface_override_material(0)
			braises.emission_enabled = true
			braises.emission = Color("a82a08")
			racine.set_meta("braises", braises)
	var flammes := _particules(racine, _carre(0.62, FEU, Color.WHITE), 34, 0.75)
	flammes.name = "Flammes"
	flammes.position.y = 0.75
	flammes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flammes.emission_sphere_radius = 0.24
	flammes.initial_velocity_min = 0.7
	flammes.initial_velocity_max = 1.7
	flammes.gravity = Vector3.UP * 1.6
	flammes.spread = 10.0
	flammes.angle_max = 360.0
	flammes.scale_amount_curve = _courbe([0.75, 1.0, 0.15])
	flammes.color_ramp = _rampe([[0.0, Color(1.0, 0.62, 0.22, 0.0)], [0.15, Color(1.0, 0.55, 0.18, 0.5)],
		[0.5, Color(0.85, 0.27, 0.05, 0.4)], [1.0, Color(0.3, 0.05, 0.01, 0.0)]])
	var escarbilles := _particules(racine, _carre(0.045, FEU, Color(1.0, 0.5, 0.15)), 16, 2.4)
	escarbilles.position.y = 0.9
	escarbilles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	escarbilles.emission_sphere_radius = 0.25
	escarbilles.initial_velocity_min = 1.0
	escarbilles.initial_velocity_max = 2.8
	escarbilles.gravity = Vector3(0.35, 0.5, 0.1)
	escarbilles.spread = 22.0
	escarbilles.color_ramp = _fondu(Color.WHITE)
	# Le signe de loin : une fumée noire, droite, plus haute que les arbres.
	var fumee := _particules(racine, _bouffee(1.5, FUMEE), 46, 9.0)
	fumee.name = "Fumee"
	fumee.color = Color(0.05, 0.047, 0.045, 0.75)
	fumee.position.y = 1.5
	fumee.initial_velocity_min = 1.7
	fumee.initial_velocity_max = 2.3
	fumee.gravity = Vector3(0.09, 0.03, 0.04)
	fumee.spread = 4.0
	fumee.angle_max = 360.0
	fumee.angular_velocity_min = -12.0
	fumee.angular_velocity_max = 12.0
	fumee.scale_amount_curve = _courbe([0.3, 1.5, 3.4])
	fumee.color_ramp = _rampe([[0.0, Color(1, 1, 1, 0)], [0.08, Color(1, 1, 1, 0.9)], [0.6, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0)]])
	var lampe := OmniLight3D.new()
	lampe.name = "Lampe"
	lampe.position.y = 1.2
	lampe.light_color = LUEUR
	lampe.omni_range = 11.0
	lampe.omni_attenuation = 1.3
	racine.add_child(lampe)
	return racine


func _particules(parent: Node3D, forme: Mesh, nombre: int, vie: float) -> CPUParticles3D:
	var particules := CPUParticles3D.new()
	particules.mesh = forme
	particules.amount = nombre
	particules.lifetime = vie
	particules.direction = Vector3.UP
	particules.emitting = false
	particules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particules)
	return particules


# Une image qui brille : son fond noir n'ajoute rien.
func _carre(cote: float, image: Texture2D, couleur: Color) -> QuadMesh:
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = image
	matiere.albedo_color = couleur
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * cote
	carre.material = matiere
	return carre


# Le fond noir de ces images sert de transparence (particule_douce.gdshader).
func _bouffee(cote: float, image: Texture2D) -> QuadMesh:
	var matiere := ShaderMaterial.new()
	matiere.shader = PARTICULE_DOUCE
	matiere.set_shader_parameter("image", image)
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * cote
	carre.material = matiere
	return carre


func _courbe(valeurs: Array) -> Curve:
	var courbe := Curve.new()
	courbe.max_value = 4.0
	for i in valeurs.size():
		courbe.add_point(Vector2(float(i) / (valeurs.size() - 1), valeurs[i]))
	return courbe


func _fondu(couleur: Color) -> Gradient:
	return _rampe([[0.0, couleur], [0.4, couleur], [1.0, Color(couleur, 0.0)]])


func _rampe(points: Array) -> Gradient:
	var rampe := Gradient.new()
	rampe.offsets = PackedFloat32Array(points.map(func(p: Array) -> float: return p[0]))
	rampe.colors = PackedColorArray(points.map(func(p: Array) -> Color: return p[1]))
	return rampe
