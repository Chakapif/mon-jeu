extends RefCounted
## =============================================================================
## butin.gd — Objets possédés, tirage au sort et prix (base commune butin/marchand)
## =============================================================================
## Un objet possédé se désigne par sa CLÉ : "epee" (commun), "epee:rare", ou
## "epee:rare:25" avec son niveau (absent : niveau 1). Avec les caractéristiques,
## une tendance en plus dès la qualité peu commune : "epee:rare:25:force". Enchantée,
## son enchantement à la fin : "epee:rare:25:force:brulure" (enchantements.gd).
## C'est elle que rangent le sac et l'équipement, et
## Catalogue.obtenir_objet(clé) en donne nom, dégâts, armure et prix, rareté et
## niveau compris. Sous forme détaillée : {"id", "rarete", "quantite"}, et
## "niveau" au-dessus de 1, "tendance" et "enchantement" s'il en a.
## Réglages : scripts/bdd/data/butin.json et raretes.json.
##
## Donner un équipement au joueur : creer_objet() s'il le trouve, au_niveau() s'il
## lui est promis (récompense au choix). cle() fabrique toutes les clés : aucun
## objet ne dépasse le niveau maximum.
##
##     const Butin := preload("res://scripts/butin.gd")

const RARETE_COMMUNE := "commun"
const SEPARATEUR := ":"
const MONNAIE := "piece"  # va dans la bourse (inventaire.pieces), pas dans le sac
const LINGOT := "lingot_or"  # de l'or aussi : sa valeur va droit à la bourse
const LEGENDAIRE := "legendaire"
const LISTE_BOSS := "boss"
const SYSTEME_OR := "blancs_en_or"  # un objet blanc inutile se change en pièces
## Système (data/systemes.json) : le niveau du joueur fait celui des trouvailles.
const SYSTEME_NIVEAU := "butin_a_niveau"
const SYSTEME_16 := "equipement_16"  # seize emplacements au lieu de quatre
## Liste toute faite : tout ce qui s'équipe sur cette carte.
const EQUIPEMENTS := "equipements"
## Deux emplacements à moins de 3 % l'un de l'autre sont autant en retard : les
## arrondis ne doivent pas toujours désigner le même.
const ECART_EGAL := 0.03
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const BONNE_TENDANCE := 0.01  # voir cote() : départage deux objets, sans compter autrement


static func cle(id: String, rarete: String = RARETE_COMMUNE, niveau: int = 1, tendance := "",
		enchantement := "") -> String:
	if rarete == "" or Catalogue.rarete_a_part(rarete):  # un objet divin n'a que son identifiant
		rarete = RARETE_COMMUNE
	if Catalogue.niveau_max() > 0:  # 0 : table des niveaux abîmée
		niveau = mini(niveau, Catalogue.niveau_max())
	if enchantement != "":
		return SEPARATEUR.join([id, rarete, str(maxi(niveau, 1)), "" if rarete == RARETE_COMMUNE else tendance, enchantement])
	if tendance != "" and rarete != RARETE_COMMUNE:
		return SEPARATEUR.join([id, rarete, str(maxi(niveau, 1)), tendance])
	if niveau > 1:
		return SEPARATEUR.join([id, rarete, str(niveau)])
	return id if rarete == RARETE_COMMUNE else id + SEPARATEUR + rarete


## [param cle_objet], ramenée au niveau maximum. Tout autre texte passe sans changer.
static func cle_permise(cle_objet: String) -> String:
	if cle_objet.count(SEPARATEUR) < 2 or Catalogue.obtenir_objet(cle_objet).is_empty():
		return cle_objet
	var objet := objet_possede(cle_objet)
	return cle(objet["id"], objet["rarete"], objet["niveau"], objet.get("tendance", ""), objet.get("enchantement", ""))


## [param cle_objet] avec une tendance, s'il lui en faut une et qu'il n'en a pas : ce
## qui s'équipe, à partir de peu commun. Une arme prend la sienne, le reste
## [param tendance].
static func avec_tendance(cle_objet: String, tendance: String) -> String:
	var objet := objet_possede(cle_objet)
	if objet["rarete"] == RARETE_COMMUNE or objet.has("tendance") or not a_un_niveau(cle_objet):
		return cle_objet
	if Catalogue.obtenir_objet(cle_objet)["emplacement"] == "arme":
		tendance = Caracteristiques.de_l_arme(cle_objet)
	return cle(objet["id"], objet["rarete"], objet.get("niveau", 1), tendance, objet.get("enchantement", ""))


