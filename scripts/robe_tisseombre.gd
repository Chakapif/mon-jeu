extends RefCounted
## =============================================================================
## robe_tisseombre.gd — La cape du héros, en lambeaux tant qu'il est Tisseombre
## =============================================================================
## Pas d'autre corps ni d'autre modèle : la cape de laine du héros (« Heros_Cape »),
## déchirée par robe_tisseombre.gdshader. Ses os à ressort restent : les lanières suivent
## le vent. Un corps sans cette cape ne change pas.
## Les modèles de déchirure sont dans data/facons/tisseombre.json, « robe ».

const MATIERE := preload("res://scripts/robe_tisseombre.gdshader")
const CAPE := "Heros_Cape"

static var _taillees := {}    # maillage d'origine -> le même, avec la place de chaque point

var _cape: MeshInstance3D
var _entiere: Mesh
var _matiere_d_avant: Material
var _matiere := ShaderMaterial.new()
var _repos := 0.7


## Null si le héros n'a pas cette cape.
static func poser(joueur: Node, reglages: Dictionary, coeur: Color, modele := "") -> RefCounted:
	var capes := joueur.get_node("Knight").find_children(CAPE, "MeshInstance3D", true, false)
	if capes.is_empty() or capes[0].mesh == null:
		return null
	var robe: RefCounted = (load("res://scripts/robe_tisseombre.gd") as GDScript).new()
	robe._cape = capes[0]
	robe._entiere = capes[0].mesh
	robe._matiere_d_avant = capes[0].get_surface_override_material(0)
	robe._habiller(coeur)
	robe.choisir(reglages["modeles"][modele if modele != "" else reglages["choisie"]])
	return robe


func porte(piece: MeshInstance3D) -> bool:
	return piece == _cape


## [param modele] : une entrée de « modeles ».
func choisir(modele: Dictionary) -> void:
	_repos = modele["repos"]
	for cle in ["lanieres", "trous", "noircie"]:
		_matiere.set_shader_parameter(cle, float(modele[cle]))
	_matiere.set_shader_parameter("longueur", Vector2(modele["longueur"][0], modele["longueur"][1]))
	avancer(0.0)


## [param part] : 0 hors de la forme, 1 au plus fort. Elle finit de se défaire.
func avancer(part: float) -> void:
	_matiere.set_shader_parameter("dechire", lerpf(_repos, 1.0, part))


func retirer() -> void:
	if is_instance_valid(_cape):
		_cape.mesh = _entiere
		_cape.set_surface_override_material(0, _matiere_d_avant)


func _habiller(coeur: Color) -> void:
	_matiere.shader = MATIERE
	_matiere.set_shader_parameter("coeur", coeur)
	var laine := _cape.get_active_material(0) as BaseMaterial3D
	if laine != null:
		_matiere.set_shader_parameter("teinte", laine.albedo_color)
		_matiere.set_shader_parameter("image_couleur", laine.albedo_texture)
		_matiere.set_shader_parameter("image_relief", laine.normal_texture)
		_matiere.set_shader_parameter("image_matiere", laine.orm_texture if laine is ORMMaterial3D else laine.roughness_texture)
	if not _taillees.has(_entiere):
		_taillees[_entiere] = _tailler(_entiere)
	_cape.mesh = _taillees[_entiere]
	_cape.set_surface_override_material(0, _matiere)


# La hauteur et la largeur de chaque point au repos : une fois plié par le vent, le tissu ne
# saurait plus où il est déchiré.
static func _tailler(entiere: Mesh) -> ArrayMesh:
	var cotes := entiere.surface_get_arrays(0)
	var points: PackedVector3Array = cotes[Mesh.ARRAY_VERTEX]
	var boite := entiere.get_aabb()
	var places := PackedColorArray()
	places.resize(points.size())
	for i in points.size():
		var p := points[i]
		places[i] = Color((p.y - boite.position.y) / boite.size.y,
			(atan2(p.x - boite.get_center().x, boite.end.z - p.z + 0.15) + PI / 2.0) / PI, 0.0)
	cotes[Mesh.ARRAY_COLOR] = places
	var taillee := ArrayMesh.new()
	taillee.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cotes)
	return taillee
