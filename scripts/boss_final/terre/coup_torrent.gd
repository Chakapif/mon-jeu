extends Node3D
## =============================================================================
## coup_torrent.gd — Le torrent d'acide du cœur, couché vers +Z
## =============================================================================
## Donner « demi » et « longueur », puis montrer(front) à chaque pas : jusqu'où il est
## arrivé. lacher(chez) : il se vide sur place, chez un autre, et s'efface tout seul.

const MASSE := preload("res://scripts/boss_final/terre/coup_torrent.gdshader")
const EMBRUNS := preload("res://scripts/boss_final/terre/coup_embruns.gdshader")
const ECLABOUSSURES := preload("res://scripts/boss_final/terre/coup_eclaboussures.gdshader")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const EN_TRAVERS := 26
const LE_LONG := 60
const VIDE_S := 1.7  # il s'affaisse, puis la flaque se retire
const BOUFFEES := 56
const GOUTTES := 70

var demi := 4.5
var longueur := 19.0
var haut_m := 2.8

var _matieres: Array[ShaderMaterial] = []
var _lampe: OmniLight3D
var _vide := -1.0


func _ready() -> void:
	var masse := MeshInstance3D.new()
	masse.mesh = _grille()
	_habiller(masse, MASSE)
	var embruns := _semer(QuadMesh.new(), BOUFFEES, EMBRUNS)
	embruns.material_override.render_priority = 3
	embruns.material_override.set_shader_parameter("planche", Formes.FUMEE)
	var boule := SphereMesh.new()
	boule.radial_segments = 8
	boule.rings = 4
	_semer(boule, GOUTTES, ECLABOUSSURES)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Formes.couleur("acide")
	_lampe.omni_range = longueur
	_lampe.light_energy = 2.0
	add_child(_lampe)
	montrer(0.0)


func _semer(forme: Mesh, nombre: int, shader: Shader) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = nombre
	for i in nombre:
		semis.set_instance_transform(i, Transform3D.IDENTITY)
		semis.set_instance_custom_data(i, Color(randf_range(-1.0, 1.0), (i + randf()) / nombre, randf(), randf()))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	_habiller(noeud, shader)
	return noeud


func montrer(front: float) -> void:
	_regler("front", maxf(front, 0.01))
	_lampe.position = Vector3(0.0, haut_m + 1.0, front * 0.6)


func lacher(chez: Node3D) -> void:
	reparent(chez)
	_vide = 0.0


func _process(delta: float) -> void:
	if _vide < 0.0:
		return
	_vide += delta / VIDE_S
	_regler("reste", maxf(1.0 - _vide, 0.0))
	_lampe.light_energy = 2.0 * maxf(1.0 - _vide, 0.0)
	if _vide >= 1.0:
		queue_free()


func _regler(nom: String, valeur: float) -> void:
	for habit in _matieres:
		habit.set_shader_parameter(nom, valeur)


func _habiller(noeud: GeometryInstance3D, shader: Shader) -> void:
	var habit := ShaderMaterial.new()
	habit.shader = shader
	habit.set_shader_parameter("bruit", Annonces.EffetZone.BRUIT)
	if shader != EMBRUNS:
		habit.set_shader_parameter("sorte", 1)
		habit.set_shader_parameter("teinte", Formes.couleur("acide"))
	habit.set_shader_parameter("demi", demi)
	habit.set_shader_parameter("haut_m", haut_m)
	_matieres.append(habit)
	noeud.material_override = habit
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-demi * 1.5, -1.0, -1.0), Vector3(demi * 3.0, haut_m * 2.5, longueur + 3.0))
	add_child(noeud)


static func _grille() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in LE_LONG + 1:
		for i in EN_TRAVERS + 1:
			outil.set_normal(Vector3.UP)
			outil.add_vertex(Vector3(2.0 * i / EN_TRAVERS - 1.0, float(j) / LE_LONG, 0.0))
	for j in LE_LONG:
		for i in EN_TRAVERS:
			var ici := j * (EN_TRAVERS + 1) + i
			for coin: int in [ici, ici + 1, ici + EN_TRAVERS + 2, ici, ici + EN_TRAVERS + 2, ici + EN_TRAVERS + 1]:
				outil.add_index(coin)
	return outil.commit()
