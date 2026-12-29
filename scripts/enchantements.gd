extends RefCounted
## =============================================================================
## enchantements.gd — Enchanter une pièce portée : ce qui se fait, et à quel prix
## =============================================================================
## Système « enchantements » (carte d'essai), réglages : data/enchantements.json.
## Une armure ou un bijou reçoit des points d'une des six caractéristiques ; une arme,
## un pouvoir (pouvoirs_arme.gd). Un seul enchantement par pièce : un nouveau remplace
## l'ancien.
##
## Il est écrit dans la clé de l'objet (butin.gd) : il suit donc la pièce au sac, au
## coffre, au sol et dans la sauvegarde. Changer de casque, c'est le laisser sur l'ancien.
##
## Prix : de l'argent, et un équipement du sac, détruit. Jamais un objet protégé.
##
##     const Enchantements := preload("res://scripts/enchantements.gd")

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const SYSTEME := "enchantements"
const PORTE := "porté/"  # le lieu d'une pièce portée, pour exemplaires.gd


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Ce que cette pièce peut recevoir : [{"id", "nom", "effet", "icone"}]. Les gains
## en chiffres d'une armure sont ceux de cette pièce, à son niveau. Tant que les
## caractéristiques sont éteintes, seules les armes s'enchantent.
static func choix(cle: String, niveau_du_heros: int) -> Array:
	var objet := Catalogue.obtenir_objet(cle)
	if not Butin.a_un_niveau(cle):
		return []
	if objet["emplacement"] == "arme":
		return Catalogue.reglages_enchantements()["pouvoirs"].map(func(p: Dictionary) -> Dictionary:
			return {"id": p["id"], "nom": p["nom"], "effet": texte_du_pouvoir(p), "icone": p["icone"]})
	if not Caracteristiques.actif():
		return []
	var points := Catalogue.points_d_enchantement(objet)
	return Caracteristiques.reglage("liste").map(func(c: Dictionary) -> Dictionary:
		var gain := "+%d" % points
		if c.has("maximum"):
			gain = "+%s %%" % String.num(Caracteristiques.en_part(points, niveau_du_heros) * 100.0, 1).replace(".", ",")
		return {"id": c["id"], "nom": c["nom"], "effet": "%s. %s" % [gain, c["effet"]], "icone": ""})


static func texte_du_pouvoir(pouvoir: Dictionary) -> String:
	return pouvoir["effet"] % pouvoir["montre"]


## Le pouvoir de cette arme ({} : aucun).
static func pouvoir_de(cle_arme: String) -> Dictionary:
	var id := str(Catalogue.obtenir_objet(cle_arme).get("enchantement", ""))
	if id == "" or not actif():
		return {}
	for pouvoir: Dictionary in Catalogue.reglages_enchantements()["pouvoirs"]:
		if pouvoir["id"] == id:
			return pouvoir
	return {}


## Le nom de ce que porte cette pièce : « Braise », « Force » ; "" si elle n'a rien.
static func nom_sur(cle: String) -> String:
	var id := str(Catalogue.obtenir_objet(cle).get("enchantement", ""))
	if id == "":
		return ""
	for un: Dictionary in Catalogue.reglages_enchantements()["pouvoirs"] + Caracteristiques.reglage("liste"):
		if un["id"] == id:
			return un["nom"]
	return id


## La même pièce, avec cet enchantement à la place du sien.
static func cle_enchantee(cle: String, id: String) -> String:
	var objet := Butin.objet_possede(cle)
	return Butin.cle(objet["id"], objet["rarete"], objet.get("niveau", 1), objet.get("tendance", ""), id)


## En cuivre.
static func prix(cle: String) -> int:
	return maxi(roundi(Marchand.prix_achat(cle) * float(Catalogue.reglages_enchantements()["part_du_prix"])), 1)


## Ce que [param joueur] (l'autoload) peut sacrifier : les équipements de son sac, sauf
## les objets protégés et l'arme qu'il reprendra (il tient un outil).
static func a_sacrifier(joueur: Node) -> Array:
	var gardee: String = joueur.arme_en_attente()
	return joueur.inventaire.vers_dictionnaire().keys().filter(func(cle: String) -> bool:
		return Butin.a_un_niveau(cle) and cle != gardee and not joueur.inventaire.est_protege(cle))


## Pourquoi ce n'est pas possible ; "" : tout est prêt.
static func refus(joueur: Node, emplacement: String, id: String, sacrifice: String) -> String:
	var cle: String = joueur.personnage.equipement.obtenir(emplacement)
	if cle == "" or not Butin.a_un_niveau(cle):
		return "Choisis une pièce que tu portes."
	if not choix(cle, 1).any(func(un: Dictionary) -> bool: return un["id"] == id):
		return "Choisis un enchantement."
	if str(Catalogue.obtenir_objet(cle)["enchantement"]) == id:
		return "Cette pièce a déjà cet enchantement."
	if sacrifice == "":
		return "Choisis un objet à sacrifier."
	if sacrifice not in a_sacrifier(joueur):
		return "Cet objet ne peut pas être sacrifié."
	if joueur.inventaire.pieces < prix(cle):
		return "Pas assez d'argent : il manque %s." % Butin.texte_monnaie(prix(cle) - joueur.inventaire.pieces)
	return ""


## Paie, détruit [param sacrifice], enchante la pièce portée à cet emplacement. Renvoie
## "" ou la raison du refus, sans rien changer.
static func enchanter(joueur: Node, emplacement: String, id: String, sacrifice: String) -> String:
	var raison := refus(joueur, emplacement, id, sacrifice)
	if raison != "":
		return raison
	var avant: String = joueur.personnage.equipement.obtenir(emplacement)
	var apres := cle_enchantee(avant, id)
	var cout := prix(avant)
	var debug := joueur.get_node("/root/Debug")
	joueur.inventaire.payer(cout)
	joueur.inventaire.retirer(sacrifice, 1)
	debug.noter_objet("sacrifié", sacrifice, 1, "pour enchanter %s" % avant)
	joueur.personnage.equipement.equiper_objet(emplacement, apres)
	if joueur.inventaire.est_protege(avant):
		joueur.inventaire.proteger(apres)
	var numero: int = joueur.get_node("/root/Exemplaires").transformer(avant, apres, PORTE + emplacement, "enchanté", nom_sur(apres))
	debug.noter("enchantement", "%s sur %s#%d (%s), pour %s et %s" % [nom_sur(apres), avant, numero, emplacement,
		Butin.texte_monnaie(cout), sacrifice])
	joueur.get_node("/root/Sauvegarde").demander_sauvegarde()
	return ""
