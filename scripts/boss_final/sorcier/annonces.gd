extends RefCounted
## =============================================================================
## annonces.gd — La matière des dessins simples du Sorcier
## =============================================================================
## L'anneau où l'on retombe, celui du sceau, et ce que le regard va emporter sur un sol sans
## morceaux. L'allure des attaques, elle, vient de scenes/effets_zone/ (voir magie.gd).


## La matière d'un dessin ; transparente si [param teinte] l'est.
static func matiere(teinte: Color) -> Material:
	var lueur := StandardMaterial3D.new()
	lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lueur.albedo_color = teinte
	if teinte.a < 1.0:
		lueur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return lueur


## Le même dessin change de couleur, ou devient plus vif quand il se fixe.
static func teinter(image: MeshInstance3D, teinte: Color) -> void:
	(image.material_override as StandardMaterial3D).albedo_color = teinte
