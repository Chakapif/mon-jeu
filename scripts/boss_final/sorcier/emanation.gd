extends MultiMeshInstance3D
## =============================================================================
## emanation.gd — Le néant et le chaos qui émanent du Sorcier
## =============================================================================
## Des volutes de fumée (volutes.gdshader) ou des filaments (filaments.gdshader) : un seul dessin pour
## tous (MultiMesh), et leur mouvement est dans le shader. Ici, on ne fait que tenir leur pied sur ses os,
## pour qu'ils suivent ses gestes. Réglages : « volutes » et « filaments » d'une allure, corps_sorcier.json.

const Bouffees := preload("res://scripts/boss_final/ossature/bouffees.gd")
const PLIS := 40  # points le long d'un filament : il se tord sans faire de coins
## [os, vers où il part, en tours : 0 sa gauche, 0,25 devant, 0,5 sa droite, 0,75 derrière]
const PIEDS := [["upperarm.l", 0.95], ["upperarm.r", 0.55], ["chest", 0.75], ["lowerarm.l", 0.02], ["lowerarm.r", 0.48],
	["head", 0.75], ["hips", 0.86], ["hips", 0.64], ["chest", 0.90], ["chest", 0.60], ["upperleg.l", 0.97],
	["upperleg.r", 0.53], ["hand.l", 0.05], ["hand.r", 0.45]]

var _corps: Skeleton3D
var _os: Array[int] = []
var _decalages: Array[Vector3] = []


func preparer(corps: Skeleton3D, reglages: Dictionary, dessin: Shader, plis: int, vif: Color) -> void:
	_corps = corps
	var habit := ShaderMaterial.new()
	habit.shader = dessin
	habit.set_shader_parameter("vif", vif)
	for nom: String in reglages:
		if not nom in ["nombre", "vie_s", "long_m"]:
			habit.set_shader_parameter(nom, reglages[nom])
	var ruban := PlaneMesh.new()
	ruban.orientation = PlaneMesh.FACE_Z
	ruban.size = Vector2.ONE
	ruban.subdivide_depth = plis
	if plis == 0:
		habit.set_shader_parameter("fumee", Bouffees.FUMEE)
	ruban.material = habit
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = ruban
	multimesh.instance_count = int(reglages["nombre"])
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 5, 4))
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	for i in multimesh.instance_count:
		var pied: Array = PIEDS[i % PIEDS.size()]
		_os.append(corps.find_bone(pied[0]))
		_decalages.append(Vector3(hasard.randf_range(-0.07, 0.07), hasard.randf_range(-0.12, 0.10), hasard.randf_range(-0.08, 0.02)))
		multimesh.set_instance_custom_data(i, Color(hasard.randf(), float(reglages["vie_s"]) * hasard.randf_range(0.75, 1.35),
			float(reglages["long_m"]) * hasard.randf_range(0.7, 1.25), pied[1]))
	_suivre()


func _process(_delta: float) -> void:
	_suivre()


func _suivre() -> void:
	var vers := global_transform.affine_inverse() * _corps.global_transform
	for i in _os.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, vers * _corps.get_bone_global_pose(_os[i]).origin + _decalages[i]))
