extends RefCounted
## =============================================================================
## butin.gd — Objets possédés, tirage au sort et prix (base commune butin/marchand)
## =============================================================================
## Un objet possédé se désigne par sa CLÉ : "epee" (commun), "epee:rare", ou
## "epee:rare:25" avec son niveau (absent : niveau 1).
## C'est elle que rangent le sac et l'équipement, et
## Catalogue.obtenir_objet(clé) en donne nom, dégâts, armure et prix, rareté et
## niveau compris. Sous forme détaillée : {"id", "rarete", "quantite"}, et
## "niveau" au-dessus de 1.
## Réglages : scripts/bdd/data/butin.json et raretes.json.
##
## Donner un équipement au joueur (corps, coffre, récompense) : creer_objet().
##
##     const Butin := preload("res://scripts/butin.gd")

const RARETE_COMMUNE := "commun"
const SEPARATEUR := ":"
const MONNAIE := "piece"  # va dans la bourse (inventaire.pieces), pas dans le sac
const LINGOT := "lingot_or"  # de l'or aussi : sa valeur va droit à la bourse
const LEGENDAIRE := "legendaire"  # rareté qu'on ne trouve que dans les coffres
const SYSTEME_OR := "blancs_en_or"  # un objet blanc inutile se change en pièces
## Système (data/systemes.json) : le niveau du joueur fait celui des trouvailles.
const SYSTEME_NIVEAU := "butin_a_niveau"
const SYSTEME_16 := "equipement_16"  # seize emplacements au lieu de quatre


static func cle(id: String, rarete: String = RARETE_COMMUNE, niveau: int = 1) -> String:
	if rarete == "":
		rarete = RARETE_COMMUNE
	if niveau > 1:
		return SEPARATEUR.join([id, rarete, str(niveau)])
	return id if rarete == RARETE_COMMUNE else id + SEPARATEUR + rarete


static func objet_possede(cle_objet: String, quantite: int = 1) -> Dictionary:
	var morceaux := cle_objet.split(SEPARATEUR)
	var objet := {
		"id": morceaux[0],
		"rarete": morceaux[1] if morceaux.size() > 1 else RARETE_COMMUNE,
		"quantite": quantite,
	}
	if morceaux.size() > 2:
		objet["niveau"] = morceaux[2].to_int()
	return objet


## Le nom à montrer : "Épée, niveau 25". Sans niveaux sur la carte, "Épée" ; un
## objet inconnu garde son identifiant.
static func nom(cle_objet: String) -> String:
	var objet := Catalogue.obtenir_objet(cle_objet)
	var niveau := int(objet.get("niveau", 1))
	if str(objet.get("emplacement", "")) == "" \
			or niveau == 1 and not Catalogue.systeme_actif(SYSTEME_NIVEAU):
		return objet.get("nom", cle_objet)
	return "%s, niveau %d" % [objet["nom"], niveau]


## Ce qu'on compare entre deux objets d'un même emplacement : les dégâts d'une
## arme, l'armure d'une protection, la vie ou la mana d'un bijou (1 point de l'un
## vaut 1 point de l'autre). Un même emplacement ne mélange pas armure et vie.
## 0 pour ce qui ne s'équipe pas.
static func force(cle_objet: String) -> int:
	var objet := Catalogue.obtenir_objet(cle_objet)
	if str(objet.get("emplacement", "")) == "":
		return 0
	return objet["degats"] if objet["emplacement"] == "arme" \
		else objet["armure"] + objet["pv_max"] + objet["mana_max"]


## LA fonction qui crée un équipement trouvé ou reçu par [param joueur]
## (l'autoload Joueur). Renvoie sa clé, à donner à inventaire.ramasser().
## La rareté est gardée ; le niveau est celui du joueur, monté juste assez pour
## battre ce qu'il a de mieux, porté ou dans le sac, au même emplacement.
## Système "butin_a_niveau" éteint, ou objet qui ne s'équipe pas : sans niveau.
static func creer_objet(joueur: Node, id: String, rarete: String = RARETE_COMMUNE) -> String:
	var emplacement := str(Catalogue.obtenir_objet(id).get("emplacement", ""))
	if emplacement == "" or not Catalogue.systeme_actif(SYSTEME_NIVEAU):
		return cle(id, rarete)
	return cle(id, rarete, niveau_pour_battre(id, rarete,
		joueur.meilleure_force(emplacement), joueur.personnage.obtenir_niveau()))


