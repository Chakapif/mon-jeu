extends RefCounted
## =============================================================================
## heros_film.gd — Donner un niveau et un équipement au héros d'un film
## =============================================================================
## À appeler dans preparer(), et à dire à l'écran. Il n'agit que sur la partie du film,
## dont les données sont neuves.
##   const Heros := preload("res://outils/films/heros_film.gd")
##   Heros.preparer(donnees, 60, "rare", ["arc"] + Heros.TENUE)
## Raretés : commun, peu_commun, rare (bleu), epique (violet), legendaire.

const Butin := preload("res://scripts/butin.gd")
const TENUE := ["casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
	"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme"]


## [param pieces] : des objets de scripts/bdd/data/objets.json.
static func preparer(donnees: Node, niveau: int, rarete: String, pieces: Array) -> void:
	# Comme en jouant : avec la vie et la mana de chaque niveau.
	donnees.personnage.gagner_niveaux(maxi(niveau - donnees.personnage.obtenir_niveau(), 0))
	var refus := []
	for id: String in pieces:
		var objet: String = Butin.cle(id, rarete, niveau)
		donnees.inventaire.ajouter(objet, 1)
		if not donnees.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			refus.append(id)
	donnees.personnage.restaurer_tout()
	print("[%s] héros de niveau %d, %d de vie%s" % ["OK" if refus.is_empty() else "ECHEC", donnees.personnage.obtenir_niveau(),
		donnees.personnage.obtenir_pv(), "" if refus.is_empty() else ", pièces refusées : %s" % ", ".join(refus)])
