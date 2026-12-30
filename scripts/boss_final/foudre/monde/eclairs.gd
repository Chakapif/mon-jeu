extends Node3D
## =============================================================================
## eclairs.gd — Les grands éclairs ramifiés de l'orage, très loin
## =============================================================================
## Deux sortes : ceux qui traversent le ciel sous les nuages, et ceux qui frappent une
## montagne. Tous à plus de 100 m : jamais une attaque. Les formes sont tracées une fois au
## début ; frapper() en choisit une et la rejoue. Entre deux, des éclairs minces filent seuls. Réglages : « eclairs » dans monde_foudre.json.

const ECLAIR := preload("res://scripts/boss_final/foudre/monde/eclair.gdshader")

var _r: Dictionary = ReglagesBossFinal.lire("monde_foudre")["eclairs"]
var _hasard := RandomNumberGenerator.new()
var _traces: Array[Dictionary] = []  # {"forme", "ou" : d'où vient sa lumière}
var _dans_le_ciel := int(_r["dans_le_ciel"])  # les premières traces ; les autres frappent un sommet
var _grand: Trait
var _filant: Trait
var _attente := 0.6


# Un éclair à l'image, avec son âge.
class Trait extends MeshInstance3D:
	var matiere := ShaderMaterial.new()
	var age := INF
	var duree := 1.0
	var rang := -1

	func _init(r: Dictionary, force: float, la_duree: float) -> void:
		duree = la_duree
		matiere.shader = ECLAIR
		matiere.set_shader_parameter("coeur", Color(str(r["coeur"])))
		matiere.set_shader_parameter("halo", Color(str(r["halo"])))
		matiere.set_shader_parameter("large_m", float(r["large_m"]))
		matiere.set_shader_parameter("duree_s", duree)
		matiere.set_shader_parameter("force", force)
		material_override = matiere
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra_cull_margin = 20.0
		visible = false

	func montrer(forme: Mesh, le_rang: int) -> void:
		mesh = forme
		rang = le_rang
		visible = true
		age = 0.0
		matiere.set_shader_parameter("age", age)

	func avancer(delta: float) -> void:
		age += delta
		matiere.set_shader_parameter("age", age)
		visible = age < duree


## [param sommets] : le haut des montagnes, dans le repère de ce nœud.
func preparer(sommets: Array[Vector3]) -> void:
	_hasard.seed = 9
	for i in _dans_le_ciel:
		_traces.append(_traversee(TAU * (i + _hasard.randf_range(-0.2, 0.2)) / _dans_le_ciel))
	for sommet in sommets:
		_traces.append(_chute(sommet))
	_grand = Trait.new(_r, float(_r["force"]), float(_r["duree_s"]))
	_filant = Trait.new(_r, float(_r["filants"]["force"]), float(_r["filants"]["duree_s"]))
	add_child(_grand)
	add_child(_filant)


## Un grand éclair, de préférence là où l'on regarde. Rend d'où vient sa lumière.
func frapper() -> Vector3:
	var rang := _choisir(0, _traces.size())
	_grand.montrer(_traces[rang]["forme"], rang)
	return _traces[rang]["ou"]


# Entre les grands, de minces éclairs filent dans les nuages : ils n'éclairent rien d'autre.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for un: Trait in [_grand, _filant]:
		if un.visible:
			un.avancer(delta)
	_attente -= delta
	if _attente <= 0.0:
		var rythme: Array = _r["filants"]["toutes_les_s"]
		_attente = _hasard.randf_range(float(rythme[0]), float(rythme[1]))
		var rang := _choisir(0, _dans_le_ciel)
		_filant.montrer(_traces[rang]["forme"], rang)


# Au hasard, jamais une trace encore à l'image ; trois fois sur quatre, devant la caméra.
func _choisir(de: int, fin: int) -> int:
	var libres := range(de, fin).filter(func(i: int) -> bool: return i != _grand.rang and i != _filant.rang)
	var camera := get_viewport().get_camera_3d()
	if camera != null and _hasard.randf() < 0.75:
		var devant := -camera.global_basis.z
		var vues := libres.filter(func(i: int) -> bool:
			var ou: Vector3 = _traces[i]["ou"]
			return Vector2(ou.x, ou.z).normalized().dot(Vector2(devant.x, devant.z).normalized()) > 0.72)
		if not vues.is_empty():
			libres = vues
	return libres[_hasard.randi_range(0, libres.size() - 1)]


