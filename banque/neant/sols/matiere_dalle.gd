extends Node
## =============================================================================
## matiere_dalle.gd — La matière d'une dalle du Néant (scripts/gestes/dalle.gd)
## =============================================================================

const Ambiance := preload("res://scripts/ambiance.gd")
const Bords := preload("res://scripts/boss_final/decor/bords_dalle.gd")
const Poussiere := preload("res://scripts/boss_final/decor/poussiere_dalle.gd")

var style := "roche"
var textures := {}

var _dalle: Node3D
var _bords: Bords


static func habiller(dalle: Node3D, le_style: String, les_textures: Dictionary) -> Node:
	var matiere := new()
	matiere.name = "Matiere"
	matiere.style = le_style
	matiere.textures = les_textures
	matiere._dalle = dalle
	matiere._bords = Bords.new(dalle)
	matiere.add_child(matiere._bords)
	dalle.add_child(matiere)
	dalle.changer_de_matiere(matiere.creer)
	if le_style == "cendre":
		dalle.add_child(Poussiere.new(dalle))  # pas sous ce nœud-ci : il n'a pas de place
	return matiere


## [param couleur] : noir, ou la couleur de l'élément posé dans ce secteur.
func creer(couleur: Color) -> Material:
	var matiere := ShaderMaterial.new()
	matiere.shader = load("res://scripts/boss_final/decor/dalle_%s.gdshader" % style)
	for nom: String in textures:
		matiere.set_shader_parameter(nom, textures[nom])
	matiere.set_shader_parameter("bords", _bords.get_texture())
	matiere.set_shader_parameter("etendue", _bords.etendue)
	matiere.set_shader_parameter("portee_bord", _bords.portee)
	matiere.set_shader_parameter("element", couleur)
	var ciel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ambiance.CHEMIN_REGLAGES))["ciel"]
	var tour: Array = ciel["rotation_etoiles_deg"]
	matiere.set_shader_parameter("vers_ciel", Basis.from_euler(Vector3(deg_to_rad(tour[0]), deg_to_rad(tour[1]),
		deg_to_rad(tour[2]))) * _dalle.basis.orthonormalized())
	matiere.set_shader_parameter("etoiles", load(ciel["images"]["etoiles"]))
	matiere.set_shader_parameter("nebuleuse", load(ciel["images"]["nebuleuse"]))
	return matiere
