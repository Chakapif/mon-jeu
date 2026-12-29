extends Node3D
## =============================================================================
## sillon.gd — Le Ver rampe sous le sable : une ligne qui avance, et qu'on guide
## =============================================================================
## Elle part de l'endroit où il s'enfonce. Sa tête tourne vers le bruit, mais pas vite :
## en courant, on lui fait dessiner une courbe ; sans bruit, elle continue tout droit.
## Un peu moins rapide que nous, puis elle accélère. phase_sol.gd décide de ce qui se
## passe quand elle arrive quelque part. Réglages : terre.json, « sol », « ligne ».
##
## Le sable se soulève et se fend sur son passage ; la trace retombe peu à peu.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const FENTE := preload("res://scripts/boss_final/terre/fente_du_sable.gdshader")
const Fondu := preload("res://scripts/fondu_arbres.gd")
const PAS_M := 0.5       # entre deux points de la trace
const TALUS_M := 1.5     # demi-largeur du sable soulevé
const FENTE_M := 0.28
const HAUT_M := 0.7      # juste derrière la tête

## Sa tête, au ras du sable, dans le monde.
var tete := Vector3.ZERO
## Où elle va, comme le cap du héros : atan2(x, z).
var cap := 0.0
var allure := 0.0

var _reglages: Dictionary
var _temps := 0.0
var _trace: Array = []   # {point, age}, du plus vieux au plus récent
var _bosse: MeshInstance3D
var _sable: MeshInstance3D
var _fente: MeshInstance3D
var _gerbe: CPUParticles3D
var _brume: CPUParticles3D  # la poussière qu'elle traîne


func preparer(reglages: Dictionary) -> void:
	_reglages = reglages
	var dome := SphereMesh.new()
	dome.radius = 1.7
	dome.height = 1.7
	dome.is_hemisphere = true
	_bosse = Formes.maille(dome, Formes.Chairs.a_plat("sable"))
	_bosse.scale.z = 1.7
	Fondu.effacer_aussi(_bosse, float(Formes.reglages()["ver"]["opacite_devant"]))
	add_child(_bosse)
	_sable = Formes.maille(ArrayMesh.new(), Formes.Chairs.a_plat("sable"))
	_fente = Formes.maille(ArrayMesh.new(), lueur())
	for piece: MeshInstance3D in [_sable, _fente]:
		piece.top_level = true
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(piece)
	_gerbe = CPUParticles3D.new()
	_gerbe.amount = 130
	_gerbe.lifetime = 0.6
	_gerbe.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_gerbe.emission_sphere_radius = 1.2
	_gerbe.direction = Vector3.UP
	_gerbe.spread = 35.0
	_gerbe.initial_velocity_min = 2.0
	_gerbe.initial_velocity_max = 6.0
	_gerbe.scale_amount_min = 0.35
	_gerbe.scale_amount_max = 1.3
	_gerbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gerbe.mesh = Formes.grain(0.13, Formes.couleur("sable_leve").darkened(0.25))
	add_child(_gerbe)
	_brume = Formes.poussiere(1.3, 48, 2.6)
	add_child(_brume)
	cacher()


## La matière de la fente, seule chose à changer pour lui donner un autre style.
static func lueur() -> Material:
	var habit := ShaderMaterial.new()
	habit.shader = FENTE
	Annonces.teinter(habit, "esquiver")
	return habit


## Il s'enfonce en [param depuis], tourné vers [param vers] : la ligne part de là.
func partir(depuis: Vector3, vers: Vector3) -> void:
	tete = depuis
	cap = atan2(vers.x - depuis.x, vers.z - depuis.z)
	allure = float(_reglages["allure"])
	_temps = 0.0
	_trace.clear()
	_bosse.visible = true
	_gerbe.emitting = true
	_brume.emitting = true
	_poser()
	_bosse.reset_physics_interpolation()


## Une image de poursuite. [param bruit] : l'endroit (Vector3) qu'il entend, ou null.
func avancer(delta: float, bruit: Variant) -> void:
	_temps += delta
	if bruit != null:
		var voulu := atan2(bruit.x - tete.x, bruit.z - tete.z)
		# Plus vite, mais pas plus large : lancée, elle sortait de l'île et on lui échappait
		# sans rien faire.
		var elan := allure / float(_reglages["allure"])
		cap = rotate_toward(cap, voulu, deg_to_rad(float(_reglages["virage_deg_s"])) * elan * delta)
	if _temps > float(_reglages["elan_apres_s"]):
		allure = minf(allure + float(_reglages["elan_m_s2"]) * delta, float(_reglages["allure_max"]))
	_glisser(Vector3(sin(cap), 0.0, cos(cap)) * allure * delta)