## La tendance qui sert le plus à [param joueur] pour cet objet : celle de l'arme qu'il
## tient, ou la sienne si c'est une arme. "" sans les caractéristiques.
static func tendance_utile(joueur: Node, cle_objet: String) -> String:
	if not Caracteristiques.actif():
		return ""
	var est_une_arme := str(Catalogue.obtenir_objet(cle_objet).get("emplacement", "")) == "arme"
	return Caracteristiques.de_l_arme(cle_objet if est_une_arme else joueur.personnage.arme_de_combat())


## « Un mélange » : trois fois sur quatre [param utile] ("tendance_selon_l_arme" de
## caracteristiques.json), sinon une au hasard ; pour une arme, la sienne, le critique
## ou la hâte. "" reste "".
static func tirer_tendance(cle_objet: String, utile: String, rng: RandomNumberGenerator = null) -> String:
	if utile == "" or (randf() if rng == null else rng.randf()) < float(Caracteristiques.reglage("tendance_selon_l_arme")):
		return utile
	var possibles: Array = Caracteristiques.reglage("tendances").keys()
	if str(Catalogue.obtenir_objet(cle_objet).get("emplacement", "")) == "arme":
		possibles = [utile, Caracteristiques.CRITIQUE, Caracteristiques.HATE]
	return possibles[(randi() if rng == null else rng.randi()) % possibles.size()]


static func objet_possede(cle_objet: String, quantite: int = 1) -> Dictionary:
	var morceaux := cle_objet.split(SEPARATEUR)
	var objet := {
		"id": morceaux[0],
		"rarete": morceaux[1] if morceaux.size() > 1 else RARETE_COMMUNE,
		"quantite": quantite,
	}
	if morceaux.size() > 2:
		objet["niveau"] = morceaux[2].to_int()
	if morceaux.size() > 3 and morceaux[3] != "":
		objet["tendance"] = morceaux[3]
	if morceaux.size() > 4:
		objet["enchantement"] = morceaux[4]
	return objet


## Le nom à montrer : "Épée, niveau 25". Sans niveaux sur la carte, "Épée" ; un
## outil n'en a jamais, un objet inconnu garde son identifiant.
static func nom(cle_objet: String) -> String:
	var objet := Catalogue.obtenir_objet(cle_objet)
	var niveau := int(objet.get("niveau", 1))
	if not a_un_niveau(cle_objet) \
			or niveau == 1 and not Catalogue.systeme_actif(SYSTEME_NIVEAU):
		return objet.get("nom", cle_objet)
	return "%s, niveau %d" % [objet["nom"], niveau]


## Ce qui s'équipe a un niveau, sauf un outil qui se tient (la longue-vue).
static func a_un_niveau(cle_objet: String) -> bool:
	var objet := Catalogue.obtenir_objet(cle_objet)
	return str(objet.get("emplacement", "")) != "" and objet["type"] != "outil"


## Ce qu'on compare entre deux objets d'un même emplacement : les dégâts d'une
## arme, l'armure d'une protection, la vie ou la mana d'un bijou (1 point de l'un
## vaut 1 point de l'autre). Un même emplacement ne mélange pas armure et vie.
## 0 pour ce qui ne s'équipe pas. Les caractéristiques n'y changent rien : c'est une
## cote, où la qualité compte toujours en entier, et pas la tendance.
static func force(cle_objet: String) -> int:
	var objet := Catalogue.obtenir_objet(cle_objet)
	if str(objet.get("emplacement", "")) == "":
		return 0
	if not Caracteristiques.actif():
		return objet["degats"] if objet["emplacement"] == "arme" else objet["armure"] + objet["pv_max"] + objet["mana_max"]
	var commun := Catalogue.obtenir_objet(objet_possede(cle_objet)["id"])
	var qualite := float(Catalogue.obtenir_rarete(objet["rarete"])["multiplicateur"]) * Catalogue.facteur_de_niveau(int(objet.get("niveau", 1)))
	return roundi(commun["degats"] * qualite) if objet["emplacement"] == "arme" \
		else objet["armure"] + roundi((commun["pv_max"] + commun["mana_max"]) * qualite)


