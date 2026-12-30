extends Node
## =============================================================================
## sol_neant.gd — La matière des deux dalles du Néant (scripts/gestes/deux_dalles.gd)
## =============================================================================
##   SolNeant.habiller(terrain)
## À appeler une fois, les dalles remplies. Une pierre qui s'effrite, le bord des trous en
## violet, et la poussière qui en tombe ; avant une bascule, l'abri est en lumière pâle et
## froide. Rien d'autre ne change : ni la forme, ni la collision. dalle.peindre() continue de
## marcher : sa couleur teinte la pierre d'un secteur, noir voulant dire « aucun élément ».
## Réglages : « sol » dans decor.json.

const Bords := preload("res://scripts/boss_final/decor/bords_dalle.gd")
const Poussiere := preload("res://scripts/boss_final/decor/poussiere_dalle.gd")
const Eclats := preload("res://scripts/boss_final/decor/eclats_dalle.gd")
const PoussiereAnnonce := preload("res://scripts/boss_final/decor/poussiere_annonce.gd")
const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const DOSSIER := "res://assets/boss_final/neant/"
const IMAGES := {"sol": "sol.webp", "relief": "sol_relief.webp", "sable": "sable.webp",
	"sable_relief": "sable_relief.webp", "roche": "roche.webp", "roche_relief": "roche_relief.webp", "bruit": "bruit.png"}

var _bords: Bords
var _reglages: Dictionary = ReglagesBossFinal.lire("decor")["sol"]


## [param dalles] : deux_dalles.gd, ou ce qui en hérite.
static func habiller(dalles: Node3D) -> void:
	var bas := habiller_une(dalles.bas)
	var haut := habiller_une(dalles.haut)
	dalles.lueurs = {dalles.bas: bas._creer_l_abri(haut), dalles.haut: haut._creer_l_abri(bas)}


## Une dalle seule, sans l'abri.
static func habiller_une(dalle: Node3D) -> Node:
	var matiere := new()
	matiere.name = "SolNeant"
	matiere._bords = Bords.new(dalle)
	matiere.add_child(matiere._bords)
	dalle.add_child(matiere)
	var noir: Array[Color] = [Color.BLACK]
	dalle.teintes = noir
	dalle.changer_de_matiere(matiere._creer)
	dalle.add_child(Poussiere.new(dalle, matiere._reglages))
	if dalle is DalleEnMorceaux:
		dalle.add_child(Eclats.new(dalle, matiere._reglages))
		dalle.add_child(PoussiereAnnonce.new(dalle, matiere._reglages))
	return matiere


# [param couleur] : noir, ou la couleur de l'élément posé dans ce secteur.
func _creer(couleur: Color) -> Material:
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/boss_final/decor/sol_neant.gdshader")
	for nom: String in IMAGES:
		matiere.set_shader_parameter(nom, load(DOSSIER + IMAGES[nom]))
	for nom: String in ["pierre", "couleur_roche", "couleur_bord", "couleur_vide", "couleur_annonce", "couleur_braise"]:
		matiere.set_shader_parameter(nom, Color(str(_reglages[nom])))
	for nom: String in ["force_bord", "effrite_m"]:
		matiere.set_shader_parameter(nom, float(_reglages[nom]))
	matiere.set_shader_parameter("bords", _bords.get_texture())
	matiere.set_shader_parameter("etendue", _bords.etendue)
	matiere.set_shader_parameter("portee_bord", _bords.portee)
	matiere.set_shader_parameter("element", couleur)
	return matiere


# La lueur de l'abri quand cette dalle est en bas et [param autre] en haut.
func _creer_l_abri(autre: Node) -> Material:
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/boss_final/decor/abri.gdshader")
	matiere.set_shader_parameter("couleur", Color(str(_reglages["couleur_abri"])))
	matiere.set_shader_parameter("bruit", load(DOSSIER + IMAGES["bruit"]))
	matiere.set_shader_parameter("bords", _bords.get_texture())
	matiere.set_shader_parameter("dessus", autre._bords.get_texture())
	matiere.set_shader_parameter("etendue", _bords.etendue)
	matiere.set_shader_parameter("etendue_dessus", autre._bords.etendue)
	matiere.set_shader_parameter("portee_bord", _bords.portee)
	if get_parent() is DalleEnMorceaux:
		get_parent().suivre(matiere)
	return matiere
