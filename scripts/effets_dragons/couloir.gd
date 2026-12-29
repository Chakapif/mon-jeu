extends Node3D
## La charge en vol de Vorndrak : le couloir où il va passer. Le dessin seulement ; la zone, le
## moment et les dégâts sont à vol_vorndrak.gd. Un seul dessin opaque (couloir.gdshader).
##
##     couloir.annoncer(part)   # de 0 à 1 : il se forme du dragon vers le bout
##     couloir.passer(metres)   # ce que le dragon a parcouru : tout est soufflé derrière lui
##     couloir.finir()          # il se défait tout seul

const DESSIN := preload("res://scripts/effets_dragons/couloir.gdshader")
const SOUFFLE_S := 0.7    # comme dans le shader
const RETIRE_S := 0.3     # sans passage : tué, ou vol fini

static var _forme: ArrayMesh

var matiere := ShaderMaterial.new()
var eclats: MultiMeshInstance3D
var _longueur := 1.0
var _vitesse := 1.0
var _temps := 0.0
var _passe := -1.0
var _finit := false
var _reste := 1.0


func _init() -> void:
	top_level = true
	add_to_group("effets_dragons")
	matiere.shader = DESSIN


## [param fiche] : « charge_en_vol » ; [param du_dragon] : ses teintes ; [param bord] : celles du geste.
func preparer(depart: Vector3, sens: Vector3, longueur: float, rayon: float, vitesse: float, fiche: Dictionary, du_dragon: Dictionary, bord: Dictionary) -> void:
	global_transform = Transform3D(Basis.looking_at(sens, Vector3.UP, true), depart)
	_longueur = longueur
	_vitesse = vitesse
	var valeurs := {"longueur": longueur, "rayon": rayon, "vitesse": vitesse, "file": fiche["file_m_s"], "lisere": Color(bord["lisere"]),
		"vif": Color(bord["vif"]), "roche": Color(du_dragon["roche"]).darkened(0.55), "feu": Color(du_dragon["coeur"])}
	for nom: String in valeurs:
		matiere.set_shader_parameter(nom, valeurs[nom])
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(depart)
	var grains := PackedFloat32Array()
	for i in roundi(float(fiche["traits_par_m"]) * longueur):
		_grain(grains, hasard.randf(), hasard.randf(), hasard.randf(), 0.0)
	var dents := int(fiche["dents_par_anneau"])
	var anneaux := maxi(floori(longueur / float(fiche["anneaux_m"])), 1)
	for k in anneaux:
		for i in dents:
			_grain(grains, (i + hasard.randf_range(-0.25, 0.25) + 0.5 * (k % 2)) / dents, (k + 0.5 + hasard.randf_range(-0.04, 0.04)) / anneaux, hasard.randf(), 1.0)
	var nuee := MultiMesh.new()
	nuee.transform_format = MultiMesh.TRANSFORM_3D
	nuee.use_custom_data = true
	nuee.mesh = un_eclat()
	nuee.instance_count = grains.size() / 16
	nuee.buffer = grains
	eclats = MultiMeshInstance3D.new()
	eclats.multimesh = nuee
	eclats.material_override = matiere
	eclats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eclats.custom_aabb = AABB(Vector3(-rayon - 5.0, -rayon - 5.0, -2.0), Vector3(rayon * 2.0 + 10.0, rayon * 2.0 + 10.0, longueur + 4.0))
	add_child(eclats)


func annoncer(part: float) -> void:
	matiere.set_shader_parameter("part", clampf(part, 0.0, 1.0))


func passer(metres: float) -> void:
	_passe = metres
	matiere.set_shader_parameter("part", 1.0)
	matiere.set_shader_parameter("passe", _passe)


func finir() -> void:
	_finit = true
	remove_from_group("effets_dragons")


func _process(delta: float) -> void:
	_temps += delta
	matiere.set_shader_parameter("temps", _temps)
	if not _finit:
		return
	if _passe >= _longueur - 0.5:  # il est au bout : les derniers éclats achèvent de voler
		passer(_passe + _vitesse * delta)
		if _passe > _longueur + _vitesse * SOUFFLE_S:
			queue_free()
		return
	_reste -= delta / RETIRE_S
	matiere.set_shader_parameter("reste", maxf(_reste, 0.0))
	if _reste <= 0.0:
		queue_free()


static func _grain(grains: PackedFloat32Array, autour: float, le_long: float, tirage: float, dent: float) -> void:
	grains.append_array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, autour, le_long, tirage, dent])


# Un éclat d'un mètre sur +Z, quatre côtés, la tête plus courte que la queue.
static func un_eclat() -> ArrayMesh:
	if _forme != null:
		return _forme
	var tete := Vector3(0.0, 0.0, 0.5)
	var queue := Vector3(0.0, 0.0, -0.5)
	var tour := [Vector3(0.5, 0.0, 0.12), Vector3(0.0, 0.5, 0.12), Vector3(-0.5, 0.0, 0.12), Vector3(0.0, -0.5, 0.12)]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for i in 4:
		var a: Vector3 = tour[i]
		var b: Vector3 = tour[(i + 1) % 4]
		for point: Vector3 in [tete, b, a, queue, a, b]:  # dans le sens des aiguilles d'une montre, vu de dehors
			outil.add_vertex(point)
	outil.generate_normals()
	_forme = outil.commit()
	return _forme
