extends RefCounted
## =============================================================================
## annonces.gd — L'allure de ce qui prévient d'un coup du Sorcier, et rien d'autre
## =============================================================================
## Les zones rouges au sol, le jaune à parer, l'anneau où l'on retombe : tout passe par
## ici. Pour les dessiner autrement, changer seulement ce fichier ; les couleurs sont dans
## sorcier.json. La forme et l'endroit, eux, viennent des attaques : ils disent où ça tombe.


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
