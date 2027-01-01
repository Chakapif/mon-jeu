extends Node3D
## =============================================================================
## flamme.gd — Un feu du décor et sa lumière : foyer, torche, bûcher
## =============================================================================
##     var feu := Flamme.poser(self, Vector3(2, 0, 5), 0.8)
##     feu.eteindre(0.6)      feu.allumer()
##     feu.suivre_son_porteur()      portée : la flamme reste entière au bout, même en courant
## Les images et le shader sont ceux des sorts (Unity Labs, CC0). La lampe vacille.
## [param portee_m] à 0 : la flamme seule, sans lampe.

const PLANCHE := preload("res://scripts/beaux_sorts/planche.gdshader")
const FLAMMES := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const COULEUR := Color(1.0, 0.62, 0.3)

var allumee := true
var lampe := OmniLight3D.new()
var energie := 1.4

var _feu := CPUParticles3D.new()
var _part := 1.0
var _temps := 0.0
var _change: Tween
static var _matiere: ShaderMaterial


static func poser(parent: Node3D, ou: Vector3, taille := 1.0, portee_m := 7.5) -> Node3D:
	var flamme: Node3D = (load("res://scripts/lieux/flamme.gd") as GDScript).new()
	flamme.position = ou
	flamme._monter(taille, portee_m)
	parent.add_child(flamme)
	return flamme


func _monter(taille: float, portee_m: float) -> void:
	_temps = randf() * 10.0
	_feu.mesh = QuadMesh.new()
	_feu.material_override = _peinture()
	_feu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_feu.amount = 9
	_feu.lifetime = 0.75
	_feu.preprocess = 1.0
	_feu.position.y = 0.32 * taille
	_feu.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_feu.emission_sphere_radius = 0.1 * taille
	_feu.direction = Vector3.UP
	_feu.spread = 12.0
	_feu.gravity = Vector3.UP * 0.8
	_feu.initial_velocity_min = 0.35 * taille
	_feu.initial_velocity_max = 0.75 * taille
	_feu.anim_speed_min = 1.0
	_feu.anim_speed_max = 1.0
	_feu.anim_offset_max = 1.0
	_feu.scale_amount_min = 0.6 * taille
	_feu.scale_amount_max = 0.95 * taille
	var courbe := Curve.new()
	for point: Vector2 in [Vector2(0.0, 0.75), Vector2(0.2, 1.0), Vector2(1.0, 0.25)]:
		courbe.add_point(point)
	_feu.scale_amount_curve = courbe
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.1, 0.5, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	_feu.color_ramp = fondu
	add_child(_feu)
	if portee_m <= 0.0:
		lampe.free()
		lampe = null
		return
	lampe.light_color = COULEUR
	lampe.omni_range = portee_m
	lampe.omni_attenuation = 1.2
	lampe.position.y = 0.8 * taille
	lampe.distance_fade_enabled = true  # de loin, la flamme se voit, plus ce qu'elle éclaire
	lampe.distance_fade_begin = 45.0
	lampe.distance_fade_length = 15.0
	add_child(lampe)


static func _peinture() -> ShaderMaterial:
	if _matiere == null:
		_matiere = ShaderMaterial.new()
		_matiere.shader = PLANCHE
		_matiere.set_shader_parameter("planche", FLAMMES)
		_matiere.set_shader_parameter("cases", Vector2(16, 4))
		_matiere.set_shader_parameter("opacite", 0.45)
		_matiere.set_shader_parameter("energie", 1.5)
	return _matiere


func _process(delta: float) -> void:
	if lampe == null:
		return
	_temps += delta
	lampe.visible = _part > 0.01
	lampe.light_energy = energie * _part * (0.86 + 0.1 * sin(_temps * 9.0) + 0.06 * sin(_temps * 23.7))


## Ses particules la suivent au lieu de rester là où elles sont nées.
func suivre_son_porteur() -> void:
	_feu.local_coords = true


func eteindre(duree := 0.5) -> void:
	_vers(false, duree)


func allumer(duree := 0.8) -> void:
	_vers(true, duree)


func _vers(allume: bool, duree: float) -> void:
	allumee = allume
	_feu.emitting = allume
	if _change != null:
		_change.kill()
	_change = create_tween()
	_change.tween_property(self, "_part", 1.0 if allume else 0.0, duree)
