extends Node3D
## =============================================================================
## plongeon_vue.gd — Ce qu'on voit du plongeon (enfant de plongeon.gd)
## =============================================================================
## L'air qui file, la vue qui s'ouvre, l'épée qui brille quand il faut sauter, puis la
## terre qui vole, le trou et l'écran qui tremble. Affichage seulement.

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const CHOC := preload("res://scenes/effets/choc_de_terre.tscn")
const PIERRE := preload("res://assets/matieres/roche.webp")
const ECLAT := preload("res://assets/effets/particules/star_08.png")
const HERBE := preload("res://assets/matieres/herbe.webp")
const SOUFFLE := preload("res://scenes/effets/souffle_au_sol.tscn")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Trou := preload("res://scripts/trou_de_terre.gd")
const OR := Color(1.0, 0.78, 0.3)  # la couleur de « pare maintenant » dans tout le jeu
const VUE_PLUS_LARGE := 16.0  # degrés
const BRINS := 150

var _eclat: Sprite3D
var _lueur: OmniLight3D
var _elargi := 0.0

@onready var _plongeon: Node3D = get_parent()


func _ready() -> void:
	top_level = true
	_creer_l_eclat()
	_plongeon.parti.connect(func() -> void: get_node("/root/Sons").jouer("saut", _plongeon.heros().global_position))
	_plongeon.choc.connect(_sur_choc)


func _process(delta: float) -> void:
	var plonge: bool = _plongeon.etat == _plongeon.Etat.PLONGE
	_ouvrir_la_vue(VUE_PLUS_LARGE if plonge else 0.0, (60.0 if plonge else 45.0) * delta)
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
	_secouer(0.1 + 0.2 * force)
	var choc: Node3D = CHOC.instantiate()
	choc.top_level = true
	choc.position = point
	choc.scale = Vector3.ONE * lerpf(0.8, 1.7, force)
	Poussiere.au_lieu_des_taches([choc.get_node("Nuage")])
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
		var rayon := lerpf(1.3, 3.2, force)
		Trou.poser(get_parent(), point, rayon, float(_plongeon.reglages["trou_s"]))
		_coucher_l_herbe(point, rayon)
		var souffle: CPUParticles3D = SOUFFLE.instantiate()
		Poussiere.au_lieu_des_taches([souffle])
		souffle.top_level = true
		souffle.position = point + Vector3.UP * 0.3
		souffle.initial_velocity_min *= lerpf(0.7, 1.3, force)
		souffle.initial_velocity_max *= lerpf(0.7, 1.3, force)
		get_parent().add_child(souffle)
		souffle.emitting = true
		souffle.finished.connect(souffle.queue_free)


func _secouer(ampleur: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var secousse := camera.create_tween()
	for i in 5:
		var reste := ampleur * (1.0 - i / 5.0) * (1.0 if i % 2 == 0 else -1.0)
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


# L'herbe du terrain, couchée vers l'extérieur par le souffle, tout autour du trou :
# couleur paille, comme sur la haute lande (sol_lande.json).
func _coucher_l_herbe(centre: Vector3, rayon: float) -> void:
	var places: Array[Transform3D] = []
	for i in BRINS:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / BRINS + randf_range(-0.05, 0.05))
		var ici := centre + sens * rayon * randf_range(1.05, 1.9)
		var sol: Variant = PlaceDeCombat.terrain(self, ici + Vector3.UP * 1.5)
		if sol != null and absf(sol - centre.y) < 1.5:
			var penche := Basis(Vector3.UP, atan2(sens.x, sens.z) + randf_range(-0.35, 0.35))
			places.append(Transform3D(penche.scaled(Vector3.ONE * randf_range(0.7, 1.3)), Vector3(ici.x, sol + 0.02, ici.z)))
	if places.is_empty():
		return
	var brins := MultiMesh.new()
	brins.transform_format = MultiMesh.TRANSFORM_3D
	brins.use_colors = true
	brins.mesh = _un_brin()
	brins.instance_count = places.size()
	for i in places.size():
		brins.set_instance_transform(i, places[i])
		brins.set_instance_color(i, Color(0.2, 0.17, 0.2).lerp(Color(0.32, 0.23, 0.3), randf()))
	var herbe := MultiMeshInstance3D.new()
	herbe.multimesh = brins
	herbe.top_level = true
	herbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = HERBE
	matiere.roughness = 1.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	herbe.material_override = matiere
	get_parent().add_child(herbe)
	var duree := float(_plongeon.reglages["trou_s"])
	var fin := herbe.create_tween()
	fin.tween_interval(duree * 0.8)
	fin.tween_callback(func() -> void: matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA)
	fin.tween_property(matiere, "albedo_color:a", 0.0, duree * 0.2)
	fin.tween_callback(herbe.queue_free)


# Un brin couché : il part du sol, se plie, et sa pointe retombe devant (+Z).
static func _un_brin() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for cran: Array in [[0.0, 0.0, 0.035], [0.16, 0.09, 0.03], [0.36, 0.08, 0.02], [0.55, 0.02, 0.002]]:
		for cote: float in [-1.0, 1.0]:
			outil.set_normal(Vector3.UP)
			outil.set_uv(Vector2(cran[2] * cote, cran[0]))
			outil.add_vertex(Vector3(cran[2] * cote, cran[1], cran[0]))
	return outil.commit()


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