## La cote pour [param joueur] : la force, et à force égale la tendance qui lui sert
## passe devant. Sans cela, une pièce légendaire tombée avec la mauvaise bloquerait
## son emplacement pour toujours.
static func cote(joueur: Node, cle_objet: String) -> float:
	return _cote(cle_objet, tendance_utile(joueur, cle_objet))


static func _cote(cle_objet: String, utile: String) -> float:
	var bonne: bool = utile != "" and objet_possede(cle_objet).get("tendance", "") == utile
	return force(cle_objet) + (BONNE_TENDANCE if bonne else 0.0)


## LA fonction qui crée un équipement trouvé par [param joueur] (l'autoload
## Joueur). Renvoie sa clé, à donner à inventaire.ramasser(). Il est au niveau du
## joueur ; sa rareté monte juste assez pour battre ce que le joueur a de mieux au
## même emplacement. Avant, trouvaille() choisit quel objet lui servira.
## Sa tendance est tirée au sort (tirer_tendance). S'il lui fallait pour cela une
## meilleure rareté qu'avec celle qui sert au joueur, il prend cette dernière.
static func creer_objet(joueur: Node, id: String, rarete: String = RARETE_COMMUNE,
		rng: RandomNumberGenerator = null) -> String:
	if not a_un_niveau(id):
		return cle(id, rarete)
	var utile := tendance_utile(joueur, id)
	var tendance := tirer_tendance(id, utile, rng)
	if not Catalogue.systeme_actif(SYSTEME_NIVEAU):
		return cle(id, rarete, 1, tendance)
	var promis := cle(id, rarete, joueur.personnage.obtenir_niveau())
	var a_battre: float = joueur.meilleure_force(Catalogue.obtenir_objet(id)["emplacement"])
	if tendance != utile:
		var suffit := _premiere_qui_bat(promis, a_battre, utile, utile)
		if suffit != "" and suffit != _premiere_qui_bat(promis, a_battre, tendance, utile):
			tendance = utile
	return cle(id, rarete_pour_battre(promis, a_battre, rng, tendance, utile),
		joueur.personnage.obtenir_niveau(), tendance)


## Un équipement au niveau de [param joueur], avec la rareté annoncée et la tendance
## qui lui sert. Système "butin_a_niveau" éteint : sans niveau.
static func au_niveau(joueur: Node, id: String, rarete: String = RARETE_COMMUNE) -> String:
	if not a_un_niveau(id):
		return cle(id, rarete)
	var niveau: int = joueur.personnage.obtenir_niveau() if Catalogue.systeme_actif(SYSTEME_NIVEAU) else 1
	return cle(id, rarete, niveau, tendance_utile(joueur, id))


## La première rareté, à partir de celle de [param cle_objet], où il dépasse la cote
## [param a_battre] sans changer de niveau. Aucune n'y arrive : la sienne.
## Le légendaire reste exceptionnel : il faut en plus la chance
## "chance_de_monter_en_legendaire" (butin.json).
static func rarete_pour_battre(cle_objet: String, a_battre: float, rng: RandomNumberGenerator = null,
		tendance := "", utile := "") -> String:
	var trouvee: String = objet_possede(cle_objet)["rarete"]
	if not rarete_qui_monte():
		return trouvee
	var voulue := _premiere_qui_bat(cle_objet, a_battre, tendance, utile)
	if voulue == LEGENDAIRE and trouvee != LEGENDAIRE:
		var tirage := randf() if rng == null else rng.randf()
		if tirage >= float(Catalogue.reglages_butin().get("chance_de_monter_en_legendaire", 0.0)):
			return trouvee
	return trouvee if voulue == "" else voulue


## Faux avec "montee_de_rarete": false (butin.json) : un objet trouvé garde la rareté
## tirée au sort, et la rareté reste rare. Vrai par défaut.
static func rarete_qui_monte() -> bool:
	return bool(Catalogue.reglages_butin().get("montee_de_rarete", true))


