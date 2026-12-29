extends Node3D
## =============================================================================
## epines.gd — Une couronne d'épines de roche noire, la braise dans ses fentes
## =============================================================================
## L'obstacle à traverser au dash (obstacles.gd). frapper() : elle casse et tombe en morceaux,
## puis tout s'efface seul. Purement visuel.

const Roche := preload("res://scripts/effets_zone/roche.gd")
const Remous := preload("res://scripts/boss_final/eau/remous.gd")
const POINTE := preload("res://scripts/effets_zone/pointe.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const NOMBRE := 11
const TOMBE_S := 1.1

var _rayon := 4.0
var _roche: ShaderMaterial
var _age := -1.0


func _init(rayon: float) -> void:
	_rayon = rayon


func _ready() -> void:
	_roche = ShaderMaterial.new()
	_roche.shader = POINTE
	var valeurs := {"bruit": BRUIT, "roche": Color("191c20"), "magie": Color("e0601c"), "couleur": Color("e0601c"),
		"veine_force": 2.4, "part": 1.0, "affleure": 1.0, "jaillit": 1.0, "onde_s": 0.0, "tient_s": 0.02, "defait_s": 0.5}
	for nom: String in valeurs:
		_roche.set_shader_parameter(nom, valeurs[nom])
	var tas := []
	for forme in Roche.FORMES:
		tas.append([])
	for n in NOMBRE:
		var angle := TAU * (n + randf_range(-0.25, 0.25)) / NOMBRE
		var dehors := Vector3(cos(angle), sin(angle), 0.0)
		# Une vers le milieu, une vers le dehors : elles partent du même nœud de roche.
		for vers: Vector3 in [-dehors, dehors]:
			var haut := _rayon * (randf_range(0.5, 0.78) if vers == -dehors else randf_range(0.25, 0.5))
			var travers := (vers + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.35, 0.35))).normalized()
			var pose := Basis(Quaternion(Vector3.UP, travers)) * Basis(Vector3.UP, randf() * TAU)
			tas[randi() % Roche.FORMES].append([Transform3D(pose.scaled_local(Vector3(haut * 0.9, haut, haut * 0.9)),
				dehors * _rayon - travers * haut * 0.06), haut])
	for forme in Roche.FORMES:
		if not tas[forme].is_empty():
			_planter(Roche.pic(forme, 2), tas[forme])


func frapper() -> void:
	if _age >= 0.0:
		return
	_age = 0.0
	var choc := Remous.new("esquiver", _rayon * 1.2)
	add_child(choc)
	choc.frapper()


func _process(delta: float) -> void:
	if _age < 0.0:
		return
	_age += delta
	_roche.set_shader_parameter("age", _age)
	if _age > maxf(TOMBE_S, Remous.APRES_S):
		queue_free()


func _planter(forme: Mesh, places: Array) -> void:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = places.size()
	for i in places.size():
		semis.set_instance_transform(i, places[i][0])
		semis.set_instance_custom_data(i, Color(0.0, randf(), places[i][1], 0.0))
	var image := MultiMeshInstance3D.new()
	image.multimesh = semis
	image.material_override = _roche
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(_rayon * 2.5)
	add_child(image)
