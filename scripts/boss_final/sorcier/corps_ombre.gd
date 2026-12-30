extends "res://scripts/corps_fantome.gd"
## =============================================================================
## corps_ombre.gd — Le corps de ton ombre : le tien, en noir qui s'effiloche, qui fume
## =============================================================================
## Même silhouette et même équipement que le héros (corps_fantome.gd) : on la reconnaît,
## et on ne la confond jamais avec lui. Ni or ni orange ici : ils disent « à parer », et
## c'est l'annonce au sol qui les porte.

const CORPS := preload("res://scripts/boss_final/sorcier/ombre_vivante.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")


## [param allure] : « ton_ombre.allure » de sorcier.json.
func _init(allure: Dictionary) -> void:
	_allure = _allure.merged(allure, true)


# Le corps de noir qui s'effiloche (ombre_vivante.gdshader), quelle que soit la matière
# d'origine : il n'en reste que les trous (des cheveux, une cape effilochée).
func _palie(origine: Material, au_sol: bool) -> ShaderMaterial:
	var trous: Texture2D = null
	if origine is BaseMaterial3D and origine.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		trous = origine.albedo_texture
	var cle := [trous, au_sol]
	if _matieres.has(cle):
		return _matieres[cle]
	var noir := ShaderMaterial.new()
	noir.shader = CORPS
	noir.set_shader_parameter("bruit", BRUIT)
	noir.set_shader_parameter("trous", trous)
	noir.set_shader_parameter("presence", presence)
	_matieres[cle] = noir
	return noir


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
