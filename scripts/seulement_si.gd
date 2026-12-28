extends Node3D
## =============================================================================
## seulement_si.gd — Un morceau de décor qui n'existe que si son système est allumé
## =============================================================================
## À mettre sur la racine d'une petite scène, avec le nom du système
## (data/systemes.json). Système éteint : tout ce qu'elle contient est retiré.

@export var systeme := ""


# Avant que les enfants entrent dans la carte : ni les chemins des ennemis, ni les
# groupes n'en voient rien.
func _enter_tree() -> void:
	if not Catalogue.systeme_actif(systeme):
		for enfant in get_children():
			enfant.free()
