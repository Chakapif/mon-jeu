extends Node3D
## =============================================================================
## signes_de_vague.gd — Ce qui se voit là d'où une vague va venir
## =============================================================================
## Des oiseaux s'envolent et tournent, la terre se soulève sous les pas, une lueur froide
## monte. Aucun mot, aucune flèche. Un seul objet dessiné pour toute la volée, dont le
## mouvement est dans oiseaux.gdshader ; la poussière est celle des murs qui tombent.

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const OISEAUX := 22
const ENVERGURE_M := 1.3
const ENVOL_S := 5.0
const FROID := Color(0.55, 0.78, 0.95)

var _volee: MultiMeshInstance3D
var _terre: CPUParticles3D
var _lueur: OmniLight3D
var _halo: MeshInstance3D


func _ready() -> void:
	name = "SignesDeVague"
	_lacher_les_oiseaux()
	_terre = Poussiere.preparer(Vector3(9.0, 0.4, 5.0), 26, 5.0, Vector3.ZERO, 6.0, Poussiere.TERRE)
	_terre.one_shot = false
	_terre.explosiveness = 0.0
	_terre.position.y = 0.6
	add_child(_terre)
	_terre.emitting = true
	_lueur = OmniLight3D.new()
	_lueur.light_color = FROID
	_lueur.omni_range = 26.0
	_lueur.light_energy = 0.0
	_lueur.shadow_enabled = false
	_lueur.position.y = 3.0
	add_child(_lueur)
	_poser_le_halo()
	var monte := create_tween().set_parallel()
	monte.tween_property(_lueur, "light_energy", 2.2, 12.0)
	monte.tween_method(_eclairer, 0.0, 1.0, 12.0)
	monte.tween_method(_envoler, 0.0, 1.0, ENVOL_S)


## La troupe est partie de là : tout retombe.
func s_en_aller() -> void:
	_terre.emitting = false
	var baisse := create_tween().set_parallel()
	baisse.tween_property(_lueur, "light_energy", 0.0, 6.0)
	baisse.tween_method(_eclairer, 1.0, 0.0, 6.0)
	baisse.tween_property(_volee, "position", Vector3(0.0, 70.0, 0.0), 14.0).set_ease(Tween.EASE_IN)
	baisse.chain().tween_callback(queue_free)


func _envoler(part: float) -> void:
	(_volee.material_override as ShaderMaterial).set_shader_parameter("envol", part)


func _eclairer(part: float) -> void:
	((_halo.mesh as QuadMesh).material as StandardMaterial3D).albedo_color.a = 0.3 * part


func _lacher_les_oiseaux() -> void:
	var tirage := RandomNumberGenerator.new()
	tirage.randomize()
	var volee := MultiMesh.new()
	volee.transform_format = MultiMesh.TRANSFORM_3D
	volee.use_custom_data = true
	volee.mesh = _un_oiseau()
	volee.instance_count = OISEAUX
	for i in OISEAUX:
		volee.set_instance_transform(i, Transform3D.IDENTITY)
		volee.set_instance_custom_data(i, Color(tirage.randf(), tirage.randf(), tirage.randf(), tirage.randf()))
	_volee = MultiMeshInstance3D.new()
	_volee.name = "Oiseaux"
	_volee.multimesh = volee
	_volee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_volee.custom_aabb = AABB(Vector3(-20.0, -1.0, -20.0), Vector3(40.0, 30.0, 40.0))
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/oiseaux.gdshader")
	_volee.material_override = matiere
	add_child(_volee)


# Un corps effilé, une queue en éventail et deux ailes coudées, l'avant vers +Z.
static func _un_oiseau() -> ArrayMesh:
	var demi := ENVERGURE_M / 2.0
	var trace := SurfaceTool.new()
	trace.begin(Mesh.PRIMITIVE_TRIANGLES)
	trace.set_normal(Vector3.UP)
	var points := [
		Vector3(0.0, 0.02, 0.34), Vector3(0.06, 0.0, 0.05), Vector3(-0.06, 0.0, 0.05),
		Vector3(0.06, 0.0, 0.05), Vector3(0.0, 0.0, -0.22), Vector3(-0.06, 0.0, 0.05),
		Vector3(0.0, 0.0, -0.16), Vector3(0.09, 0.0, -0.42), Vector3(-0.09, 0.0, -0.42)]
	for cote: float in [-1.0, 1.0]:
		var epaule := Vector3(cote * 0.04, 0.0, 0.14)
		var aisselle := Vector3(cote * 0.04, 0.0, -0.12)
		var coude := Vector3(cote * demi * 0.5, 0.0, 0.2)
		var creux := Vector3(cote * demi * 0.5, 0.0, -0.14)
		var bout := Vector3(cote * demi, 0.0, -0.06)
		points += [epaule, coude, aisselle, coude, creux, aisselle, coude, bout, creux]
	for point: Vector3 in points:
		trace.add_vertex(point)
	return trace.commit()


# Une clarté pâle au ras du sol, sans bord : on la devine de loin, même de jour.
func _poser_le_halo() -> void:
	var fondu := Gradient.new()
	fondu.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	fondu.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var image := GradientTexture2D.new()
	image.gradient = fondu
	image.fill = GradientTexture2D.FILL_RADIAL
	image.fill_from = Vector2(0.5, 0.5)
	image.fill_to = Vector2(1.0, 0.5)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	matiere.albedo_texture = image
	matiere.albedo_color = Color(FROID, 0.0)
	matiere.proximity_fade_enabled = true
	matiere.proximity_fade_distance = 4.0
	var forme := QuadMesh.new()
	forme.size = Vector2(34.0, 15.0)
	forme.material = matiere
	_halo = MeshInstance3D.new()
	_halo.mesh = forme
	_halo.position.y = 4.0
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)
