extends Node3D
## =============================================================================
## sol_en_feu.gd — Un rond de sol qui brûle, et blesse les ennemis qui y restent
## =============================================================================
## Le « Brasier » de la flèche explosive (talents_arc.gd). Un mur en protège, comme de
## l'explosion. Les flammes sont celles du cercle des météores (effets_sorts_heros.gd) ; si ces
## effets sont éteints, une poignée de particules.

signal coup_porte(cible: Node3D, degats: int)

const Calques := preload("res://scripts/calques.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Projectile := preload("res://scripts/projectile.gd")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const FLAMMES := preload("res://assets/effets/particules/flame_04.png")
const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const HAUTEUR := Vector3.UP * 0.4
const S_ETEINT := 0.8  # s : les dernières flammes

var rayon := 4.0
var duree := 6.0
var entre_deux := 1.0
var degats := 1
var sort := ""

var _reste := 0.0
var _avant := 0.0
var _emetteurs: Array[CPUParticles3D] = []
var _flammes: Node3D  # le rond de vraies flammes
var _lampe: OmniLight3D  # sans elles


func _ready() -> void:
	_reste = duree
	_avant = entre_deux
	var heros: Array[RID] = []  # sur le calque du décor
	for joueur in get_tree().get_nodes_in_group("joueur"):
		heros.append(joueur.get_rid())
	var bas := PhysicsRayQueryParameters3D.create(global_position + HAUTEUR, global_position + Vector3.DOWN * 6.0,
		Calques.DECOR, heros)
	var sol := get_world_3d().direct_space_state.intersect_ray(bas)
	if not sol.is_empty():
		global_position = sol["position"]
	reset_physics_interpolation()
	var effets: Node = Effets.de(self)
	if effets != null:
		_flammes = effets.cercler_de_feu(self, global_position, rayon, true)
		return
	var nombre := roundi(rayon * rayon * 2.2)
	_emetteurs = [_bouffees(FLAMMES, nombre, 0.75, 0.9, Color(1.0, 0.5, 0.16, 0.85), 1.1),
		_bouffees(FLAMMES, roundi(nombre / 2.0), 0.5, 0.5, Color(1.0, 0.78, 0.35, 0.9), 0.8),
		_bouffees(FUMEE, roundi(nombre / 4.0), 1.1, 1.8, Color(0.12, 0.10, 0.09, 0.45), 1.6)]
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(1.0, 0.48, 0.16)
	_lampe.omni_range = rayon * 2.0
	_lampe.position.y = 0.8
	add_child(_lampe)


func _physics_process(delta: float) -> void:
	_reste -= delta
	if _lampe != null:
		_lampe.light_energy = clampf(_reste + S_ETEINT, 0.0, 1.0) * (1.5 + 0.35 * sin(_reste * 17.0) * sin(_reste * 7.3))
	if _reste <= 0.0:
		_eteindre()
		if _reste <= -3.2:  # les dernières flammes sont mortes
			queue_free()
		return
	_avant -= delta
	if _avant <= 0.0:
		_avant += entre_deux
		_bruler()


func _eteindre() -> void:
	for emetteur in _emetteurs:
		emetteur.emitting = false
	if is_instance_valid(_flammes):
		Effets.de(self).eteindre_le_cercle(_flammes)
	_flammes = null


func _bruler() -> void:
	get_node("/root/Debug").annoncer_coup(sort)
	var touches: Array = []
	for blesse: Array in Explosion.blesser_autour(get_parent(), global_position + HAUTEUR, rayon, degats, "ennemis"):
		touches.append([blesse[0], blesse[2], blesse[1]])
		coup_porte.emit(blesse[0], blesse[2])
	if not touches.is_empty():
		Projectile.journaliser(get_tree(), sort, null, touches)


func _bouffees(image: Texture2D, nombre: int, taille: float, vie: float, teinte: Color, monte: float) -> CPUParticles3D:
	var voile := QuadMesh.new()
	voile.size = Vector2.ONE * taille
	var matiere := ShaderMaterial.new()
	matiere.shader = DOUCE
	matiere.set_shader_parameter("image", image)
	voile.material = matiere
	var bouffees := CPUParticles3D.new()
	bouffees.mesh = voile
	bouffees.amount = maxi(nombre, 4)
	bouffees.lifetime = vie
	bouffees.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	bouffees.emission_ring_axis = Vector3.UP
	bouffees.emission_ring_radius = rayon * 0.92
	bouffees.emission_ring_inner_radius = 0.0
	bouffees.emission_ring_height = 0.1
	bouffees.position.y = taille * 0.35
	bouffees.direction = Vector3.UP
	bouffees.spread = 14.0
	bouffees.gravity = Vector3.UP * 0.6
	bouffees.initial_velocity_min = monte * 0.5
	bouffees.initial_velocity_max = monte
	bouffees.scale_amount_min = 0.55
	bouffees.scale_amount_max = 1.15
	bouffees.color = teinte
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.18, 0.6, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	bouffees.color_ramp = fondu
	bouffees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bouffees)
	return bouffees
