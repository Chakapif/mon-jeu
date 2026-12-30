extends Node3D
## =============================================================================
## trace_de_braises.gd — Les deux bords de ce qui va passer dans le ciel
## =============================================================================
## Une attaque en vol n'a pas de sol où s'annoncer. Deux files de petites braises, très
## vives au cœur, qui filent et s'éteignent dans une fumée fine, marquent les bords exacts de
## son passage : on sort de l'autre côté de l'une des deux. Le milieu reste vide, le dragon
## se voit toujours. Rien ne naît près de la caméra.
##
##     var trace := Trace.poser(parent, points, Vector3.ZERO, 3.0, 1.3, 28.0)
##     trace.passer(metres)   # le dragon en est là : tout est soufflé derrière lui
##     trace.finir()          # il se défait tout seul
##
## Les grains viennent d'effets_dragons/nuees.gd ; poser() rend null s'ils manquent. Purement
## visuel : la zone et le moment sont à vol_vorndrak.gd.

const NUEES := "res://scripts/effets_dragons/nuees.gd"
const GESTES := "res://scripts/bdd/data/effets_zone.json"
const PAR_M := 16.0           # braises par mètre de bord
const LOIN_DE_LA_CAMERA := 5.0
const DEFAIT_S := 1.2

var _points: PackedVector3Array
var _cotes: Array[Vector3] = []   # par point : du milieu vers l'un des bords
var _vitesse := 1.0
var _nuees: Array[MultiMeshInstance3D] = []
var _gerbe: MultiMeshInstance3D
var _temps := 0.0
var _gerbe_temps := 0.0
var _finit := -1.0


## [param points] : le milieu du passage. [param axe] : de quel côté sont ses bords ; nul : à
## gauche et à droite. [param demi] : du milieu à un bord.
static func poser(parent: Node, points: PackedVector3Array, axe: Vector3, demi: float, annonce_s: float, vitesse: float) -> Node3D:
	if not Catalogue.systeme_actif("effets_dragons") or not ResourceLoader.exists(NUEES):
		return null
	var trace: Node3D = (load("res://scripts/duel_dragons/trace_de_braises.gd") as GDScript).new()
	parent.add_child(trace)
	trace._preparer(points, axe, demi, annonce_s, vitesse)
	return trace


func _init() -> void:
	top_level = true
	add_to_group("effets_dragons")