## Les chances de chaque couleur pour ce que laisse l'ennemi [param pnj] (entrée de
## pnjs.json) : la table de sa source dans "raretes_des_sources" de butin.json. Sa source
## est dans "source_des_ennemis", d'après son id, sinon sa famille ; sinon [param defaut].
## {} : rien de prévu, chacun garde ses chances (celles de raretes.json pour un ennemi).
static func raretes_d_un_ennemi(pnj: Dictionary, defaut := "ordinaire") -> Dictionary:
	var reglages := Catalogue.reglages_butin()
	var noms: Dictionary = reglages.get("source_des_ennemis", {})
	var source := str(noms.get(str(pnj.get("id", "")), noms.get(str(pnj.get("famille", "")), defaut)))
	return reglages.get("raretes_des_sources", {}).get(source, {}).duplicate()


# "" si aucune rareté ne suffit.
static func _premiere_qui_bat(cle_objet: String, a_battre: float, tendance: String, utile: String) -> String:
	var objet := objet_possede(cle_objet)
	var raretes: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	for rarete: String in raretes.slice(maxi(raretes.find(objet["rarete"]), 0)):
		if _cote(cle(objet["id"], rarete, objet.get("niveau", 1), tendance), utile) > a_battre:
			return rarete
	return ""


## L'objet à donner à la place de [param id], trouvé avec la rareté [param rarete].
## Une protection ou un bijou va d'abord à un emplacement vide ("armures" de
## butin.json). Un objet qui ne peut rien améliorer devient un objet pour
## l'emplacement le plus en retard, parmi ceux où une amélioration existe ; un
## légendaire n'est visé que si aucune autre rareté n'améliore quoi que ce soit.
## Plus rien à améliorer nulle part : "".
static func piece_pour(joueur: Node, id: String, rng: RandomNumberGenerator, rarete := RARETE_COMMUNE) -> String:
	var sorte := str(Catalogue.obtenir_objet(id).get("emplacement", ""))
	if sorte == "" or not (Catalogue.systeme_actif(SYSTEME_16) or Catalogue.systeme_actif(SYSTEME_NIVEAU)):
		return id
	var a_battre: Dictionary = joueur.meilleures_forces()
	if sorte != "arme" and Catalogue.systeme_actif(SYSTEME_16) and a_battre.get(sorte, 0) > 0:
		var manquants: Array = Catalogue.reglages_butin().get("armures", []).filter(func(ligne: Dictionary) -> bool:
			return _existe(ligne) and a_battre.get(Catalogue.obtenir_objet(ligne["objet"])["emplacement"], 0) == 0)
		if not manquants.is_empty():
			return str(_choisir(rng, manquants).get("objet", id))
	if not Catalogue.systeme_actif(SYSTEME_NIVEAU):
		return id
	var plafonds: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	plafonds.erase(LEGENDAIRE)
	var essayes: Array = [LEGENDAIRE] if rarete == LEGENDAIRE else [plafonds.back(), LEGENDAIRE]
	if not rarete_qui_monte():  # il restera de la couleur tirée
		essayes = [rarete]
	for plafond: String in essayes:
		if cote(joueur, au_niveau(joueur, id, plafond)) > a_battre.get(sorte, 0):
			return id
		# Tout ce qui, avec cette rareté, battrait ce que le joueur a de mieux.
		var utiles := Catalogue.lister_equipements().filter(func(o: Dictionary) -> bool:
			return cote(joueur, au_niveau(joueur, o["id"], plafond)) > a_battre[o["emplacement"]])
		if not utiles.is_empty():
			return _pour_le_plus_en_retard(joueur, utiles, a_battre, rng)
	return ""


