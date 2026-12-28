extends RefCounted
## =============================================================================
## resistances.gd — Un ennemi peut encaisser moins un élément
## =============================================================================
## Deux données, toutes deux facultatives :
##   - l'élément d'un sort : "element": "feu" (capacites.json) ;
##   - la résistance d'un ennemi : "resistances": {"feu": 0.5} dans ses données
##     (pnjs.json, ou la fiche d'un miniboss). 0.5 : la moitié du coup est retirée.
## Sans l'une ou sans l'autre, le coup ne change pas.
##
## Une résistance ne soigne jamais et laisse toujours 1 de dégât : un ennemi
## intouchable a déjà « touchable ».
## Appliquée une seule fois, dans coup_donne.gd, par où passe tout coup du héros.


## La force du coup [param force] du sort [param sort], une fois encaissée.
static func reduire(cible: Node, force: int, sort: String) -> int:
	var reste := appliquer(de(cible), force, Catalogue.obtenir_capacite(sort).get("element", ""))
	if reste != force:
		var debug := cible.get_node("/root/Debug")
		debug.noter("combat", "%s résiste à %s : %d au lieu de %d" % [debug.id_de(cible), sort, reste, force])
	return reste


static func appliquer(resistances: Dictionary, force: int, element: String) -> int:
	var part := clampf(float(resistances.get(element, 0.0)), 0.0, 1.0)
	if part == 0.0 or force <= 0:
		return force
	return maxi(roundi(force * (1.0 - part)), 1)


## Celles que porte [param cible], {} si elle n'en a pas.
static func de(cible: Object) -> Dictionary:
	var fiche = cible.get("donnees")
	return fiche.get("resistances", {}) if fiche is Dictionary else {}
