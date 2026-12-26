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

## clé d'objet -> quantité restante. Un article épuisé reste à 0.
var stock: Dictionary = {}
## Nombre de quêtes rendues au dernier tirage ; -1 : jamais tiré.
var cycle := -1


func renouveler_si_besoin(quetes: GestionnaireQuetes, rng: RandomNumberGenerator) -> void:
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
	return ""


func vers_dictionnaire() -> Dictionary:
	return {"cycle": cycle, "stock": stock.duplicate()}


func charger_dictionnaire(donnees: Dictionary) -> void:
	cycle = int(donnees.get("cycle", -1))
	stock = {}
	var lu = donnees.get("stock", {})
	if typeof(lu) != TYPE_DICTIONARY:
		return
	for cle in lu:
		if not Catalogue.obtenir_objet(cle).is_empty():
			stock[cle] = maxi(int(lu[cle]), 0)