## Ce que reçoit le joueur à la place de [param trouve] ({id, rarete, quantite}) :
## l'objet choisi par piece_pour(). S'il ne lui servirait à rien, une ligne de
## "tout_au_maximum" (butin.json) : tout est au maximum, ou seul un légendaire serait
## meilleur et la chance "chance_de_monter_en_legendaire" n'a pas suffi. Table vide :
## [param trouve], ou l'objet choisi, sans rien remplacer.
static func trouvaille(joueur: Node, trouve: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var remplacants: Array = Catalogue.reglages_butin().get("tout_au_maximum", [])
	var id := piece_pour(joueur, trouve["id"], rng, trouve["rarete"])
	if id != "":
		var choisi := trouve.merged({"id": id}, true)
		if remplacants.is_empty() or not _attend_un_legendaire(joueur, id, trouve["rarete"]):
			return choisi
		if rng.randf() < float(Catalogue.reglages_butin().get("chance_de_monter_en_legendaire", 0.0)):
			return choisi.merged({"rarete": LEGENDAIRE}, true)
	return tirer(remplacants, rng).merged(trouve)


# Vrai si cet objet, plus commun, doit devenir légendaire pour servir à quelque chose.
static func _attend_un_legendaire(joueur: Node, id: String, rarete: String) -> bool:
	if rarete == LEGENDAIRE or not a_un_niveau(id) or not Catalogue.systeme_actif(SYSTEME_NIVEAU):
		return false
	var utile := tendance_utile(joueur, id)
	var a_battre: float = joueur.meilleure_force(Catalogue.obtenir_objet(id)["emplacement"])
	return _premiere_qui_bat(cle(id, rarete, joueur.personnage.obtenir_niveau()), a_battre, utile, utile) == LEGENDAIRE


# En retard : ce qu'il a de mieux, comparé au légendaire de son niveau. À égalité, au
# hasard. Une arme est du style de celle qu'il tient : de tir ou de mêlée.
static func _pour_le_plus_en_retard(joueur: Node, objets: Array, a_battre: Dictionary,
		rng: RandomNumberGenerator) -> String:
	var atteint := {}  # sorte d'emplacement -> part du légendaire déjà atteinte
	for objet: Dictionary in objets:
		var sorte: String = objet["emplacement"]
		atteint[sorte] = minf(atteint.get(sorte, INF),
			a_battre[sorte] / float(force(au_niveau(joueur, objet["id"], LEGENDAIRE))))
	var seuil: float = atteint.values().min() + ECART_EGAL
	var sortes := atteint.keys().filter(func(sorte: String) -> bool: return atteint[sorte] <= seuil)
	var choisie: String = sortes[rng.randi() % sortes.size()]
	var choix := objets.filter(func(o: Dictionary) -> bool: return o["emplacement"] == choisie)
	var tenue := Catalogue.obtenir_objet(joueur.personnage.arme_de_combat())
	if choisie == "arme" and not tenue.is_empty():
		var du_style := choix.filter(func(o: Dictionary) -> bool: return o["combat"] == tenue["combat"])
		if not du_style.is_empty():
			choix = du_style
	return choix[rng.randi() % choix.size()]["id"]


## Vrai pour un objet blanc trouvé alors que [param joueur] porte le même objet dans une
## meilleure couleur : il ne vaut plus que son or. Un objet différent se garde toujours,
## même moins bon : il sert aux mélanges.
static func ne_vaut_que_l_or(joueur: Node, cle_objet: String) -> bool:
	var objet := Catalogue.obtenir_objet(cle_objet)
	var emplacement := str(objet.get("emplacement", ""))
	if emplacement == "" or objet["rarete"] != RARETE_COMMUNE or not Catalogue.systeme_actif(SYSTEME_OR):
		return false
	var porte: String = joueur.personnage.equipement.a_lui(emplacement)
	if porte == "":
		return false
	var sien := objet_possede(porte)
	return sien["rarete"] != RARETE_COMMUNE and sien["id"] == objet_possede(cle_objet)["id"]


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
## dans cette liste, voir lignes(). Seul ce qui s'équipe peut être mieux que commun.
## Renvoie un objet possédé, ou {} si la table est vide.
static func tirer(table: Array, rng: RandomNumberGenerator, parts: Dictionary = {}) -> Dictionary:
	var ligne := _choisir(rng, table.filter(_existe))
	if ligne.is_empty():
		return {}
	if ligne.has("liste"):
		return tirer(lignes(ligne["liste"]), rng, parts)
	var id := str(ligne["objet"])
	var intervalle: Array = ligne.get("quantite", [1, 1])
	var quantite := rng.randi_range(int(intervalle[0]), int(intervalle[1]))
	var rarete := RARETE_COMMUNE
	if str(Catalogue.obtenir_objet(id).get("emplacement", "")) != "":
		rarete = tirer_rarete(rng, parts)
	return {"id": id, "rarete": rarete, "quantite": quantite}


## Les lignes de la liste [param nom_liste] : celle de butin.json, ou EQUIPEMENTS, où une
## pièce ajoutée à objets.json entre toute seule.
static func lignes(nom_liste: String) -> Array:
	if nom_liste == EQUIPEMENTS:
		return Catalogue.lister_equipements().map(
			func(o: Dictionary) -> Dictionary: return {"objet": o["id"], "poids": 1})
	return Catalogue.reglages_butin().get(nom_liste, [])


## Ce que laisse un boss : un objet. [param gains] : le "butin" de ses données, avec ses
## "objets" et ses "raretes". Une carte peut avoir les siens pour tous ses boss, dans
## butin.json : la liste « boss » et les chances « raretes_boss ».
static func du_boss(gains: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var objets := lignes(LISTE_BOSS)
	var raretes: Dictionary = Catalogue.reglages_butin().get("raretes_boss", {})
	return tirer(gains["objets"] if objets.is_empty() else objets, rng,
		(gains["raretes"] if raretes.is_empty() else raretes).duplicate())


## Ce que laisse un ennemi (entrée de pnjs.json) : un objet, tiré d'abord par
## catégorie puis dans la catégorie (data/butin.json). "sienne" : ce qu'il tient ;
## "arme" : n'importe laquelle.
static func butin_de(pnj: Dictionary, rng: RandomNumberGenerator, parts := {}) -> Dictionary:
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
		"a_lancer": reglages.get("a_lancer", []).filter(_existe),
	}
	var categories := _sortes(reglages.get("categories", [])).filter(
		func(c: Dictionary) -> bool: return not tables[c["categorie"]].is_empty())
	var choisie := _choisir(rng, categories)
	return {} if choisie.is_empty() else tirer(tables[choisie["categorie"]], rng, parts)


# Les sortes de butin de [param lignes]. Là où rien ne se lance (système
# « objets_a_lancer »), sans « a_lancer », et les autres à leur "poids_sans_a_lancer".
static func _sortes(lignes: Array) -> Array:
	if Catalogue.reglages_butin().get("a_lancer", []).any(_existe):
		return lignes
	return lignes.filter(func(c: Dictionary) -> bool: return c["categorie"] != "a_lancer").map(
		func(c: Dictionary) -> Dictionary: return c.merged({"poids": c.get("poids_sans_a_lancer", c["poids"])}, true))


# Faux pour un objet d'un système éteint sur cette carte, ou une liste sans rien.
static func _existe(ligne: Dictionary) -> bool:
	if ligne.has("liste"):
		return lignes(ligne["liste"]).any(_existe)
	if not ligne.has("objet"):
		return false
	var systeme := str(Catalogue.obtenir_objet(str(ligne["objet"])).get("systeme", ""))
	return systeme == "" or Catalogue.systeme_actif(systeme)


## Ce que contient un coffre (data/coffres.json) : un légendaire, très rare (une des
## "armes_legendaires", ou un objet de la "liste_legendaire"), un équipement de
## rareté tirée au sort, un lingot d'or, des pièces, une potion ou un objet à lancer.
## [param equipement_voulu] : seulement ce qui s'équipe. [param sorte] : voir coffre.gd.
static func butin_de_coffre(rng: RandomNumberGenerator, equipement_voulu := false, sorte := "") -> Dictionary:
	var reglages := Catalogue.reglages_coffres(sorte)
	var butin := Catalogue.reglages_butin()
	var contenu := _sortes(reglages.get("contenu", []))
	if equipement_voulu:
		contenu = contenu.filter(func(c: Dictionary) -> bool: return c["categorie"] in ["legendaire", "equipement"])
	match str(_choisir(rng, contenu).get("categorie", "")):
		"legendaire":
			if str(reglages.get("liste_legendaire", "")) != "":
				return tirer(lignes(reglages["liste_legendaire"]), rng, {LEGENDAIRE: 1})
			var armes: Array = reglages["armes_legendaires"].filter(
				func(id: String) -> bool: return _existe({"objet": id}))
			return {"id": armes[rng.randi_range(0, armes.size() - 1)], "rarete": LEGENDAIRE, "quantite": 1}
		"equipement":  # "raretes" du coffre, ou celles de raretes.json
			return tirer(reglages.get("equipements", []), rng, reglages.get("raretes", {}).duplicate())
		"lingot":
			var trouvaille := tirer(butin.get("pieces", []), rng)
			return {"id": LINGOT, "rarete": RARETE_COMMUNE,
				"quantite": int(trouvaille.get("quantite", 0)) * int(reglages["lingot_facteur"])}
		"pieces":
			return tirer(butin.get("pieces", []), rng)
		"potion":
			return tirer(butin.get("potions", []), rng)
		"a_lancer":
			return tirer(butin.get("a_lancer", []), rng)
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
