extends RefCounted
## =============================================================================
## foule_yeux.gd — Les yeux rouges d'un ennemi féroce
## =============================================================================
## Aucune lampe : la couleur se voit seule dans le noir. Où sont ses yeux : « yeux », dans
## les « habits » de la carte (mines/assauts_ennemis.json). « peints » : dans sa texture, et
## la même matière sert à tous ceux qui ont la même peau. [x, y, z] : cachés par un casque,
## deux points posés là, de chaque côté du nez. Rien d'écrit : ses yeux ne changent pas.

const Assaut := preload("res://scripts/assaut.gd")
const PEINTS := preload("res://scripts/foule_yeux.gdshader")
const ROUGE := Color(1.0, 0.1, 0.03)
const POINT_M := 0.035
const TETE := "Head"

static var _peaux := {}   # la matière de tous les jours -> la même, les yeux rouges
static var _points := {}  # maillage -> ses deux points

var _allumes := {}        # ennemi -> [son maillage, sa matière de tous les jours ou ses points]


func rouges(ennemi: Node3D) -> bool:
	return _allumes.has(ennemi)


## Allume ceux qui viennent d'entrer dans [param feroces], éteint ceux qui n'y sont plus.
func suivre(feroces: Dictionary) -> void:
	for ennemi in _allumes.keys():
		if not is_instance_valid(ennemi) or not ennemi.est_vivant() or not feroces.has(ennemi):
			_eteindre(ennemi)
	for ennemi in feroces:
		if is_instance_valid(ennemi) and ennemi.est_vivant() and not _allumes.has(ennemi):
			_allumer(ennemi)


static func matiere_des_points() -> Material:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = ROUGE
	return matiere


static func aux_yeux_rouges(peau: BaseMaterial3D) -> Material:
	if not _peaux.has(peau):
		var rouge := ShaderMaterial.new()
		rouge.shader = PEINTS
		rouge.set_shader_parameter("peau", peau.albedo_texture)
		rouge.set_shader_parameter("teinte", peau.albedo_color)
		rouge.set_shader_parameter("rugosite", peau.roughness)
		rouge.set_shader_parameter("rouge", ROUGE)
		_peaux[peau] = rouge
	return _peaux[peau]


func _allumer(ennemi: Node3D) -> void:
	var yeux: Variant = Assaut.reglages().get("habits", {}).get(ennemi.id_pnj, {}).get("yeux")
	var mailles: Array = ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false)
	if yeux == null or mailles.is_empty():
		return
	var maille: MeshInstance3D = mailles[0]
	if yeux is Array:
		_allumes[ennemi] = [maille, _poser_deux_points(maille, Vector3(yeux[0], yeux[1], yeux[2]))]
	else:
		var peau := maille.get_surface_override_material(0) as BaseMaterial3D
		if peau != null:
			_allumes[ennemi] = [maille, peau]
			maille.set_surface_override_material(0, aux_yeux_rouges(peau))


func _eteindre(ennemi: Variant) -> void:
	var avant: Array = _allumes[ennemi]
	_allumes.erase(ennemi)
	if not is_instance_valid(avant[0]):
		return
	if avant[1] is Material:
		avant[0].set_surface_override_material(0, avant[1])
	elif is_instance_valid(avant[1]):
		avant[1].queue_free()


# Accrochés à l'os de la tête, comme une arme à la main (ennemis_habit.gd).
func _poser_deux_points(maille: MeshInstance3D, ou: Vector3) -> MeshInstance3D:
	if not _points.has(maille.mesh):
		_points[maille.mesh] = _deux_points(maille.skin, ou)
	var points := MeshInstance3D.new()
	points.name = "YeuxRouges"
	points.mesh = _points[maille.mesh]
	points.skin = maille.skin
	points.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	maille.get_parent().add_child(points)
	points.transform = maille.transform
	points.skeleton = points.get_path_to(maille.get_node(maille.skeleton))
	return points


static func _deux_points(peau: Skin, ou: Vector3) -> ArrayMesh:
	var tete := 0
	for i in peau.get_bind_count():
		if peau.get_bind_name(i) == TETE:
			tete = i
	var boule := SphereMesh.new()
	boule.radius = POINT_M
	boule.height = POINT_M * 2.0
	boule.radial_segments = 8
	boule.rings = 3
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sommets: Array = boule.get_mesh_arrays()
	for cote in [-1.0, 1.0]:
		for i: int in sommets[Mesh.ARRAY_INDEX]:
			outil.set_normal(sommets[Mesh.ARRAY_NORMAL][i])
			outil.set_bones(PackedInt32Array([tete, 0, 0, 0]))
			outil.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			outil.add_vertex(sommets[Mesh.ARRAY_VERTEX][i] + ou * Vector3(cote, 1.0, 1.0))
	outil.index()
	outil.set_material(matiere_des_points())
	return outil.commit()