func _preparer(points: PackedVector3Array, axe: Vector3, demi: float, annonce_s: float, vitesse: float) -> void:
	_points = points
	_vitesse = vitesse
	var milieu := Vector3.ZERO
	for p in points:
		milieu += p / points.size()
	global_transform = Transform3D(Basis.IDENTITY, milieu)
	for i in points.size():
		var sens := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		_cotes.append((axe if axe != Vector3.ZERO else sens.cross(Vector3.UP)).normalized() * demi)
	var camera := get_viewport().get_camera_3d()
	var oeil := camera.global_position if camera != null else Vector3.INF
	var long := longueur()
	var nuees: GDScript = load(NUEES)
	var braises := PackedFloat32Array()
	var fumee := PackedFloat32Array()
	var gerbe := PackedFloat32Array()
	for cote: float in [-1.0, 1.0]:
		for i in roundi(long * PAR_M):
			var metres := randf() * long
			var ou := _bord(metres, cote) + _alea() * 0.13
			if ou.distance_to(oeil) < LOIN_DE_LA_CAMERA:
				continue
			# Elles s'allument du dragon vers le bout, pendant la première moitié de l'annonce.
			nuees.grain(braises, ou - milieu, _sens(metres) * randf_range(1.5, 4.5) + _alea() * 0.5,
				metres / long * annonce_s * 0.5 + randf() * 0.8, randf_range(0.45, 0.8), randf_range(0.05, 0.12),
				Vector3(-0.8, 0.6, 1.0), randf(), 0.0, 0.0, 2.2)
		for i in roundi(long * 1.4):
			var metres := randf() * long
			var ou := _bord(metres, cote)
			if ou.distance_to(oeil) < LOIN_DE_LA_CAMERA + 2.0:
				continue
			nuees.grain(fumee, ou - milieu, Vector3.UP * randf_range(0.2, 0.7) + _sens(metres) * 0.8,
				metres / long * annonce_s * 0.5 + randf() * 0.8, randf_range(0.9, 1.4), randf_range(0.5, 0.9),
				Vector3(0.0, 0.4, randf_range(-0.6, 0.6)), randf(), 0.8)
		# Au passage : tout part vers dehors, là où le dragon vient de passer.
		for i in roundi(long * 7.0):
			var metres := randf() * long
			var ou := _bord(metres, cote)
			if ou.distance_to(oeil) < LOIN_DE_LA_CAMERA:
				continue
			var dehors := (ou - _au_milieu(metres)).normalized()
			nuees.grain(gerbe, ou - milieu, dehors * randf_range(2.0, 8.0) + _sens(metres) * randf_range(4.0, 11.0) + _alea(),
				metres / vitesse, randf_range(0.5, 1.0), randf_range(0.06, 0.15), Vector3(3.0, 1.2, 1.0), randf(), 0.0, 0.0, 1.8)
	# L'or dit « pare », la braise dit « écarte-toi » : la même braise que partout.
	var bord: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GESTES))["gestes"]["esquiver"]
	var teinte := Color(String(bord["lisere"]))
	var coeur := Color(String(bord["vif"])).lerp(Color(1.0, 0.93, 0.75), 0.6)
	_nuees.append(nuees.nuee(self, nuees.FUMEE, nuees.carre(), fumee,
		{"teinte": Color(0.07, 0.065, 0.06), "lueur": teinte, "braise": 0.9, "boucle_s": 1.4, "opacite": 0.3}))
	_nuees.append(nuees.nuee(self, nuees.ETINCELLES, nuees.carre(), braises,
		{"teinte": teinte, "coeur": coeur, "boucle_s": 0.8, "energie": 3.4}))
	_gerbe = nuees.nuee(self, nuees.ETINCELLES, nuees.carre(), gerbe, {"teinte": teinte, "coeur": coeur, "energie": 3.0})
	_gerbe.visible = false
	for nuage: MultiMeshInstance3D in [_nuees[0], _nuees[1], _gerbe]:
		nuage.custom_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)


func longueur() -> float:
	var somme := 0.0
	for i in _points.size() - 1:
		somme += _points[i].distance_to(_points[i + 1])
	return somme


# Le bout où tombe ce mètre : [indice, part].
func _ou(metres: float) -> Array:
	for i in _points.size() - 1:
		var bout := _points[i].distance_to(_points[i + 1])
		if metres <= bout or i == _points.size() - 2:
			return [i, clampf(metres / maxf(bout, 0.001), 0.0, 1.0)]
		metres -= bout
	return [0, 0.0]


func _au_milieu(metres: float) -> Vector3:
	var ici := _ou(metres)
	var i: int = ici[0]
	return _points[i].lerp(_points[i + 1], ici[1])


func _sens(metres: float) -> Vector3:
	var i: int = _ou(metres)[0]
	return (_points[i + 1] - _points[i]).normalized()


func _bord(metres: float, cote: float) -> Vector3:
	var ici := _ou(metres)
	var i: int = ici[0]
	return _au_milieu(metres) + _cotes[i].lerp(_cotes[i + 1], ici[1]) * cote


static func _alea() -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))


## Le dragon a parcouru [param metres].
func passer(metres: float) -> void:
	_gerbe.visible = true
	_gerbe_temps = maxf(_gerbe_temps, metres / _vitesse)
	for nuage in _nuees:
		nuage.material_override.set_shader_parameter("force", 0.35)


func finir() -> void:
	if _finit >= 0.0:
		return
	_finit = DEFAIT_S
	remove_from_group("effets_dragons")
	for nuage in _nuees:
		nuage.visible = false


func _process(delta: float) -> void:
	_temps += delta
	for nuage in _nuees:
		nuage.material_override.set_shader_parameter("temps", _temps)
	if _finit >= 0.0:
		_finit -= delta
		_gerbe_temps += delta
		if _finit <= 0.0:
			queue_free()
	_gerbe.material_override.set_shader_parameter("temps", _gerbe_temps)