# Sous le plafond, d'un bord de l'orage à l'autre, avec des branches qui pendent.
func _traversee(angle: float) -> Dictionary:
	var loin := float(_r["loin_m"])
	var ouvert := _hasard.randf_range(0.55, 1.0) * (1.0 if _hasard.randf() < 0.5 else -1.0)
	var a := _direction(angle - ouvert, _hasard.randf_range(0.30, 0.62)) * loin
	var b := _direction(angle + ouvert, _hasard.randf_range(0.22, 0.50)) * loin
	return {"forme": _tracer(a, b, 0.20, Vector3.DOWN), "ou": _direction(angle, 0.42)}


# Du plafond jusqu'au sommet, en biais.
func _chute(sommet: Vector3) -> Dictionary:
	var haut := sommet + Vector3(_hasard.randf_range(-45, 45), float(_r["plafond_m"]), _hasard.randf_range(-45, 45))
	return {"forme": _tracer(haut, sommet, 0.16, Vector3.DOWN), "ou": (sommet + Vector3.UP * 45.0).normalized()}


static func _direction(angle: float, haut: float) -> Vector3:
	return Vector3(sin(angle) * cos(haut), sin(haut), cos(angle) * cos(haut))


func _tracer(a: Vector3, b: Vector3, ecart: float, pend: Vector3) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	_brancher(outil, a, b, ecart, pend, 1.0, 0.0, 1.0, 0)
	return outil.commit()


# Le trait est cassé en deux, encore et encore ; des branches en partent, plus fines.
func _brancher(outil: SurfaceTool, a: Vector3, b: Vector3, ecart: float, pend: Vector3, gros: float, de: float, jusque: float, rang: int) -> void:
	var points := PackedVector3Array([a, b])
	var libre := a.distance_to(b) * ecart
	for coupe in [6, 5, 4][rang]:
		var plus := PackedVector3Array()
		for i in points.size() - 1:
			plus.append(points[i])
			plus.append((points[i] + points[i + 1]) / 2.0 + Vector3(_hasard.randfn(0, 0.5), _hasard.randfn(0, 0.5), _hasard.randfn(0, 0.5)) * libre)
		plus.append(points[-1])
		points = plus
		libre *= 0.52
	var fin := points.size() - 1
	for i in fin:
		var sens := (points[i + 1] - points[i]).normalized()
		var part := float(i) / fin
		var suite := float(i + 1) / fin
		var fine := gros * (1.0 - 0.55 * part)
		var fine2 := gros * (1.0 - 0.55 * suite)
		for coin: Array in [[i, -1.0, part, fine], [i, 1.0, part, fine], [i + 1, 1.0, suite, fine2], [i, -1.0, part, fine], [i + 1, 1.0, suite, fine2], [i + 1, -1.0, suite, fine2]]:
			outil.set_normal(sens)
			outil.set_uv(Vector2(lerpf(de, jusque, coin[2]), coin[1]))
			outil.set_color(Color(coin[3], 0, 0))
			outil.add_vertex(points[coin[0]])
	if rang == 2:
		return
	for k in _hasard.randi_range(5, 8) if rang == 0 else _hasard.randi_range(1, 3):
		var i := _hasard.randi_range(int(fin * 0.08), int(fin * 0.88))
		var part := float(i) / fin
		var sens := (points[mini(i + 3, fin)] - points[i]).normalized()
		var vers := (sens + Vector3(_hasard.randfn(0, 0.45), _hasard.randfn(0, 0.35), _hasard.randfn(0, 0.45)) + pend * 0.45).normalized()
		var long := a.distance_to(b) * _hasard.randf_range(0.14, 0.36) * (1.0 if rang == 0 else 0.7)
		_brancher(outil, points[i], points[i] + vers * long, ecart, pend, gros * 0.45, lerpf(de, jusque, part), lerpf(de, jusque, minf(part + 0.35, 1.0)), rang + 1)
