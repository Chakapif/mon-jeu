extends "res://scripts/corps_fantome.gd"
## =============================================================================
## corps_de_pierre.gd — Le corps du fantôme du héros, taillé dans la pierre
## =============================================================================
## Le même habillage que le fantôme (corps_fantome.gd) : le corps du héros de cette carte,
## ses pièces d'armure, l'arme et le bouclier qu'il portait. Mais tout passe dans une pierre
## usée qui prend la lumière et porte son ombre, et il n'y a pas de brume.

## La pierre (statue_du_vainqueur.gd la fait d'après titres.json).
var pierre: Material


## Rien ne fume autour d'une statue.
func fumer() -> void:
	pass


## Tout ce que [param racine] montre devient pierre.
func palir(racine: Node) -> void:
	for maille: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		if maille.layers == 0 or maille.mesh == null:
			continue
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		maille.material_override = pierre
