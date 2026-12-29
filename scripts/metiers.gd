extends RefCounted
## =============================================================================
## metiers.gd — Le savoir des métiers : réglages, points et rangs
## =============================================================================
## Système « metiers » (data/systemes.json), réservé à la carte d'essai. Deux duos, l'un
## récolte, l'autre fabrique :
##   - l'équarrisseur dépèce les corps (equarrisseur.gd), le forgeron retrempe ce qu'on
##     porte (forgeron.gd) ;
##   - le prospecteur ouvre les filons de cristal (prospecteur.gd), le graveur pose une
##     rune sur un geste du héros (graveur.gd, et runes.gd pour l'effet).
## Tous les nombres : data/metiers.json.
##
## Le savoir reste après la mort : des points par métier, dans le « compte » de la
## sauvegarde. Un rang ouvre une possibilité (data/metiers.json, « rangs »).
##
##     const Metiers := preload("res://scripts/metiers.gd")
##     Metiers.rang(self, "forgeron")            # 0, 1, 2
##     Metiers.gagner(self, "forgeron", 2)

const SYSTEME := "metiers"
const CHEMIN := "res://scripts/bdd/data/metiers.json"
const COMPTE := "metiers"  # dans Sauvegarde.compte
const NOMS := {"equarrisseur": "Équarrisseur", "forgeron": "Forgeron", "prospecteur": "Prospecteur", "graveur": "Graveur"}

static var _reglages := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages(metier: String) -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages[metier]


## Combien de temps un corps reste une fois fouillé : assez pour le dépecer.
static func corps_fouille_s() -> float:
	return float(reglages("equarrisseur")["corps_reste_s"] if actif() else Catalogue.reglages_butin()["duree_cadavre_fouille"])


## Appelé par main.gd : les métiers et leurs postes, rien si le système est éteint.
static func installer(monde: Node, joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	if not actif():
		return
	var tous := {}
	for id: String in NOMS:
		tous[id] = load("res://scripts/%s.gd" % id).new()
		monde.add_child(tous[id])
		tous[id].configurer(joueur, dialogue, messages)
	for poste: Array in [["enclume", "forgeron"], ["pierre_a_graver", "graveur"]]:
		var place: Node3D = load("res://scripts/%s.gd" % poste[0]).new()
		place.metier = tous[poste[1]]
		monde.add_child(place)
	var runes: Node = load("res://scripts/runes.gd").new()
	runes.configurer(joueur)
	monde.add_child(runes)


static func points(depuis: Node, metier: String) -> int:
	var savoir = depuis.get_node("/root/Sauvegarde").compte.get(COMPTE)
	var lus = savoir.get(metier, 0) if savoir is Dictionary else 0
	return maxi(int(lus), 0) if lus is float or lus is int else 0


## 0 pour le premier rang.
static func rang(depuis: Node, metier: String) -> int:
	return rang_pour(metier, points(depuis, metier))


static func rang_pour(metier: String, nombre: int) -> int:
	return reglages(metier)["rangs"].filter(func(r: Dictionary) -> bool: return nombre >= int(r["points"])).size() - 1


static func fiche_du_rang(depuis: Node, metier: String) -> Dictionary:
	return reglages(metier)["rangs"][rang(depuis, metier)]


## « Compagnon, 34 / 90 » ; « Maître » au dernier rang.
static func texte(depuis: Node, metier: String) -> String:
	var suite: Array = reglages(metier)["rangs"].slice(rang(depuis, metier) + 1)
	var nom: String = fiche_du_rang(depuis, metier)["nom"]
	return nom if suite.is_empty() else "%s, %d / %d" % [nom, points(depuis, metier), int(suite[0]["points"])]


## Renvoie la fiche du nouveau rang s'il vient d'être atteint, {} sinon.
static func gagner(depuis: Node, metier: String, nombre: int) -> Dictionary:
	if nombre <= 0:
		return {}
	var avant := rang(depuis, metier)
	var sauvegarde := depuis.get_node("/root/Sauvegarde")
	if not sauvegarde.compte.get(COMPTE) is Dictionary:
		sauvegarde.compte[COMPTE] = {}
	sauvegarde.compte[COMPTE][metier] = points(depuis, metier) + nombre
	sauvegarde.demander_sauvegarde()
	if rang(depuis, metier) == avant:
		return {}
	var fiche := fiche_du_rang(depuis, metier)
	depuis.get_node("/root/Debug").noter("metier", "%s : rang %s, %d points" % [metier, fiche["nom"], points(depuis, metier)])
	return fiche
