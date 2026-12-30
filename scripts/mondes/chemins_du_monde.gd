extends "res://scripts/navigation_ennemis.gd"
## =============================================================================
## chemins_du_monde.gd — La carte des chemins d'un autre monde
## =============================================================================
## La même que celle de la forêt (navigation_ennemis.gd), calculée sur la seule
## scène du monde, et rangée à la place où il est posé. Ni les maisons du joueur ni
## l'escalier des îles n'y ont leur place : ils sont sur l'autre carte.

## À quelle distance d'un bord ou d'une paroi passe un chemin (m) : la forêt n'a pas de crevasse.
const ECART := 1.0

## Ce qui se parcourt, dans le repère du monde : la montagne autour n'est pas calculée.
var zone := AABB()
var ecart := ECART


func _init(monde: Node3D, sa_zone: AABB) -> void:
	name = "Chemins"
	_racine = monde
	zone = sa_zone


func _calculer() -> void:
	_maillage.filter_baking_aabb = zone
	_maillage.agent_radius = ecart
	_futur = _maillage.duplicate()
	_futur.clear()
	_debut_calcul = Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(_futur, _geometrie, _calcul_fini)


func _poser() -> void:
	super()
	if _region.is_valid():
		NavigationServer3D.region_set_transform(_region, (_racine as Node3D).global_transform)


func _ecarter_le_bas_de_l_escalier() -> void:
	pass


# L'eau à contourner est celle de la forêt.
func _eau_profonde() -> Dictionary:
	return {}
