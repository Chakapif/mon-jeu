extends RefCounted
## =============================================================================
## tenue.gd — De quoi tenir la nuit : niveau, tenue et potions du héros
## =============================================================================
## Les ennemis sont réglés pour un héros équipé (regle_degats.json, « equipement_de_reference »).
## Une partie neuve du grand siège commence sans rien, et aucun marchand n'est là : le héros reçoit
## cette tenue une fois, à son arrivée (nuit.json, « heros »). Les tests mettent la même.

const Butin := preload("res://scripts/butin.gd")


## Une seule fois par partie : au-dessous de ce niveau, il n'a encore rien reçu.
static func donner_au_depart(joueur: Node, reglages: Dictionary) -> bool:
	if joueur.personnage.obtenir_niveau() >= int(reglages["niveau"]):
		return false
	donner(joueur, reglages)
	return true


static func donner(joueur: Node, reglages: Dictionary) -> void:
	var personnage: Personnage = joueur.personnage
	personnage.gagner_niveaux(int(reglages["niveau"]) - personnage.obtenir_niveau())
	for id: String in reglages["pieces"]:
		var cle := Butin.creer_objet(joueur, id, reglages["rarete"])
		joueur.inventaire.ajouter(cle, 1)
		if joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], cle):
			joueur.get_node("/root/Debug").noter_objet("reçu", cle, 1, "tenue du grand siège")
	remplir(joueur, reglages)
	personnage.restaurer_tout()


## Une nuit neuve : ses potions sont de nouveau là, jamais plus que prévu.
static func remplir(joueur: Node, reglages: Dictionary) -> void:
	for id: String in reglages["objets"]:
		var manque: int = int(reglages["objets"][id]) - joueur.inventaire.compter(id)
		if manque > 0:
			joueur.inventaire.ajouter(id, manque)
			joueur.get_node("/root/Debug").noter_objet("reçu", id, manque, "réserve de la nuit")
		if not joueur.barre_objets.has(id) and joueur.barre_objets.has(""):
			joueur.poser_dans_barre(joueur.barre_objets.find(""), id)
