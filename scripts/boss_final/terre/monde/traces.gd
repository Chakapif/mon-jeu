extends MultiMeshInstance3D
## =============================================================================
## traces.gd — Les pas des héros dans le sable, que le vent efface
## =============================================================================
## suivre(joueurs) pour commencer, suivre([]) pour tout oublier. Les plus vieux pas
## laissent leur place aux nouveaux. Rien qu'on puisse toucher : une image posée au sol.

const PAS := preload("res://scripts/boss_final/terre/monde/trace.gdshader")
const NOMBRE := 72
const ENJAMBEE_M := 1.05
const ECART_M := 0.15
const AU_SOL_M := 0.2

var vers_astre := Vector3.UP

var _joueurs: Array = []
var _derniers := {}   # héros -> [où, de quel pied]
var _rang := 0
var _temps := 0.0


func _ready() -> void:
	name = "Traces"
	# Le plus vieux pas laisse son rang au nouveau : il ne doit pas glisser jusqu'à lui.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var carre := PlaneMesh.new()
	carre.size = Vector2(0.27, 0.40)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = carre
	multimesh.instance_count = NOMBRE
	material_override = ShaderMaterial.new()
	material_override.shader = PAS
	material_override.set_shader_parameter("vers_astre", vers_astre)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-40, -1, -40), Vector3(80, 2, 80))
	_oublier()


func suivre(joueurs: Array) -> void:
	_joueurs = joueurs
	_derniers.clear()
	_oublier()


func _oublier() -> void:
	for i in NOMBRE:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(1e9, 0, 0, 0))


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_temps += delta
	material_override.set_shader_parameter("maintenant", _temps)
	for joueur in _joueurs:
		if is_instance_valid(joueur):
			_marcher(joueur)


func _marcher(joueur: Node3D) -> void:
	var ici := to_local(joueur.global_position)
	if absf(ici.y) > AU_SOL_M:
		return
	ici.y = 0.0
	if not _derniers.has(joueur):
		_derniers[joueur] = [ici, 1.0]
		return
	var pas: Vector3 = ici - _derniers[joueur][0]
	if pas.length() < ENJAMBEE_M:
		return
	var pied: float = -_derniers[joueur][1]
	_derniers[joueur] = [ici, pied]
	if pas.length() > ENJAMBEE_M * 4.0:
		return  # il a volé jusque-là
	var devant := pas.normalized()
	var cote := devant.cross(Vector3.UP)
	var repere := Basis(-cote * pied, Vector3.UP, -devant)  # l'orteil vers l'avant, un pied puis l'autre
	multimesh.set_instance_transform(_rang, Transform3D(repere, ici + cote * pied * ECART_M + Vector3.UP * 0.012))
	multimesh.set_instance_custom_data(_rang, Color(_temps, 0, 0, 0))
	_rang = (_rang + 1) % NOMBRE
