extends RefCounted
## =============================================================================
## metiers.gd — Le savoir des métiers : réglages, points et rangs
## =============================================================================
## Système « metiers » (data/systemes.json), réservé à la carte d'essai. Deux
## métiers : l'équarrisseur dépèce les corps (equarrisseur.gd), le forgeron retrempe
## ce qu'on porte (forgeron.gd). Tous les nombres : data/metiers.json.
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
const NOMS := {"equarrisseur": "Équarrisseur", "forgeron": "Forgeron"}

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


## Appelé par main.gd : les deux métiers et l'enclume, rien si le système est éteint.
static func installer(monde: Node, joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	if not actif():
		return
	var equarrisseur: Node = load("res://scripts/equarrisseur.gd").new()
	var forgeron: Node = load("res://scripts/forgeron.gd").new()
	for metier: Node in [equarrisseur, forgeron]:
		monde.add_child(metier)
		metier.configurer(joueur, dialogue, messages)
	var enclume: Node3D = load("res://scripts/enclume.gd").new()
	enclume.forgeron = forgeron
	monde.add_child(enclume)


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


## Ce qu'une matière permet de forger : « Pour forger en rare, au feu ».
static func a_quoi_sert(id: String) -> String:
	var recettes: Array = reglages("forgeron")["recettes"].filter(
		func(une: Dictionary) -> bool: return une["matieres"].has(id))
	var usages: Array = []
	for une: Dictionary in recettes:
		var usage: String = str(Catalogue.obtenir_rarete(une["vers"])["nom"]).to_lower() + (", " + une["par"] if une.has("par") else "")
		if une["de"] != une["vers"] and not usage in usages:
			usages.append(usage)
	if usages.is_empty():
		return "" if recettes.is_empty() else "Pour remettre une pièce à ton niveau"
	return "Pour forger en " + " ; en ".join(usages)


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