## Droit sur [param but], à [param vite] mètres par seconde : il rôde, ou il va frapper.
func aller(but: Vector3, vite: float, delta: float) -> void:
	var vers := but - tete
	vers.y = 0.0
	if vers.length() > 0.05:
		cap = rotate_toward(cap, atan2(vers.x, vers.z), 6.0 * delta)
	_bosse.visible = true
	_gerbe.emitting = true
	_brume.emitting = true
	_glisser(vers.limit_length(vite * delta))


## Il ne rampe plus. La trace, elle, retombe à son rythme.
func finir() -> void:
	_bosse.visible = false
	_gerbe.emitting = false
	_brume.emitting = false


func cacher() -> void:
	finir()
	_trace.clear()
	_dessiner()


## Vrai si [param point] est à moins de [param rayon] mètres de ce qu'elle vient de
## parcourir, depuis [param avant].
func passe_sur(point: Vector3, rayon: float, avant: Vector3) -> bool:
	var de := Vector2(avant.x, avant.z)
	var a := Vector2(tete.x, tete.z)
	var ici := Vector2(point.x, point.z)
	return Geometry2D.get_closest_point_to_segment(ici, de, a).distance_to(ici) <= rayon


func _glisser(pas: Vector3) -> void:
	tete += pas
	if _trace.is_empty() or tete.distance_to(_trace[-1]["point"]) >= PAS_M:
		_trace.append({"point": tete, "age": 0.0})
	_poser()


func _poser() -> void:
	_bosse.global_position = tete
	_bosse.rotation.y = cap
	_gerbe.global_position = tete
	_brume.global_position = tete + Vector3.UP * 0.5


# --- La trace ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _trace.is_empty():
		return
	for point in _trace:
		point["age"] += delta
	while not _trace.is_empty() and _trace[0]["age"] > float(_reglages["trace_s"]):
		_trace.pop_front()
	_dessiner()


# Un talus de sable et, au milieu, la fente. Les deux s'aplatissent et se referment en
# vieillissant.
func _dessiner() -> void:
	var points := _trace.duplicate()
	if _bosse.visible and not points.is_empty():
		points.append({"point": tete, "age": 0.0})
	for piece: MeshInstance3D in [_sable, _fente]:
		piece.global_transform = Transform3D.IDENTITY
		(piece.mesh as ArrayMesh).clear_surfaces()
	if points.size() < 2:
		return
	var talus := SurfaceTool.new()
	var fente := SurfaceTool.new()
	talus.begin(Mesh.PRIMITIVE_TRIANGLES)
	fente.begin(Mesh.PRIMITIVE_TRIANGLES)
	var avant_talus: Array[Vector3] = []
	var avant_fente: Array[Vector3] = []
	for i in points.size():
		var ici: Vector3 = points[i]["point"]
		var sens: Vector3 = points[mini(i + 1, points.size() - 1)]["point"] - points[maxi(i - 1, 0)]["point"]
		sens.y = 0.0
		if sens.length() < 0.01:
			continue
		var cote := sens.normalized().cross(Vector3.UP)
		var frais: float = 1.0 - clampf(points[i]["age"] / float(_reglages["trace_s"]), 0.0, 1.0)
		# Des mottes : deux bords jamais droits, toujours les mêmes au même endroit.
		var motte := 0.75 + 0.25 * sin(ici.x * 5.1 + ici.z * 3.7)
		var haut := HAUT_M * frais * motte
		var large := TALUS_M * lerpf(0.5, 1.0, frais)
		var bord := FENTE_M * frais * motte
		var talus_ici: Array[Vector3] = [ici - cote * large, ici - cote * large * 0.45 + Vector3.UP * haut,
			ici + cote * large * 0.45 + Vector3.UP * haut * 0.9, ici + cote * large]
		var fente_ici: Array[Vector3] = [ici - cote * bord + Vector3.UP * (haut + 0.03), ici + cote * bord + Vector3.UP * (haut + 0.03)]
		_relier(talus, avant_talus, talus_ici)
		_relier(fente, avant_fente, fente_ici)
		avant_talus = talus_ici
		avant_fente = fente_ici
	talus.generate_normals()
	fente.generate_normals()
	talus.commit(_sable.mesh)
	fente.commit(_fente.mesh)


static func _relier(outil: SurfaceTool, avant: Array[Vector3], ici: Array[Vector3]) -> void:
	for k in avant.size() - 1:
		var coins := [[avant, k], [ici, k], [ici, k + 1], [avant, k], [ici, k + 1], [avant, k + 1]]
		for coin: Array in coins:
			outil.set_uv(Vector2(float(coin[1]) / (ici.size() - 1), 0.0))
			outil.add_vertex(coin[0][coin[1]])