## Le plus petit niveau, à partir de [param depart], où l'objet dépasse
## [param force_a_battre].
static func niveau_pour_battre(id: String, rarete: String, force_a_battre: int, depart: int) -> int:
	var au_niveau_1: float = force(id) * float(Catalogue.obtenir_rarete(rarete).get("multiplicateur", 1.0))
	var gain := Catalogue.gain_par_niveau_objet()
	if au_niveau_1 <= 0.0 or gain <= 0.0:
		return depart
	# Saute près du but, puis finit pas à pas : l'arrondi fait foi.
	var niveau := maxi(depart, floori((force_a_battre / au_niveau_1 - 1.0) / gain))
	while force(cle(id, rarete, niveau)) <= force_a_battre:
		niveau += 1
	return niveau


## La protection ou le bijou à donner à la place de [param id] : tant qu'il reste
## un emplacement pour lequel le joueur n'a rien, ce qu'il trouve est pour un de
## ceux-là ("armures" de butin.json). Le reste passe sans changer.
static func piece_pour(joueur: Node, id: String, rng: RandomNumberGenerator) -> String:
	var sorte := str(Catalogue.obtenir_objet(id).get("emplacement", ""))
	if sorte in ["", "arme"] or not Catalogue.systeme_actif(SYSTEME_16) or joueur.meilleure_force(sorte) == 0:
		return id
	var manquants: Array = Catalogue.reglages_butin().get("armures", []).filter(func(ligne: Dictionary) -> bool:
		return _existe(ligne) and joueur.meilleure_force(Catalogue.obtenir_objet(ligne["objet"])["emplacement"]) == 0)
	return str(_choisir(rng, manquants).get("objet", id))


## Vrai pour un objet blanc trouvé alors que [param joueur] porte une meilleure
## couleur au même emplacement : il ne vaut plus que son or. Jamais une tenue d'un
## autre style ni une arme d'une autre famille (mêlée, tir, magie) que les siennes :
## elles servent aux mélanges.
static func ne_vaut_que_l_or(joueur: Node, cle_objet: String) -> bool:
	var objet := Catalogue.obtenir_objet(cle_objet)
	var emplacement := str(objet.get("emplacement", ""))
	if emplacement == "" or objet["rarete"] != RARETE_COMMUNE or not Catalogue.systeme_actif(SYSTEME_OR):
		return false
	var porte: String = joueur.personnage.equipement.obtenir(emplacement)
	if porte == "" or objet_possede(porte)["rarete"] == RARETE_COMMUNE:
		return false
	if emplacement == "arme":
		return Styles.famille(cle_objet) == Styles.famille(porte)
	var style := Styles.style_de_la_tenue(cle_objet)
	return style == "" or style == Styles.style_de_la_tenue(porte)


## Prix d'un exemplaire, en cuivre (0 pour un objet inconnu).
static func prix(cle_objet: String) -> int:
	return int(Catalogue.obtenir_objet(cle_objet).get("valeur", 0))


## Découpe un montant en cuivre : {"or", "argent", "cuivre"} (taux dans
## data/butin.json). La bourse, elle, reste un seul nombre.
static func monnaie(montant: int) -> Dictionary:
	var reglages := Catalogue.reglages_butin()
	var par_argent := maxi(int(reglages.get("cuivre_par_argent", 100)), 1)
	var par_or := par_argent * maxi(int(reglages.get("argent_par_or", 100)), 1)
	var reste := maxi(montant, 0)
	return {"or": reste / par_or, "argent": reste % par_or / par_argent, "cuivre": reste % par_argent}


## "1 argent 25 cuivre", pour les messages (les parts nulles sont tues).
static func texte_monnaie(montant: int) -> String:
	var parts := monnaie(montant)
	var morceaux: Array = []
	for sorte in parts:
		if parts[sorte] > 0:
			morceaux.append("%d %s" % [parts[sorte], sorte])
	return "0 cuivre" if morceaux.is_empty() else " ".join(morceaux)


## Rareté tirée au sort. [param parts] : {id de rareté: poids} ; vide = les
## chances de raretes.json.
static func tirer_rarete(rng: RandomNumberGenerator, parts: Dictionary = {}) -> String:
	if parts.is_empty():
		for rarete in Catalogue.lister_raretes():
			parts[rarete["id"]] = rarete["chance"]
	var lignes: Array = []
	for id_rarete in parts:
		lignes.append({"id": id_rarete, "poids": parts[id_rarete]})
	return str(_choisir(rng, lignes).get("id", RARETE_COMMUNE))


