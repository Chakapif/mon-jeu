extends Node3D
## =============================================================================
## nuage_orage.gd — Le nuage noir qui ne bouge jamais, au-dessus du cercle
## =============================================================================
##     nuage.gronder()       il est chargé, et attend
##     nuage.luire()          la foudre tombe : il s'éclaire de l'intérieur
##     nuage.se_dechirer(6)   le gardien est tombé : il s'ouvre et s'efface
## Tous ses lobes se dessinent en une fois. Au-delà de « loin_m », il n'en reste que quelques
## gros, et plus de pluie : on le voit de partout, il ne coûte presque rien. Le bruit est celui
## des nuages du circuit de la Foudre (boss_final/foudre/nuages.gd).

const NuagesFoudre := preload("res://scripts/boss_final/foudre/nuages.gd")
const MATIERE := preload("res://scripts/lieux/orages/nuage_orage.gdshader")
const PLUIE := preload("res://scripts/lieux/orages/pluie_orage.gdshader")
const LOBES := 22
const LOBES_AU_LOIN := 6
const GOUTTES := 420

var rayon_m := 34.0
var loin_m := 120.0

var _matiere := ShaderMaterial.new()
var _voile := ShaderMaterial.new()
var _gouttes: CPUParticles3D
var _lueur: Tween
var _lots: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	_matiere.shader = MATIERE
	_matiere.set_shader_parameter("bruit", NuagesFoudre.creer_bruit())
	_matiere.render_priority = -10
	_amasser(LOBES, 16, 1.0).visibility_range_end = loin_m
	_amasser(LOBES_AU_LOIN, 10, 1.75).visibility_range_begin = loin_m
	_faire_pleuvoir()


func _amasser(nombre: int, cotes: int, plus_gros: float) -> MultiMeshInstance3D:
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 8
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = cotes
	boule.rings = cotes / 2
	boule.material = _matiere
	var lobes := MultiMesh.new()
	lobes.transform_format = MultiMesh.TRANSFORM_3D
	lobes.use_custom_data = true
	lobes.mesh = boule
	lobes.instance_count = nombre
	for i in nombre:
		var loin := sqrt(float(i) / nombre) * rayon_m
		var gros := lerpf(15.0, 8.0, loin / rayon_m) * tirage.randf_range(0.8, 1.2) * plus_gros
		var ici := Vector3(cos(i * 2.4) * loin, tirage.randf_range(-2.5, 4.0) * (1.2 - loin / rayon_m), sin(i * 2.4) * loin)
		lobes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(gros, gros * 0.55, gros)), ici))
		lobes.set_instance_custom_data(i, Color(tirage.randf(), 0.0, 0.0))
	var lot := MultiMeshInstance3D.new()
	lot.multimesh = lobes
	lot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lot.visibility_range_begin_margin = 6.0
	lot.visibility_range_end_margin = 6.0
	add_child(lot)
	_lots.append(lot)
	return lot


# De loin, une colonne sombre sous le nuage ; dessous, de vraies gouttes.
func _faire_pleuvoir() -> void:
	_voile.shader = PLUIE
	_voile.set_shader_parameter("bruit", _matiere.get_shader_parameter("bruit"))
	_voile.render_priority = -11
	var colonne := CylinderMesh.new()
	colonne.top_radius = rayon_m * 0.85
	colonne.bottom_radius = rayon_m * 0.8
	colonne.height = position.y
	colonne.cap_top = false
	colonne.cap_bottom = false
	colonne.radial_segments = 48
	colonne.material = _voile
	var voile := MeshInstance3D.new()
	voile.mesh = colonne
	voile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	voile.position.y = -position.y / 2.0
	voile.visibility_range_end = loin_m
	add_child(voile)
	_gouttes = CPUParticles3D.new()
	var goutte := QuadMesh.new()
	goutte.size = Vector2(0.018, 0.75)
	var eau := StandardMaterial3D.new()
	eau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eau.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eau.albedo_color = Color(0.72, 0.78, 0.9, 0.28)
	eau.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	goutte.material = eau
	_gouttes.mesh = goutte
	_gouttes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gouttes.amount = GOUTTES
	_gouttes.lifetime = 0.7
	_gouttes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_gouttes.emission_box_extents = Vector3(rayon_m * 0.65, 5.0, rayon_m * 0.65)
	_gouttes.direction = Vector3.DOWN
	_gouttes.spread = 0.0
	_gouttes.gravity = Vector3.DOWN * 6.0
	_gouttes.initial_velocity_min = 17.0
	_gouttes.initial_velocity_max = 21.0
	_gouttes.position.y = 13.0 - position.y
	add_child(_gouttes)


## Les gouttes ne tombent que pour quelqu'un.
func pleuvoir(quelqu_un: bool) -> void:
	_gouttes.emitting = quelqu_un and _matiere.get_shader_parameter("densite") != 0.0
	_gouttes.visible = _gouttes.emitting


func luire() -> void:
	if _lueur != null:
		_lueur.kill()
	_lueur = create_tween()
	_lueur.tween_method(_eclairer, 1.6, 0.3, 0.08)
	_lueur.tween_method(_eclairer, 1.1, 0.0, 0.45)


## Prêt à frapper : à appeler à chaque image, il palpite de l'intérieur.
func gronder() -> void:
	if _lueur == null or not _lueur.is_running():
		_eclairer(0.12 + 0.12 * sin(Time.get_ticks_msec() * 0.011) * sin(Time.get_ticks_msec() * 0.0037))


func _eclairer(force: float) -> void:
	_matiere.set_shader_parameter("eclair", force)
	_voile.set_shader_parameter("eclair", force)


## Il s'ouvre et s'efface : le ciel revient au milieu.
func se_dechirer(duree: float) -> void:
	var fin := create_tween().set_parallel()
	for lot in _lots:
		fin.tween_property(lot, "scale", Vector3(1.7, 1.0, 1.7), maxf(duree, 0.01))
	fin.tween_method(func(d: float) -> void:
		_matiere.set_shader_parameter("densite", d)
		_voile.set_shader_parameter("densite", d), 1.0, 0.0, maxf(duree, 0.01))
	fin.chain().tween_callback(hide)
