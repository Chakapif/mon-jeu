extends Node3D
## =============================================================================
## nuage_orage.gd — Le nuage noir qui ne bouge jamais, au-dessus du cercle
## =============================================================================
##     nuage.gronder()       il est chargé, et attend
##     nuage.luire()          la foudre tombe : il s'éclaire de l'intérieur
##     nuage.se_dechirer(6)   le gardien est tombé : il s'ouvre et s'efface
## Des bouffées de vraie fumée (la planche des effets du jeu), toutes dessinées en une fois.
## Au-delà de « loin_m », il en reste moins, plus grosses, et plus de pluie : on le voit de
## partout, il ne coûte presque rien.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const BRUIT := preload("res://assets/boss_final/monde/bruit.webp")
const MATIERE := preload("res://scripts/lieux/orages/nuage_orage.gdshader")
const PLUIE := preload("res://scripts/lieux/orages/pluie_orage.gdshader")
const BOUFFEES := 54
const BOUFFEES_AU_LOIN := 20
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
	_matiere.set_shader_parameter("planche", Nuees.PLANCHE_FUMEE)
	_matiere.render_priority = -10
	_amasser(BOUFFEES, 1.0).visibility_range_end = loin_m
	_amasser(BOUFFEES_AU_LOIN, 1.6).visibility_range_begin = loin_m
	_faire_pleuvoir()


# Dense et haute au milieu, elle s'amincit au bord ; le dessus bourgeonne.
func _amasser(nombre: int, plus_gros: float) -> MultiMeshInstance3D:
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 8
	var lot := MultiMesh.new()
	lot.transform_format = MultiMesh.TRANSFORM_3D
	lot.use_custom_data = true
	lot.mesh = Nuees.rond()
	lot.instance_count = nombre
	for i in nombre:
		var loin := sqrt((i + 0.5) / nombre)
		var haut := tirage.randf()
		var gros := lerpf(27.0, 17.0, loin) * tirage.randf_range(0.8, 1.2) * plus_gros
		var ici := Vector3(cos(i * 2.4) * loin * rayon_m, haut * lerpf(13.0, 3.0, loin * loin), sin(i * 2.4) * loin * rayon_m)
		# Du dessus vers le dessous : les bouffées sombres passent devant, vues d'en bas.
		lot.set_instance_transform(nombre - 1 - i, Transform3D(Basis.from_scale(Vector3.ONE * gros), ici))
		lot.set_instance_custom_data(nombre - 1 - i, Color(tirage.randf(), tirage.randf_range(-0.5, 0.5), haut, tirage.randf()))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = lot
	noeud.material_override = _matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 50, 120))
	noeud.visibility_range_begin_margin = 6.0
	noeud.visibility_range_end_margin = 6.0
	add_child(noeud)
	_lots.append(noeud)
	return noeud


# De loin, une colonne sombre sous le nuage ; dessous, de vraies gouttes.
func _faire_pleuvoir() -> void:
	_voile.shader = PLUIE
	_voile.set_shader_parameter("bruit", BRUIT)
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
