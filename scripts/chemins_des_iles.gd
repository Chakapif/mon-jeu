extends "res://scripts/mondes/chemins_du_monde.gd"
## =============================================================================
## chemins_des_iles.gd — La carte des chemins des îles volantes
## =============================================================================
## La carte du sol (navigation_ennemis.gd) est lue avant que les îles existent : leurs
## gardiens allaient tout droit et restaient contre un arbre. Celle-ci ne lit que les
## îles, une fois, quand elles sont là ; le calcul se fait en tâche de fond.
## Système « chemins_des_iles », créée par gardiens_iles.gd.
##
## Elle est lue avant que les barrières des ponts soient posées : la carte ne les connaît
## pas. Elle sert à marcher sur une île, pas à passer de l'une à l'autre.

## Les arbres sont serrés : de grandes cases boucheraient le passage entre eux.
const CASE_FINE := 0.25
## Le corps d'un gardien fait 0,7 m de rayon (ennemi.gd, _prendre_du_volume()).
const ECART_FIN := 0.75


func _init(iles: Node3D) -> void:
	super(iles, AABB())  # sans zone : toutes les îles
	ecart = ECART_FIN


func _calculer() -> void:
	_maillage.cell_size = CASE_FINE
	NavigationServer3D.map_set_cell_size(_carte, CASE_FINE)
	super()


func _poser() -> void:
	super()
	if is_inside_tree():
		get_node("/root/Debug").noter("iles", "carte des chemins prête : %d polygones, lecture %d ms, calcul %d ms" % [
			nombre_polygones, duree_lecture_ms, duree_calcul_ms])


## Les brèches et les portes sont celles du château, au sol.
func ouvrir_passage(_cle: String, _milieu: Vector3, _travers: Vector3, _cote: Vector3, _detour := 0.0, _barre := 0.0) -> void:
	pass
