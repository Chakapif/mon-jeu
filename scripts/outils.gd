extends RefCounted
## =============================================================================
## outils.gd — Les qualités de la pioche et de la hache de bûcheron
## =============================================================================
## Système « outils_qualite » (data/systemes.json). Un meilleur outil mine ou coupe
## plus vite ; le meilleur du sac sert tout seul. Ce ne sont pas les raretés de
## l'équipement : ni les mêmes noms, ni les mêmes couleurs, et pas de niveau.
##
## La clé d'un outil suit celle de l'équipement (butin.gd) : "pioche" est de la
## première qualité, "pioche:cuivre" de la deuxième. Catalogue.obtenir_objet(clé)
## et Catalogue.obtenir_rarete(qualité) les connaissent.
## Réglages : scripts/bdd/data/qualites_outils.json.
##
##     const Outils := preload("res://scripts/outils.gd")

const Butin := preload("res://scripts/butin.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")
const SYSTEME := "outils_qualite"
const TYPE := "outil"  # le "type" de ces objets (objets.json)


static func est_un_outil(cle: String) -> bool:
	return Catalogue.obtenir_objet(cle).get("type", "") == TYPE


static func cle(id: String, qualite: String) -> String:
	return id if qualite == _qualites()[0]["id"] else id + Butin.SEPARATEUR + qualite


## 0 pour la première qualité, 4 pour la meilleure.
static func rang(cle_outil: String) -> int:
	var qualite: String = Butin.objet_possede(cle_outil)["rarete"]
	for i in _qualites().size():
		if _qualites()[i]["id"] == qualite:
			return i
	return 0


## Par combien le temps de travail est divisé.
static func vitesse(cle_outil: String) -> float:
	if not Catalogue.systeme_actif(SYSTEME) or _qualites().is_empty():
		return 1.0
	return maxf(float(_qualites()[rang(cle_outil)]["vitesse"]), 0.1)


## "Vitesse × 1,25", ou rien si l'outil ne va pas plus vite.
static func effet(cle_outil: String) -> String:
	var gain := vitesse(cle_outil) if est_un_outil(cle_outil) else 1.0
	return "" if is_equal_approx(gain, 1.0) else "Vitesse × " + String.num(gain, 2).trim_suffix(".0").replace(".", ",")


## La clé du meilleur [param id] ("pioche") de ce sac, "" s'il n'y en a pas.
static func meilleur(inventaire: Inventaire, id: String) -> String:
	var trouve := ""
	for cle_objet: String in inventaire.vers_dictionnaire():
		if Butin.objet_possede(cle_objet)["id"] == id and (trouve == "" or rang(cle_objet) > rang(trouve)):
			trouve = cle_objet
	return trouve


## Vrai si on peut s'en séparer : il en reste un au moins aussi bon dans ce sac.
## Jamais un outil divin, ni la dernière longue-vue d'un joueur.
static func est_en_trop(cle_outil: String, inventaire: Inventaire) -> bool:
	if Catalogue.rarete_a_part(Catalogue.obtenir_objet(cle_outil).get("rarete", "")):
		return false
	if Catalogue.obtenir_objet(cle_outil).get("emplacement", "") != "":
		# Une longue-vue ordinaire : le maître du jeu a la divine, un joueur n'a qu'elle.
		return MaitreDuJeu.oui() or inventaire.compter(cle_outil) > 1
	return Catalogue.systeme_actif(SYSTEME) and (inventaire.compter(cle_outil) > 1
		or rang(meilleur(inventaire, Butin.objet_possede(cle_outil)["id"])) > rang(cle_outil))


## Ce que le marchand ajoute à son stock quand il le renouvelle : {clé: 1}, un
## outil de chaque sorte, meilleur quand la réputation monte. La première qualité
## n'y est pas : il en a toujours ("toujours", marchand.json).
static func pour_le_marchand(reputation: int, rng: RandomNumberGenerator) -> Dictionary:
	var articles := {}
	var paliers: Array = Catalogue.reglages_outils()["marchand_par_reputation"]
	for id: String in _sur_cette_carte():
		var tire := cle(id, Butin.tirer_rarete(rng, paliers[clampi(reputation, 0, paliers.size() - 1)]))
		if rang(tire) > 0:
			articles[tire] = 1
	return articles


## La clé d'un outil trouvé en plus du butin d'un corps ou d'un coffre, "" le plus
## souvent. Toujours meilleur que ceux du sac.
static func trouver(inventaire: Inventaire, rng: RandomNumberGenerator, dans_un_coffre: bool) -> String:
	var reglages := Catalogue.reglages_outils()
	var sortes := _sur_cette_carte()
	if sortes.is_empty() or rng.randf() >= float(
			reglages["chance_dans_un_coffre" if dans_un_coffre else "chance_sur_un_corps"]):
		return ""
	var id: String = sortes[rng.randi_range(0, sortes.size() - 1)]
	var trouve := cle(id, Butin.tirer_rarete(rng, reglages["trouvailles"]))
	var actuel := meilleur(inventaire, id)
	return trouve if actuel == "" or rang(trouve) > rang(actuel) else ""


# Les outils dont le métier existe sur cette carte.
static func _sur_cette_carte() -> Array:
	if not Catalogue.systeme_actif(SYSTEME) or _qualites().is_empty():
		return []
	var outils: Dictionary = Catalogue.reglages_outils()["outils"]
	return outils.keys().filter(Catalogue.systeme_actif).map(func(s: String) -> String: return outils[s])


static func _qualites() -> Array:
	return Catalogue.reglages_outils().get("qualites", [])
