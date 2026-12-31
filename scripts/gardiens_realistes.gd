extends RefCounted
## =============================================================================
## gardiens_realistes.gd — Quelles créatures gardent les îles volantes
## =============================================================================
## Système « gardiens_realistes », la seule carte d'essai. Éteint, les îles gardent
## les monstres de gardiens_iles.json. Données : data/gardiens_realistes.json, des
## emplacements, et pour chaque créature son corps et le combat qu'elle reprend.

const CHEMIN := "res://scripts/bdd/data/gardiens_realistes.json"
const LIEU := "gardiens_iles"  # sa case dans Sauvegarde.lieux

static var _lus := {}


static func _donnees() -> Dictionary:
	if not Catalogue.systeme_actif("gardiens_realistes"):
		return {}
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _lus


## Comment ils suivent un joueur tombé de l'île (poursuite_gardien.gd) ; {} : ils attendent.
static func poursuite() -> Dictionary:
	return _donnees().get("poursuite", {})


## L'entrée de cette créature dans les données, {} pour un ancien monstre.
static func entree(id: String) -> Dictionary:
	return _donnees().get("gardiens", {}).get(id, {})


## Le monstre dont cette créature reprend le combat ; elle-même pour un ancien monstre.
static func combat_de(id: String) -> String:
	return str(entree(id).get("comme", id))


## Sa fiche : celle de pnjs.json, ou celle du monstre dont elle reprend le combat, avec
## son nom, son modèle et ses gestes.
static func fiche(id: String) -> Dictionary:
	var neuve := entree(id)
	if neuve.is_empty():
		return Catalogue.obtenir_pnj(id)
	var ancienne := Catalogue.obtenir_pnj(neuve["comme"])
	var entiere := ancienne.merged(neuve["fiche"], true)
	entiere["animations"] = (ancienne["animations"] as Dictionary).merged(neuve["fiche"]["animations"], true)
	entiere["id"] = id
	return entiere


## Monstre de gardiens_iles.json -> part de la vie que retire son coup sur cette carte.
## {} : celle de gardiens_iles.json.
static func parts_des_coups() -> Dictionary:
	return _donnees().get("degats_part", {})


## Monstre de gardiens_iles.json -> par combien sa vie est multipliée sur cette carte.
## {} : rien ne change.
static func parts_de_vie() -> Dictionary:
	return _donnees().get("vie_part", {})


## La part de vie d'un monstre au [param niveau] du héros. [param part] : un nombre, la même à
## tout niveau ; ou {"1": 1.78, "30": 2.6} : en ligne droite entre deux niveaux écrits, et celle
## du plus proche en dehors.
static func part_au_niveau(part: Variant, niveau: int) -> float:
	if not part is Dictionary:
		return float(part)
	var paliers: Array = part.keys().map(func(n: String) -> int: return int(n))
	paliers.sort()
	if niveau <= paliers[0]:
		return float(part[str(paliers[0])])
	for i in range(1, paliers.size()):
		if niveau <= paliers[i]:
			var de: int = paliers[i - 1]
			var a: int = paliers[i]
			return lerpf(float(part[str(de)]), float(part[str(a)]), float(niveau - de) / float(a - de))
	return float(part[str(paliers[-1])])


## Où s'ouvrent leurs portails (apparition_gardien.gd) ; {} : à l'opposé du joueur.
static func apparition() -> Dictionary:
	return _donnees().get("apparition", {})


## Part de la vie qu'un coup ne dépasse jamais, armure comptée. INF : pas de plafond.
static func coup_max() -> float:
	return _donnees().get("coup_max_part", INF)


## Les monstres qui peuvent sortir, avec leurs réglages de combat : un par emplacement.
## [param communs] : ceux de gardiens_iles.json, rendus tels quels système éteint.
static func monstres(communs: Dictionary) -> Dictionary:
	if _donnees().is_empty():
		return communs
	var places := {}
	for place: Dictionary in _donnees()["emplacements"]:
		var id: String = place["gardien"]
		if id == "":
			continue
		var neuve := entree(id)
		var reglage: Dictionary = communs[neuve.get("comme", id)].merged(neuve.get("corps", {}), true)
		for cle: String in neuve.get("sans", []):
			reglage.erase(cle)
		places[id] = reglage
	return places


## --- Qui garde quelle île ---------------------------------------------------
## Un tirage par partie, gardé avec elle (Sauvegarde.lieux) : le même après un
## rechargement, un autre après la mort qui fait tout perdre.

## Rend île (en texte, comme dans la sauvegarde) -> créature. {} système éteint.
static func tirage_de_la_partie(iles: Array, sauvegarde: Node, debug: Node) -> Dictionary:
	if _donnees().is_empty():
		return {}
	var places: Array = _donnees()["emplacements"]
	var garde: Dictionary = sauvegarde.lieux.get(LIEU, {}).get("memoire", {})
	var repris := bon_tirage(garde, places, iles)
	if not repris:
		garde = tirer(places, iles)
		sauvegarde.lieux[LIEU] = {"etape": "tirage", "memoire": garde}
		sauvegarde.demander_sauvegarde()
	debug.noter("gardiens", "%s : %s" % ["tirage repris de la partie" if repris else "nouveau tirage",
		", ".join(garde.keys().map(func(ile: String) -> String: return "île %s %s" % [ile, garde[ile]]))])
	return garde


## Chaque île a sa créature. Aucune ne sert deux fois tant qu'une autre n'a pas servi.
## Une place qui a son île (« ile ») la garde toujours.
static func tirer(places: Array, iles: Array) -> Dictionary:
	var pour := _choisies(places, iles)
	var reste := []
	for ile: int in iles:
		if pour.has(str(ile)):
			continue
		if reste.is_empty():
			reste = _libres(places)
			reste.shuffle()
		pour[str(ile)] = reste.pop_back()
	return pour


## Vrai si ce tirage, relu d'une partie, va encore avec les données et les îles.
static func bon_tirage(pour: Dictionary, places: Array, iles: Array) -> bool:
	if pour.size() != iles.size():
		return false
	var choisies := _choisies(places, iles)
	var libres := _libres(places)
	var fois := {}
	for ile: int in iles:
		var id = pour.get(str(ile))
		if choisies.has(str(ile)):
			if id != choisies[str(ile)]:
				return false
		elif id in libres:
			fois[id] = fois.get(id, 0) + 1
		else:
			return false
	var au_plus := ceili(float(iles.size() - choisies.size()) / maxi(libres.size(), 1))
	return fois.values().all(func(nombre: int) -> bool: return nombre <= au_plus)


# Les îles données à une créature dans les réglages.
static func _choisies(places: Array, iles: Array) -> Dictionary:
	var pour := {}
	for place: Dictionary in places:
		if place["gardien"] != "" and place["ile"] != null and iles.has(int(place["ile"])):
			pour[str(int(place["ile"]))] = place["gardien"]
	return pour


# Les créatures sans île à elles ; toutes, si chacune a la sienne.
static func _libres(places: Array) -> Array:
	var remplies := places.filter(func(place: Dictionary) -> bool: return place["gardien"] != "")
	var sans_ile := remplies.filter(func(place: Dictionary) -> bool: return place["ile"] == null)
	return (remplies if sans_ile.is_empty() else sans_ile).map(func(place: Dictionary) -> String: return place["gardien"])


## Tous les noms qu'un gardien des îles peut porter.
static func noms(communs: Array) -> Array:
	return (communs + _donnees().get("gardiens", {}).keys()).map(
			func(id: String) -> String: return fiche(id).get("nom", ""))
