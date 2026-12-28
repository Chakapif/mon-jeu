extends RefCounted
## =============================================================================
## renforts_vague.gd — Les ennemis solides qui prennent la place des petits
## =============================================================================
## Lit « renforts_vague » et « solides » de data/vagues.json. Chaque renfort prend la
## place de « poids_vague » petits squelettes (pnjs.json) : la vague a moins de
## monde, pour le même travail. vagues.gd compose le reste comme d'habitude.
##
## Système « vagues_solides », réservé à la carte d'essai et éteint pour l'instant (F1
## l'allume). Une règle
## peut appartenir à un autre système (« systeme ») : elle ne vaut qu'avec lui.

const SYSTEME := "vagues_solides"


static func actifs() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Les réglages des vagues solides, {} si elles sont éteintes.
static func reglages() -> Dictionary:
	return Catalogue.reglages_vagues()["solides"] if actifs() else {}


## Les règles qui s'appliquent à la vague [param numero].
static func regles(numero: int) -> Array:
	return Catalogue.reglages_vagues()["renforts_vague"].filter(func(regle: Dictionary) -> bool:
		var depuis := numero - int(regle["vague"])
		return Catalogue.systeme_actif(regle.get("systeme", SYSTEME)) and depuis >= 0 \
			and depuis % int(regle.get("toutes_les", 1)) == 0 \
			and numero <= int(regle.get("jusqu_a", numero)))


## Les identifiants des renforts de la vague [param numero], un par ennemi.
static func de_la_vague(numero: int) -> Array:
	var renforts: Array = []
	for regle: Dictionary in regles(numero):
		for i in int(regle.get("nombre", 1)):
			renforts.append(regle["ennemi"])
	return renforts


## La règle qui fait arriver [param ennemi] autrement qu'à pied à cette vague
## (« arrivee », « ou »), {} s'il n'y en a pas.
static func arrivee(numero: int, ennemi: String) -> Dictionary:
	for regle: Dictionary in regles(numero):
		if regle["ennemi"] == ennemi and regle.get("arrivee", "a_pied") != "a_pied":
			return regle
	return {}


## Combien de petits il reste, sur les [param prevus] d'une vague ordinaire.
static func petits(prevus: int, renforts: Array) -> int:
	var reste := prevus
	for id: String in renforts:
		reste -= int(Catalogue.obtenir_pnj(id)["poids_vague"])
	if actifs():
		reste = mini(reste, int(reglages()["ennemis_max"]) - renforts.size())
	return maxi(reste, 0)


## Les tours à partager entre les ennemis de la vague [param numero], null si
## chacun frappe dès qu'il peut.
static func tours(numero: int) -> RefCounted:
	if not actifs():
		return null
	var durees: Array = reglages()["tours_s"]
	if numero < int(reglages()["vague_de_tous_les_tours"]):
		durees = durees.slice(0, 1)
	return preload("res://scripts/tours_de_frappe.gd").new(
		durees, float(reglages()["entre_gros_coups_s"]), float(reglages()["entre_parades_s"]))
