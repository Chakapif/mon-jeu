extends RefCounted
## =============================================================================
## marche_vers_le_nord.gd — La carte d'essai refaite : on part du sud, vers le Nord
## =============================================================================
## Système « marche_vers_le_nord », carte d'essai. Éteint, la carte est celle d'avant.
## Places et routes : data/marche_vers_le_nord.json. main.gd appelle deplacer() avant que la carte
## s'ouvre, donc avant la sauvegarde, les collisions et les chemins des ennemis.

const SYSTEME := "marche_vers_le_nord"
const CHEMIN := "res://scripts/bdd/data/marche_vers_le_nord.json"
const LIEUX := "res://scripts/bdd/data/lieux.json"


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Le départ et ce qui l'entoure vont à leur nouvelle place, sans tourner ni changer ; « retires » s'en va.
static func deplacer(carte: Node3D) -> void:
	var places: Dictionary = reglages()["places"]
	for chemin: String in places:
		var noeud := carte.get_node_or_null(chemin) as Node3D
		if noeud != null:
			noeud.position = Vector3(places[chemin][0], places[chemin][1], places[chemin][2])
	for chemin: String in reglages().get("retires", []):
		var noeud := carte.get_node_or_null(chemin)
		if noeud != null:
			noeud.free()  # avant la carte des chemins et le dessin des rochers


## Les ennemis qui gardaient un endroit devenu une route ou un lieu : {nom du poste: [x, y, z]}.
static func postes() -> Dictionary:
	return reglages()["postes"] if actif() else {}


## Les lieux de lieux.json, à leur place d'aujourd'hui.
static func lieux() -> Array:
	var tous: Array = JSON.parse_string(FileAccess.get_file_as_string(LIEUX))
	if actif():
		var places: Dictionary = reglages()["lieux"]
		for lieu: Dictionary in tous:
			if places.has(lieu["id"]):
				lieu["x"] = places[lieu["id"]][0]
				lieu["z"] = places[lieu["id"]][1]
	return tous


## L'image du sol à la place de [param nom] : ses routes sont peintes dedans, et rien ne
## pousse dessus (sol_lande.gd, nature.gd).
static func image(nom: String) -> String:
	return reglages()["masque"] if nom == "masque.png" and actif() else nom


## Les routes, une ligne de points (x, z) chacune ; aucune si la carte est celle d'avant.
static func routes() -> Array:
	if not actif():
		return []
	return reglages()["routes"].map(func(route: Dictionary) -> PackedVector2Array:
		return PackedVector2Array(route["points"].map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))))


## Les endroits où l'on ne bâtit pas : une zone du même nom que l'une des nôtres la suit.
static func zones(anciennes: Array) -> Array:
	if not actif():
		return anciennes
	var nouvelles: Array = reglages()["zones_interdites"]
	var noms := nouvelles.map(func(zone: Dictionary) -> String: return zone["nom"])
	return anciennes.filter(func(zone: Dictionary) -> bool: return not noms.has(zone["nom"])) + nouvelles
