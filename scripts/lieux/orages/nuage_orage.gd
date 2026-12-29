extends Node3D
## =============================================================================
## nuage_orage.gd — Le nuage noir qui ne bouge jamais, au-dessus du cercle
## =============================================================================
##     nuage.luire()          la foudre tombe : il s'éclaire de l'intérieur
##     nuage.se_dechirer(6)   le gardien est tombé : il s'ouvre, un rai de soleil descend
## Un seul lot de lobes, sans lumière à calculer. Le bruit est celui des nuages du circuit de la
## Foudre (boss_final/foudre/nuages.gd).

const NuagesFoudre := preload("res://scripts/boss_final/foudre/nuages.gd")
const MATIERE := preload("res://scripts/lieux/orages/nuage_orage.gdshader")
const PLUIE := preload("res://scripts/lieux/orages/pluie_orage.gdshader")
const LOBES := 22
const GOUTTES := 420

var rayon_m := 34.0

var _matiere := ShaderMaterial.new()
var _voile := ShaderMaterial.new()
var _gouttes: CPUParticles3D
var _soleil: Node3D
var _lueur: Tween


func _ready() -> void:
	_matiere.shader = MATIERE
	_matiere.set_shader_parameter("bruit", NuagesFoudre.creer_bruit())
	_matiere.render_priority = -10
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 8
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = 24
	boule.rings = 12
	boule.material = _matiere
	for i in LOBES:
		var lobe := MeshInstance3D.new()
		lobe.mesh = boule
		lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var loin := sqrt(float(i) / LOBES) * rayon_m
		var angle := i * 2.4
		var gros := lerpf(15.0, 8.0, loin / rayon_m) * tirage.randf_range(0.8, 1.2)
		lobe.position = Vector3(cos(angle) * loin, tirage.randf_range(-2.5, 4.0) * (1.2 - loin / rayon_m), sin(angle) * loin)
		lobe.scale = Vector3(gros, gros * 0.55, gros)
		lobe.set_instance_shader_parameter("graine", tirage.randf())
		lobe.add_to_group(&"lobes_d_orage")
		add_child(lobe)
	_faire_pleuvoir()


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


func _eclairer(force: float) -> void:
	_matiere.set_shader_parameter("eclair", force)
	_voile.set_shader_parameter("eclair", force)


func se_dechirer(duree: float) -> void:
	if _soleil == null:
		_soleil = _rai_de_soleil()
	var fin := create_tween().set_parallel()
	for lobe: Node3D in get_children():
		if lobe.is_in_group(&"lobes_d_orage"):
			fin.tween_property(lobe, "position", lobe.position * Vector3(1.7, 1.0, 1.7), maxf(duree, 0.01))
	fin.tween_method(func(d: float) -> void:
		_matiere.set_shader_parameter("densite", d)
		_voile.set_shader_parameter("densite", d), 1.0, 0.0, maxf(duree, 0.01))
	for rai: MeshInstance3D in _soleil.get_children():
		fin.tween_property(rai.mesh.material, "albedo_color:a", 0.1, maxf(duree, 0.01))


# Trois cônes l'un dans l'autre, à peine visibles : la lumière qui tombe au milieu.
func _rai_de_soleil() -> Node3D:
	var tout := Node3D.new()
	add_child(tout)
	for large: float in [3.0, 5.0, 7.0]:
		var rai := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = large * 0.6
		cone.bottom_radius = large
		cone.height = position.y
		cone.cap_top = false
		cone.cap_bottom = false
		var or_ := StandardMaterial3D.new()
		or_.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		or_.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		or_.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		or_.albedo_color = Color(1.0, 0.85, 0.6, 0.0)
		or_.disable_fog = true
		cone.material = or_
		rai.mesh = cone
		rai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rai.position.y = -position.y / 2.0
		tout.add_child(rai)
	return tout
