extends Node3D
## =============================================================================
## eclairs.gd — Les grands éclairs ramifiés de l'orage, très loin
## =============================================================================
## Deux sortes : ceux qui traversent le ciel sous les nuages, et ceux qui frappent une
## montagne. Tous à plus de 100 m : jamais une attaque. Les formes sont tracées une fois au
## début ; frapper() en choisit une et la rejoue. Réglages : « eclairs » dans monde_foudre.json.

const ECLAIR := preload("res://scripts/boss_final/foudre/monde/eclair.gdshader")

var _r: Dictionary = ReglagesBossFinal.lire("monde_foudre")["eclairs"]
var _hasard := RandomNumberGenerator.new()
var _traces: Array[Dictionary] = []  # {"forme", "ou" : d'où vient sa lumière}
var _trait := MeshInstance3D.new()
var _matiere := ShaderMaterial.new()
var _age := INF
var _duree := float(_r["duree_s"])
var _dernier := -1


## [param sommets] : le haut des montagnes, dans le repère de ce nœud.
func preparer(sommets: Array[Vector3]) -> void:
	_hasard.seed = 9
	for i in int(_r["dans_le_ciel"]):
		_traces.append(_traversee(TAU * (i + _hasard.randf_range(-0.2, 0.2)) / int(_r["dans_le_ciel"])))
	for sommet in sommets:
		_traces.append(_chute(sommet))
	_matiere.shader = ECLAIR
	_matiere.set_shader_parameter("coeur", Color(str(_r["coeur"])))
	_matiere.set_shader_parameter("halo", Color(str(_r["halo"])))
	_matiere.set_shader_parameter("large_m", float(_r["large_m"]))
	_matiere.set_shader_parameter("duree_s", _duree)
	_matiere.set_shader_parameter("force", float(_r["force"]))
	_trait.material_override = _matiere
	_trait.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trait.extra_cull_margin = 20.0
	_trait.visible = false
	add_child(_trait)


## Un éclair, au hasard mais jamais deux fois le même de suite. Rend d'où vient sa lumière.
func frapper() -> Vector3:
	var rang := _hasard.randi_range(0, _traces.size() - 2)
	if rang >= _dernier and _dernier >= 0:
		rang += 1
	_dernier = rang
	_trait.mesh = _traces[rang]["forme"]
	_trait.visible = true
	_age = 0.0
	_matiere.set_shader_parameter("age", _age)
	return _traces[rang]["ou"]


func _process(delta: float) -> void:
	if not _trait.visible:
		return
	_age += delta
	_matiere.set_shader_parameter("age", _age)
	_trait.visible = _age < _duree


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