## Un objet tiré dans [param table] : [{"objet": id, "poids": p, "quantite":
## [min, max] (facultatif)}]. Une ligne {"liste": "armes", "poids": p} fait tirer
## dans cette liste de butin.json. Seul ce qui s'équipe peut être mieux que commun.
## Renvoie un objet possédé, ou {} si la table est vide.
static func tirer(table: Array, rng: RandomNumberGenerator, parts: Dictionary = {}) -> Dictionary:
	var ligne := _choisir(rng, table.filter(_existe))
	if ligne.is_empty():
		return {}
	if ligne.has("liste"):
		return tirer(Catalogue.reglages_butin()[ligne["liste"]], rng, parts)
	var id := str(ligne["objet"])
	var intervalle: Array = ligne.get("quantite", [1, 1])
	var quantite := rng.randi_range(int(intervalle[0]), int(intervalle[1]))
	var rarete := RARETE_COMMUNE
	if str(Catalogue.obtenir_objet(id).get("emplacement", "")) != "":
		rarete = tirer_rarete(rng, parts)
	return {"id": id, "rarete": rarete, "quantite": quantite}


## Ce que laisse un ennemi (entrée de pnjs.json) : un objet, tiré d'abord par
## catégorie puis dans la catégorie (data/butin.json). "sienne" : ce qu'il tient ;
## "arme" : n'importe laquelle.
static func butin_de(pnj: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var reglages := Catalogue.reglages_butin()
	var siennes: Array = []
	for porte in pnj.get("equipement", []):
		# Un nom, ou une liste : l'arbalétrier laisse aussi des arcs.
		var lus = reglages.get("objets_des_modeles", {}).get(str(porte["modele"]).get_file().get_basename(), [])
		for id in lus if typeof(lus) == TYPE_ARRAY else [lus]:
			var ligne := {"objet": str(id), "poids": 1}
			if _existe(ligne):
				siennes.append(ligne)
	var tables := {
		"sienne": siennes, "arme": reglages.get("armes", []), "armure": reglages.get("armures", []),
		"potion": reglages.get("potions", []), "pieces": reglages.get("pieces", []),
	}
	var categories: Array = reglages.get("categories", []).filter(
		func(c: Dictionary) -> bool: return not tables[c["categorie"]].is_empty())
	var choisie := _choisir(rng, categories)
	return {} if choisie.is_empty() else tirer(tables[choisie["categorie"]], rng)


# Faux pour un objet d'un système éteint sur cette carte, ou une liste sans rien.
static func _existe(ligne: Dictionary) -> bool:
	if ligne.has("liste"):
		return (Catalogue.reglages_butin().get(ligne["liste"], []) as Array).any(_existe)
	if not ligne.has("objet"):
		return false
	var systeme := str(Catalogue.obtenir_objet(str(ligne["objet"])).get("systeme", ""))
	return systeme == "" or Catalogue.systeme_actif(systeme)


## Ce que contient un coffre (data/coffres.json) : une arme légendaire, très
## rare, un équipement de rareté tirée au sort, un lingot d'or, des pièces ou une
## potion.
static func butin_de_coffre(rng: RandomNumberGenerator) -> Dictionary:
	var reglages := Catalogue.reglages_coffres()
	var butin := Catalogue.reglages_butin()
	match str(_choisir(rng, reglages.get("contenu", [])).get("categorie", "")):
		"legendaire":
			var armes: Array = reglages["armes_legendaires"].filter(
				func(id: String) -> bool: return _existe({"objet": id}))
			return {"id": armes[rng.randi_range(0, armes.size() - 1)], "rarete": LEGENDAIRE, "quantite": 1}
		"equipement":
			return tirer(reglages.get("equipements", []), rng)
		"lingot":
			var trouvaille := tirer(butin.get("pieces", []), rng)
			return {"id": LINGOT, "rarete": RARETE_COMMUNE,
				"quantite": int(trouvaille.get("quantite", 0)) * int(reglages["lingot_facteur"])}
		"pieces":
			return tirer(butin.get("pieces", []), rng)
		"potion":
			return tirer(butin.get("potions", []), rng)
	return {}


# Ligne choisie selon son "poids".
static func _choisir(rng: RandomNumberGenerator, lignes: Array) -> Dictionary:
	var total := 0.0
	for ligne in lignes:
		total += maxf(float(ligne.get("poids", 0.0)), 0.0)
	if total <= 0.0:
		return {}
	var tirage := rng.randf() * total
	var possibles := lignes.filter(func(l: Dictionary) -> bool: return float(l.get("poids", 0.0)) > 0.0)
	for ligne in possibles:
		tirage -= maxf(float(ligne.get("poids", 0.0)), 0.0)
		if tirage < 0.0:
			return ligne
	return possibles.back()
