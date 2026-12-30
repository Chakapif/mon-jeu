extends "res://scripts/effets_os.gd"
## =============================================================================
## esquilles_os.gd — Les éclats d'os : plaie rouverte (effets_sicaire.gd), mort (effets_os.gd)
## =============================================================================
## Le vol, le rebond et la limite d'effets_os.gd, avec une autre matière : des esquilles
## cassées net, pointues d'un bout et déchirées de l'autre, en vieil ivoire. Chacune a ses
## proportions et sa teinte. Un seul nœud par carte, un seul dessin pour toutes.

const Formes := preload("res://scripts/effets_lances/formes.gd")
const MES_ESQUILLES := "esquilles_os"
const IVOIRE := Color(0.62, 0.54, 0.41)
const IVOIRE_CLAIR := Color(0.80, 0.72, 0.57)  # à la mort : vus de plus loin, souvent à l'ombre
const TERREUX := Color(0.33, 0.26, 0.18)

## Vrai : le nœud de la mort des squelettes, sur la carte d'essai (effets_os.gd).
var de_mort := false

var _proportions: Array[Vector3] = []


## Celui de la carte de cet ennemi, créé au premier besoin.
static func pour(ennemi: Node) -> Node3D:
	var carte := ennemi
	while carte.get_parent() != ennemi.get_tree().root:
		carte = carte.get_parent()
	for noeud in ennemi.get_tree().get_nodes_in_group(MES_ESQUILLES):
		if noeud.get_parent() == carte:
			return noeud
	var neuf: Node3D = (load("res://scripts/esquilles_os.gd") as GDScript).new()
	carte.add_child(neuf)
	return neuf


func _ready() -> void:
	super()
	if not de_mort:  # la mort des squelettes a son propre nœud, trouvé par effets_os.gd
		remove_from_group(GROUPE)
		add_to_group(MES_ESQUILLES)
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.roughness = 0.95
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	_eclats = MultiMesh.new()
	_eclats.transform_format = MultiMesh.TRANSFORM_3D
	_eclats.use_colors = true
	_eclats.mesh = _esquille()
	_eclats.instance_count = MAX_ECLATS
	_dessin.multimesh = _eclats
	_dessin.material_override = matiere
	for i in MAX_ECLATS:
		# De 7 à 16 cm de long, trois à cinq de large.
		_proportions.append(Vector3(randf_range(0.13, 0.24), randf_range(0.09, 0.17), randf_range(0.06, 0.125)) * (1.4 if de_mort else 1.0))
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_eclats.set_instance_color(i, (IVOIRE_CLAIR if de_mort else IVOIRE).lerp(TERREUX, pow(randf(), 1.6)))


func _avancer_eclat(i: int, delta: float) -> void:
	var vole: bool = _os[i]["vie"] > 0.0
	super(i, delta)
	if vole:
		_eclats.set_instance_transform(i, _eclats.get_instance_transform(i).scaled_local(_proportions[i]))


# Un os fendu en long : trois faces inégales, une pointe devant, deux dents derrière.
static func _esquille() -> ArrayMesh:
	var a := [Vector3(-0.09, -0.05, -0.30), Vector3(0.11, -0.03, -0.22), Vector3(0.0, 0.10, -0.34)]
	var b := [Vector3(-0.12, -0.03, 0.08), Vector3(0.08, -0.07, 0.16), Vector3(0.03, 0.09, 0.02)]
	var pointe := Vector3(0.05, -0.01, 0.68)
	var dent := Vector3(-0.07, 0.03, -0.62)
	var petite := Vector3(0.09, 0.01, -0.44)
	var faces := []
	for i in 3:
		var j := (i + 1) % 3
		faces += [a[i], a[j], b[i], b[i], a[j], b[j], b[i], b[j], pointe]
	faces += [a[0], a[1], dent, a[1], petite, dent, a[1], a[2], petite, a[2], dent, petite, a[2], a[0], dent]
	return Formes._facettes(faces)
