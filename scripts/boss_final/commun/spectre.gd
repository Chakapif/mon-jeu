extends RefCounted
## =============================================================================
## spectre.gd — Changer un corps en fantôme : le même, en fumée
## =============================================================================
##   Spectre.habiller(corps, Color("ff5a4a"))
## Ses images restent (plumes, écailles) : elles se devinent au milieu, le bord s'allume.

const FUMEE := preload("res://scripts/boss_final/commun/spectre.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")


## [param dense] : au-dessus de 1, il se voit mieux.
static func habiller(corps: Node3D, couleur: Color, dense := 1.0) -> void:
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		var avant := maille.material_override
		for rang in maille.mesh.get_surface_count():
			var peau: Material = avant if avant != null else maille.get_active_material(rang)
			var fumee := ShaderMaterial.new()
			fumee.shader = FUMEE
			fumee.set_shader_parameter("bruit", BRUIT)
			fumee.set_shader_parameter("couleur", couleur)
			fumee.set_shader_parameter("dense", dense)
			if peau is BaseMaterial3D and peau.albedo_texture != null:
				fumee.set_shader_parameter("image", peau.albedo_texture)
				if peau.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					fumee.set_shader_parameter("seuil", 0.4)
			maille.set_surface_override_material(rang, fumee)
		maille.material_override = null
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
