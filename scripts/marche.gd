extends Node3D
## =============================================================================
## marche.gd — Le marché du château : deux marchands de plus, et les trois étals
## =============================================================================
## scenes/marche.tscn, aux coordonnées du monde. Les personnages sont ceux de
## pnjs.json ; ce que chacun vend se règle dans marchand.json ("rayons"). Gaspard
## reste dans la carte (main.tscn) : seul son étal est ici. Système
## "trois_marchands" éteint : rien n'est posé, et Gaspard vend tout.

const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Remplacements := preload("res://scripts/remplacements.gd")


# Avant que les enfants entrent dans la carte : la carte des chemins des ennemis
# et les groupes n'en voient rien.
func _enter_tree() -> void:
	if not Catalogue.systeme_actif(Marchand.SYSTEME_TROIS):
		for enfant in get_children():
			enfant.free()
		return
	ObjetsRealistes.garnir(self)
	Remplacements.noter_la_scene(self)
