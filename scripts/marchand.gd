class_name Marchand
extends RefCounted
## =============================================================================
## marchand.gd — Le commerce : stock, prix, achat et rachat
## =============================================================================
## Le stock appartient à la partie du joueur (joueur.gd le sauvegarde). Il est
## retiré au sort quand une quête a été rendue depuis le dernier tirage, à
## l'ouverture de la boutique. Réglages : scripts/bdd/data/marchand.json.
## Les méthodes d'échange renvoient "" ou la raison du refus, sans rien changer.

const Butin := preload("res://scripts/butin.gd")
const Tenues := preload("res://scripts/tenues.gd")

## clé d'objet -> quantité restante. Un article épuisé reste à 0.
var stock: Dictionary = {}
## Nombre de quêtes rendues au dernier tirage ; -1 : jamais tiré.
var cycle := -1
## Ventes qu'on peut reprendre, la plus récente d'abord, communes à tous les
## marchands : {"cle", "quantite", "prix" (reçu à la vente)}.
var rachats: Array = []
## Une tenue de style a déjà été ajoutée à ce stock.
var tenue_proposee := false


func renouveler_si_besoin(quetes: GestionnaireQuetes, rng: RandomNumberGenerator) -> void:
	_tirer_le_stock(quetes, rng)
	# Ce qu'il a toujours : un outil perdu ne doit pas bloquer son système.
	var toujours: Dictionary = Catalogue.reglages_marchand().get("toujours", {})
	for systeme in toujours:
		if Catalogue.systeme_actif(systeme):
			for id: String in toujours[systeme]:
				stock[id] = maxi(int(stock.get(id, 0)), 1)


func _tirer_le_stock(quetes: GestionnaireQuetes, rng: RandomNumberGenerator) -> void:
	if quetes.total_rendues() == cycle:
		return
	cycle = quetes.total_rendues()
	stock = {}
	var reglages := Catalogue.reglages_marchand()
	var parts := parts_de_rarete(quetes.reputation())
	for i in int(reglages.get("taille_stock", 0)):
		var tire := Butin.tirer(reglages.get("stock", []), rng, parts.duplicate())
		if tire.is_empty():
			return
		var cle := Butin.cle(tire["id"], tire["rarete"])
		stock[cle] = int(stock.get(cle, 0)) + int(tire["quantite"])
	tenue_proposee = false
	var legendaires: Array = reglages.get("legendaires", [])
	if not legendaires.is_empty():
		stock[Butin.cle(legendaires[rng.randi_range(0, legendaires.size() - 1)], Butin.LEGENDAIRE)] = 1


## À partir d'un niveau, une tenue d'un autre style, une par stock (marchand.json).
func proposer_une_tenue(joueur: Node, rng: RandomNumberGenerator) -> void:
	var niveau := int(Catalogue.reglages_marchand().get("niveau_des_tenues", 0))
	if tenue_proposee or niveau <= 0 or joueur.personnage.obtenir_niveau() < niveau:
		return
	tenue_proposee = true
	stock[Tenues.une_autre(joueur, rng)] = 1


## Poids des raretés chez le marchand : "peu commun" grandit avec la réputation.
static func parts_de_rarete(reputation: int) -> Dictionary:
	var parts := {}
	for rarete in Catalogue.lister_raretes():
		parts[rarete["id"]] = float(rarete["chance"])
	if parts.has("peu_commun"):
		parts["peu_commun"] *= 1.0 + reputation * float(
			Catalogue.reglages_marchand().get("bonus_peu_commun_par_palier", 0.0))
	return parts


## Ce que le joueur paie pour un exemplaire.
static func prix_achat(cle: String) -> int:
	return maxi(roundi(Butin.prix(cle) * float(
		Catalogue.reglages_marchand().get("multiplicateur_vente", 1.0))), 1)


## Ce que le marchand lui en donne : toujours moins que le prix d'achat.
static func prix_rachat(cle: String) -> int:
	var prix := floori(Butin.prix(cle) * float(
		Catalogue.reglages_marchand().get("multiplicateur_rachat", 0.0)))
	return clampi(prix, 0, prix_achat(cle) - 1)


