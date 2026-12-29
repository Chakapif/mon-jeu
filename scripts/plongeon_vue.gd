extends Node3D
## =============================================================================
## plongeon_vue.gd — Ce qu'on voit du plongeon (enfant de plongeon.gd)
## =============================================================================
## L'air qui file, la vue qui s'ouvre, l'épée qui brille quand il faut sauter, puis la
## terre qui vole, le trou et l'écran qui tremble. Affichage seulement.

const CHOC := preload("res://scenes/effets/choc_de_terre.tscn")
const PIERRE := preload("res://assets/matieres/roche.webp")
const ECLAT := preload("res://assets/effets/particules/star_08.png")
const Trou := preload("res://scripts/trou_de_terre.gd")
const OR := Color(1.0, 0.78, 0.3)  # la couleur de « pare maintenant » dans tout le jeu
const VUE_PLUS_LARGE := 16.0  # degrés

var _vent: CPUParticles3D
var _eclat: Sprite3D
var _lueur: OmniLight3D
var _elargi := 0.0

@onready var _plongeon: Node3D = get_parent()


func _ready() -> void:
	top_level = true
	_creer_le_vent()
	_creer_l_eclat()
	_plongeon.parti.connect(func() -> void: get_node("/root/Sons").jouer("saut", _plongeon.heros().global_position))
	_plongeon.choc.connect(_sur_choc)
	_plongeon.fini.connect(func() -> void: _vent.emitting = false)


func _process(delta: float) -> void:
	var plonge: bool = _plongeon.etat == _plongeon.Etat.PLONGE
	_ouvrir_la_vue(VUE_PLUS_LARGE if plonge else 0.0, (60.0 if plonge else 45.0) * delta)
	_vent.emitting = plonge
	var brille: bool = plonge and _plongeon.avant_le_choc() <= float(_plongeon.reglages["fenetre_avant_s"])
	if brille and not _eclat.visible:
		get_node("/root/Sons").jouer("blocage", _plongeon.heros().global_position)
	_eclat.visible = brille
	_lueur.visible = brille
	if not plonge:
		return
	var heros: Node3D = _plongeon.heros()
	global_position = heros.global_position + Vector3.UP
	if absf(_plongeon.direction.y) < 0.99:
		look_at(global_position + _plongeon.direction)
	if brille:
		_eclat.global_position = _pointe_de_l_arme(heros)
		_eclat.rotation.z += 6.0 * delta
		_lueur.global_position = _eclat.global_position


func _pointe_de_l_arme(heros: Node3D) -> Vector3:
	var squelettes := heros.knight.find_children("*", "Skeleton3D", true, false) as Array
	if squelettes.is_empty():
		return heros.global_position + Vector3.UP * 1.6
	var squelette: Skeleton3D = squelettes[0]
	var main := squelette.find_bone("handslot.r")
	if main < 0:
		return heros.global_position + Vector3.UP * 1.6
	return squelette.global_transform * squelette.get_bone_global_pose(main) * Vector3(0.0, 0.9, 0.0)


func _sur_choc(point: Vector3, normale: Vector3, force: float, _touches: Array) -> void:
	get_node("/root/Sons").jouer("choc", point)
	_secouer(0.12 + 0.3 * force)
	var choc: Node3D = CHOC.instantiate()
	choc.top_level = true
	choc.position = point
	choc.scale = Vector3.ONE * lerpf(0.8, 1.7, force)
	var eclats: CPUParticles3D = choc.get_node("Eclats")
	var caillou := SphereMesh.new()
	caillou.radial_segments = 5
	caillou.rings = 2
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = PIERRE
	matiere.albedo_color = Color(0.4, 0.37, 0.34)
	matiere.uv1_triplanar = true
	caillou.material = matiere
	eclats.mesh = caillou
	get_parent().add_child(choc)
	for gerbe: CPUParticles3D in choc.get_children():
		gerbe.emitting = true
	choc.create_tween().tween_callback(choc.queue_free).set_delay(2.5)
	if normale.y > 0.6:
		Trou.poser(get_parent(), point, lerpf(1.3, 3.2, force), float(_plongeon.reglages["trou_s"]))


func _secouer(ampleur: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var secousse := camera.create_tween()
	for i in 8:
		var reste := ampleur * (1.0 - i / 8.0) * (1.0 if i % 2 == 0 else -1.0)
		secousse.tween_property(camera, "v_offset", -reste, 0.035)
		secousse.parallel().tween_property(camera, "h_offset", reste * 0.5, 0.035)
	secousse.tween_property(camera, "v_offset", 0.0, 0.035)
	secousse.parallel().tween_property(camera, "h_offset", 0.0, 0.035)


# Ajoutée à l'angle de la caméra puis retirée : le réglage du joueur ne change pas.
func _ouvrir_la_vue(voulu: float, pas: float) -> void:
	var elargi := move_toward(_elargi, voulu, pas)
	if elargi == _elargi or _plongeon.heros() == null:
		return
	var camera: Camera3D = _plongeon.heros().get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	camera.fov += elargi - _elargi
	_elargi = elargi


# Des traits d'air qui passent le long du corps, vers l'arrière.
func _creer_le_vent() -> void:
	var trait_air := BoxMesh.new()
	trait_air.size = Vector3(0.025, 0.025, 1.8)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(1.0, 1.0, 1.0, 0.35)
	trait_air.material = matiere
	_vent = CPUParticles3D.new()
	_vent.mesh = trait_air
	_vent.amount = 48
	_vent.lifetime = 0.35
	_vent.local_coords = true
	_vent.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vent.emission_box_extents = Vector3(2.2, 2.2, 1.0)
	_vent.position = Vector3(0.0, 0.0, -5.0)
	_vent.direction = Vector3(0.0, 0.0, 1.0)
	_vent.spread = 0.0
	_vent.gravity = Vector3.ZERO
	_vent.initial_velocity_min = 26.0
	_vent.initial_velocity_max = 34.0
	_vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vent.emitting = false
	add_child(_vent)


func _creer_l_eclat() -> void:
	_eclat = Sprite3D.new()
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	matiere.albedo_texture = ECLAT
	matiere.albedo_color = OR * 1.6
	matiere.no_depth_test = true
	_eclat.texture = ECLAT
	_eclat.material_override = matiere
	_eclat.pixel_size = 2.2 / ECLAT.get_width()
	_eclat.top_level = true
	_eclat.visible = false
	add_child(_eclat)
	_lueur = OmniLight3D.new()
	_lueur.light_color = OR
	_lueur.light_energy = 5.0
	_lueur.omni_range = 7.0
	_lueur.top_level = true
	_lueur.visible = false
	add_child(_lueur)
