extends "res://scripts/corps_fantome.gd"
## =============================================================================
## corps_ombre.gd — Le corps de ton ombre : le tien, noir, bordé de violet, qui fume
## =============================================================================
## Même silhouette et même équipement que le héros (corps_fantome.gd) : on la reconnaît,
## et on ne la confond jamais avec lui. Ni or ni orange ici : ils disent « à parer », et
## c'est l'annonce au sol qui les porte.

const NOIR := preload("res://scripts/boss_final/sorcier/corps_ombre.gdshader")
const LISERE := preload("res://scripts/boss_final/sorcier/corps_ombre_contour.gdshader")


## [param allure] : « ton_ombre.allure » de sorcier.json.
func _init(allure: Dictionary) -> void:
	_allure = _allure.merged(allure, true)


# Noir partout, quelle que soit la matière d'origine : il n'en reste que les trous (des
# cheveux, une cape effilochée). Le liseré passe derrière.
func _palie(origine: Material, au_sol: bool) -> ShaderMaterial:
	var trous: Texture2D = null
	if origine is BaseMaterial3D and origine.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		trous = origine.albedo_texture
	var cle := [trous, au_sol]
	if _matieres.has(cle):
		return _matieres[cle]
	var lisere := _matiere(LISERE)
	lisere.set_shader_parameter("epaisseur_m", _allure["contour_m"])
	var noir := _matiere(NOIR)
	noir.set_shader_parameter("trous", trous)
	lisere.set_shader_parameter("trous", trous)
	noir.next_pass = lisere
	_matieres[cle] = noir
	_matieres[[lisere, au_sol]] = lisere  # il paraît et se défait avec le corps
	return noir


func _matiere(dessin: Shader) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = dessin
	matiere.set_shader_parameter("violet", Color(str(_allure["contour"])))
	matiere.set_shader_parameter("presence", presence)
	return matiere


# La brume du fantôme traîne au sol ; celle de l'ombre monte de tout le corps.
func fumer() -> void:
	super()
	for fumee in _brumes:
		fumee.position.y = 0.9
		fumee.emission_box_extents = Vector3(0.3, 0.8, 0.22)
		fumee.gravity = Vector3(0.0, 0.7, 0.0)
		fumee.lifetime = 1.6
		fumee.amount = 14
		fumee.scale_amount_min = 0.25
		fumee.scale_amount_max = 0.55