func acheter(cle: String, inventaire: Inventaire) -> String:
	if int(stock.get(cle, 0)) <= 0:
		return "Cet article est épuisé."
	if inventaire.pieces < prix_achat(cle):
		return "Pas assez de pièces."
	if not inventaire.peut_recevoir(cle):
		return "Sac plein."
	inventaire.payer(prix_achat(cle))
	inventaire.ramasser(cle)
	stock[cle] -= 1
	return ""


func vendre(cle: String, inventaire: Inventaire) -> String:
	# Un outil ne se vend pas : un clic droit de travers ferait perdre la hache.
	if Catalogue.obtenir_objet(cle).get("type", "") == "outil":
		return "Gardez votre outil, vous en aurez besoin."
	if not inventaire.retirer(cle, 1):
		return "Vous n'en avez plus."
	inventaire.gagner_pieces(prix_rachat(cle))
	if Catalogue.systeme_actif("rachat_marchand"):
		_noter_vente(cle, 1, prix_rachat(cle))
	return ""


## Reprend la vente de rang [param rang], au prix reçu.
func reprendre(rang: int, inventaire: Inventaire) -> String:
	if rang < 0 or rang >= rachats.size():
		return "Cet article est épuisé."
	var vente: Dictionary = rachats[rang]
	if inventaire.pieces < vente["prix"]:
		return "Pas assez de pièces."
	if not inventaire.peut_recevoir(vente["cle"], vente["quantite"]):
		return "Sac plein."
	inventaire.payer(vente["prix"])
	inventaire.ramasser(vente["cle"], vente["quantite"])
	rachats.remove_at(rang)
	return ""


## Ce qui s'équipe quitte la liste de rachat : la mort coûte l'équipement, on ne le
## reprend pas ici.
func oublier_l_equipement() -> void:
	rachats = rachats.filter(func(vente: Dictionary) -> bool:
		return str(Catalogue.obtenir_objet(vente["cle"]).get("emplacement", "")) == "")


# Ce qui s'empile rejoint la vente précédente du même objet : une pile vendue
# à la suite reste une seule ligne.
func _noter_vente(cle: String, quantite: int, prix: int) -> void:
	var pile := int(Catalogue.obtenir_objet(cle).get("pile_max", 1))
	if not rachats.is_empty() and rachats[0]["cle"] == cle and rachats[0]["quantite"] + quantite <= pile:
		rachats[0]["quantite"] += quantite
		rachats[0]["prix"] += prix
		return
	rachats.push_front({"cle": cle, "quantite": quantite, "prix": prix})
	_borner_rachats()


func _borner_rachats() -> void:
	var limite := int(Catalogue.reglages_marchand().get("rachats_max", 12))
	rachats.resize(mini(rachats.size(), maxi(limite, 0)))


func vers_dictionnaire() -> Dictionary:
	return {"cycle": cycle, "stock": stock.duplicate(), "rachats": rachats.duplicate(true),
		"tenue_proposee": tenue_proposee}


func charger_dictionnaire(donnees: Dictionary) -> void:
	cycle = int(donnees.get("cycle", -1))
	tenue_proposee = donnees.get("tenue_proposee", false) == true
	_charger_rachats(donnees.get("rachats", []))
	stock = {}
	var lu = donnees.get("stock", {})
	if typeof(lu) != TYPE_DICTIONARY:
		return
	for cle in lu:
		if not Catalogue.obtenir_objet(cle).is_empty():
			stock[cle] = maxi(int(lu[cle]), 0)


# Absent d'une ancienne sauvegarde ; une entrée abîmée est laissée de côté.
func _charger_rachats(lu) -> void:
	rachats = []
	if typeof(lu) != TYPE_ARRAY:
		return
	for vente in lu:
		if typeof(vente) != TYPE_DICTIONARY or typeof(vente.get("cle")) != TYPE_STRING \
				or typeof(vente.get("quantite")) not in [TYPE_INT, TYPE_FLOAT] \
				or typeof(vente.get("prix")) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		if int(vente["quantite"]) <= 0 or Catalogue.obtenir_objet(vente["cle"]).is_empty():
			continue
		rachats.append({"cle": vente["cle"], "quantite": int(vente["quantite"]),
			"prix": maxi(int(vente["prix"]), 0)})
	_borner_rachats()
