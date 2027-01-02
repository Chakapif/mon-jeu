class_name Marchand
extends RefCounted
## =============================================================================
## marchand.gd — Le commerce : stock, prix, achat et rachat
## =============================================================================
## Le stock appartient à la partie du joueur (joueur.gd le sauvegarde). Il est
## retiré au sort quand une quête a été rendue depuis le dernier tirage, ou quand
## la liste en vente a changé ("edition"), à l'ouverture de la boutique.
## Sur une carte sans hasard (gains_fixes.gd), rien n'est tiré : l'équipement a la couleur de
## la réputation, et a_venir() dit ce qui s'ouvrira ensuite.
## Réglages : scripts/bdd/data/marchand.json. Une ligne de "stock" est tirée au
## sort selon son "poids", ou, avec "toujours": true, en vente à chaque fois.
## "toujours" : {système: [objets]}, là à chaque visite. "sans_fin" : ne s'épuisent pas.
## "qualites_par_piece" : {"arme": 2} vend chaque arme toujours en vente en deux
## qualités voisines au lieu d'une (système « deux_qualites »).
## Système "trois_marchands" : le stock reste un seul, et "rayons" dit quel
## personnage vend quoi. Tous achètent tout ; les rachats sont communs.
## "equipements" : à la place de l'équipement tiré, quelques objets d'une seule
## couleur, au même prix.
## Les méthodes d'échange renvoient "" ou la raison du refus, sans rien changer.

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Outils := preload("res://scripts/outils.gd")
const Tenues := preload("res://scripts/tenues.gd")
const Sacs := preload("res://scripts/sacs.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const SYSTEME_TROIS := "trois_marchands"
## Mots de "rayons", en plus des noms d'emplacement (arme, bouclier, torse...).
const TOUT_L_EQUIPEMENT := "equipement"
const TOUT := "tout"

## clé d'objet -> quantité restante. Un article épuisé reste à 0.
var stock: Dictionary = {}
## Nombre de quêtes rendues au dernier tirage ; -1 : jamais tiré.
var cycle := -1
## "edition" de la liste au dernier tirage ; 0 : une partie d'avant ce réglage.
var edition := 0
## Ventes qu'on peut reprendre, la plus récente d'abord, communes à tous les
## marchands : {"cle", "quantite", "prix" (reçu à la vente)}. Ce qui est parti d'un
## seul « Tout vendre » porte en plus le même numéro, "lot".
var rachats: Array = []
## La réputation pour laquelle les outils en vente ont été choisis ; -1 : jamais.
var reputation_des_outils := -1
## Une tenue de style a déjà été ajoutée à ce stock.
var tenue_proposee := false
## Les personnages dont l'étal a brûlé (etals_pilles.gd), jusqu'à ce qu'il soit rebâti.
var pilles: Array = []


## [param niveau] : celui du joueur, donné à ce qui s'équipe (système
## "butin_a_niveau"). [param arme] : celle qu'il tient, pour les tendances des
## articles (Butin.tirer_tendance).
func renouveler_si_besoin(quetes: GestionnaireQuetes, rng: RandomNumberGenerator, niveau := 1, arme := "") -> void:
	_tirer_le_stock(quetes, rng, arme)
	_changer_les_outils(quetes.reputation())
	if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU):
		_mettre_au_niveau(niveau)
	# Un article d'un système éteint ici : la partie vient d'une autre carte.
	for cle: String in stock.keys():
		if not Butin._existe({"objet": cle}):
			stock.erase(cle)
	# Ce qu'il a toujours : un outil perdu ne doit pas bloquer son système.
	var toujours: Dictionary = Catalogue.reglages_marchand().get("toujours", {})
	for systeme in toujours:
		if Catalogue.systeme_actif(systeme):
			for id: String in toujours[systeme]:
				stock[id] = maxi(int(stock.get(id, 0)), 1)


# La réputation a changé sans nouveau stock (une quête de l'histoire) : seuls les outils changent,
# le reste, potions et équipement, garde ce qu'il lui restait. Son étal brûlé : une fois rebâti.
func _changer_les_outils(reputation: int) -> void:
	if not GainsFixes.actif() or reputation == reputation_des_outils:
		return
	var neufs := GainsFixes.outils_du_marchand(reputation)
	if Catalogue.systeme_actif("etals_pilles") and neufs.keys().any(func(cle: String) -> bool: return vendeur_de(cle) in pilles):
		return
	reputation_des_outils = reputation
	for cle: String in stock.keys():
		if Outils.est_un_outil(cle) and Outils.rang(cle) > 0 and not neufs.has(cle):
			stock.erase(cle)
	for cle: String in neufs:
		if not stock.has(cle):
			stock[cle] = neufs[cle]
	var arbre := Engine.get_main_loop() as SceneTree
	var debug: Node = arbre.root.get_node_or_null("Debug") if arbre != null else null
	if debug != null:
		debug.noter("butin", "outils en vente, réputation %d : %s" % [reputation, ", ".join(neufs.keys()) if not neufs.is_empty() else "ceux du départ"])


func _tirer_le_stock(quetes: GestionnaireQuetes, rng: RandomNumberGenerator, arme: String) -> void:
	var reglages := Catalogue.reglages_marchand()
	var edition_en_vente := int(reglages.get("edition", 0))
	if quetes.total_rendues() == cycle and edition == edition_en_vente and _a_la_couleur_de(quetes.reputation()):
		return
	cycle = quetes.total_rendues()
	edition = edition_en_vente
	tenue_proposee = GainsFixes.actif()
	if GainsFixes.actif():
		stock = GainsFixes.stock_du_marchand(self, quetes, arme)
		_sans_les_pilles()
		return
	stock = Outils.pour_le_marchand(quetes.reputation(), rng)
	var parts := parts_de_rarete(mini(quetes.total_rendues(), Catalogue.paliers_reputation().size() - 1))  # jamais celle de l'histoire
	for ligne: Dictionary in reglages.get("stock", []):
		if ligne.get("toujours", false):
			for article: Dictionary in Butin.lignes(ligne["liste"]) if ligne.has("liste") else [ligne]:
				for tire: Dictionary in _qualites(Butin.tirer([article.merged({"poids": 1}, true)], rng, parts.duplicate()), parts):
					_ajouter(tire, arme, rng)
	var choisis: Dictionary = reglages.get("equipements", {})
	for i in int(reglages.get("taille_stock", 0)):
		var tire := Butin.tirer(reglages.get("stock", []), rng, parts.duplicate())
		# Un équipement tiré ne donne alors rien : il reste autant de potions.
		if choisis.is_empty() or not _s_equipe(tire.get("id", "")):
			_ajouter(tire, arme, rng)
	if not choisis.is_empty():
		_ajouter_l_equipement(choisis, reglages.get("stock", []), arme, rng)
	tenue_proposee = false
	var legendaires: Array = reglages.get("legendaires", [])
	if not legendaires.is_empty():
		stock[Butin.cle(legendaires[rng.randi_range(0, legendaires.size() - 1)], Butin.LEGENDAIRE)] = 1
	_sans_les_pilles()


# Sans hasard, l'équipement suit la réputation : un palier passé sans que l'étal soit refait (une
# partie relue, une quête finie loin de l'histoire), et il est à refaire.
func _a_la_couleur_de(reputation: int) -> bool:
	if not GainsFixes.actif():
		return true
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var voulues := GainsFixes.couleurs_du_marchand(reputation)
	var vendues := {}  # id -> le rang de la plus belle en vente
	for cle: String in stock:
		var objet := Butin.objet_possede(cle)
		if voulues.has(objet["id"]):
			vendues[objet["id"]] = maxi(int(vendues.get(objet["id"], -1)), rangs.find(objet["rarete"]))
	for id: String in vendues:
		if vendues[id] != rangs.find(voulues[id]):
			return false
	return true


## Ce que [param id_pnj] vendra de mieux quand la réputation aura monté, sur une carte sans
## hasard : [{"cle": "epee:rare", "reputation": 5}], chaque couleur à venir de chaque pièce et
## chaque qualité à venir de chaque outil, de la plus proche à la plus lointaine. Rien : tout ce
## qu'il peut vendre est ouvert.
static func a_venir(id_pnj: String, reputation: int) -> Array:
	var suite: Array = []
	if not GainsFixes.actif():
		return suite
	var tous: bool = not Catalogue.systeme_actif(SYSTEME_TROIS) or not Catalogue.reglages_marchand().get("rayons", {}).has(id_pnj)
	var couleurs := GainsFixes.couleurs_du_marchand(reputation)  # id -> la dernière couleur dite
	var outils := GainsFixes.outils_du_marchand(reputation)
	for plus_tard in range(reputation + 1, Catalogue.paliers_reputation().size()):
		var neuves: Array = []
		var futures := GainsFixes.couleurs_du_marchand(plus_tard)
		for id: String in futures:
			if futures[id] != couleurs.get(id, ""):
				couleurs[id] = futures[id]
				neuves.append(Butin.cle(id, futures[id]))
		for cle: String in GainsFixes.outils_du_marchand(plus_tard):
			if not outils.has(cle):
				outils[cle] = 1
				neuves.append(cle)
		for cle: String in neuves:
			if tous or vendeur_de(cle) == id_pnj:
				suite.append({"cle": cle, "reputation": plus_tard})
	return suite


# --- Un étal pillé (système « etals_pilles ») ---

## L'étal de [param id_pnj] brûle : il ne garde que ses « reste » articles les moins chers, et un peu
## de ce que dit « au_moins » ({objet: nombre}, marchand.json) : de quoi manger et se soigner. Les
## ventes du joueur restent à reprendre. Renvoie combien d'articles sont perdus.
func piller(id_pnj: String) -> int:
	if id_pnj not in pilles:
		pilles.append(id_pnj)
	return _ne_garder_que_le_reste(id_pnj)


## Rebâti : son étal est de nouveau plein ; ceux des autres ne changent pas.
func rebatir(id_pnj: String, quetes: GestionnaireQuetes = null, arme := "") -> void:
	pilles.erase(id_pnj)
	if quetes == null or not GainsFixes.actif():
		return
	var plein := GainsFixes.stock_du_marchand(self, quetes, arme)
	for cle: String in plein:
		if vendeur_de(cle) == id_pnj:
			var la := _deja_en_stock(cle)
			stock[la] = maxi(int(stock.get(la, 0)), int(plein[cle]))


# La clé sous laquelle l'article [param cle] est déjà en stock : la sienne, ou celle du même objet
# dans la même couleur à un autre niveau (le stock est au niveau du héros depuis sa dernière
# visite, le stock plein est écrit au niveau 1). Sans cela, la pièce restée pendant le feu
# serait là deux fois une fois l'étal rebâti.
func _deja_en_stock(cle: String) -> String:
	if stock.has(cle) or not Butin.a_un_niveau(cle):
		return cle
	var voulu := Butin.objet_possede(cle)
	for autre: String in stock:
		var objet := Butin.objet_possede(autre)
		if objet["id"] == voulu["id"] and objet["rarete"] == voulu["rarete"]:
			return autre
	return cle


## Le stock sera refait à la prochaine visite : une quête de l'histoire vient de finir (histoire.gd), une
## des six vagues est tenue (dix_vagues.gd). Les quêtes de l'histoire ne comptent pas dans total_rendues().
func regarnir() -> void:
	cycle = -1


func _sans_les_pilles() -> void:
	if Catalogue.systeme_actif("etals_pilles"):
		for id_pnj: String in pilles:
			_ne_garder_que_le_reste(id_pnj)


func _ne_garder_que_le_reste(id_pnj: String) -> int:
	var sans_fin: Array = Catalogue.reglages_marchand().get("sans_fin", [])
	var articles := articles_de(id_pnj).keys().filter(func(cle: String) -> bool:
		return int(stock[cle]) > 0 and cle not in sans_fin)
	articles.sort_custom(func(a: String, b: String) -> bool: return prix_achat(a) < prix_achat(b))
	var perdus := 0
	var au_moins: Dictionary = Catalogue.reglages_marchand().get("au_moins", {})
	for cle: String in articles.slice(int(Catalogue.reglages_horloge()["pillage"]["reste"])):
		var sauve := mini(int(stock[cle]), int(au_moins.get(cle, 0)))
		perdus += int(stock[cle]) - sauve
		stock[cle] = sauve
	return perdus


# "nombre" [min, max] objets de [param table], tous différents, de la même "rarete".
func _ajouter_l_equipement(choisis: Dictionary, table: Array, arme: String, rng: RandomNumberGenerator) -> void:
	var restants := table.filter(func(ligne: Dictionary) -> bool: return _s_equipe(ligne.get("objet", "")))
	for i in rng.randi_range(int(choisis["nombre"][0]), int(choisis["nombre"][1])):
		var tire := Butin.tirer(restants, rng, {choisis["rarete"]: 1})
		_ajouter(tire, arme, rng)
		restants = restants.filter(func(ligne: Dictionary) -> bool: return ligne["objet"] != tire.get("id"))


static func _s_equipe(cle: String) -> bool:
	return str(Catalogue.obtenir_objet(cle).get("emplacement", "")) != ""


func _ajouter(tire: Dictionary, arme: String, rng: RandomNumberGenerator) -> void:
	if not tire.is_empty():
		var cle := Butin.cle(tire["id"], tire["rarete"])
		if Caracteristiques.actif() and Butin.a_un_niveau(cle):
			var en_vente: String = Catalogue.obtenir_objet(cle)["emplacement"]
			var utile := Caracteristiques.de_l_arme(cle if en_vente == "arme" else arme)
			cle = Butin.cle(tire["id"], tire["rarete"], 1, Butin.tirer_tendance(cle, utile, rng))
		stock[cle] = int(stock.get(cle, 0)) + int(tire["quantite"])


## À partir d'un niveau, une tenue d'un autre style, une par stock (marchand.json).
func proposer_une_tenue(joueur: Node, rng: RandomNumberGenerator) -> void:
	var niveau := int(Catalogue.reglages_marchand().get("niveau_des_tenues", 0))
	if tenue_proposee or niveau <= 0 or joueur.personnage.obtenir_niveau() < niveau:
		return
	tenue_proposee = true
	stock[Tenues.une_autre(joueur, rng)] = 1
	_sans_les_pilles()


# [param tire], et les autres qualités à vendre de la même pièce, de la moins bonne à la
# meilleure : celle juste au-dessus tant que la réputation la permet ([param parts]),
# sinon celle juste en dessous.
func _qualites(tire: Dictionary, parts: Dictionary) -> Array:
	var emplacement := str(Catalogue.obtenir_objet(tire.get("id", "")).get("emplacement", ""))
	var voulues := int(Catalogue.reglages_marchand().get("qualites_par_piece", {}).get(emplacement, 1))
	if voulues < 2 or not Catalogue.systeme_actif("deux_qualites"):
		return [tire]
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var plafond: int = parts.keys().filter(func(r: String) -> bool: return parts[r] > 0.0) \
		.map(func(r: String) -> int: return rangs.find(r)).max()
	var bas: int = rangs.find(tire["rarete"])
	var haut := mini(bas + voulues - 1, maxi(plafond, bas))
	bas = maxi(haut - voulues + 1, 0)
	return range(bas, haut + 1).map(func(rang: int) -> Dictionary: return tire.merged({"rarete": rangs[rang]}, true))


## Ce que vend le personnage [param id_pnj] : clé -> quantité restante. Tout le
## stock s'il n'a pas de rayon à lui, comme sur la carte de jeu.
func articles_de(id_pnj: String) -> Dictionary:
	if not Catalogue.systeme_actif(SYSTEME_TROIS) \
			or not Catalogue.reglages_marchand().get("rayons", {}).has(id_pnj):
		return stock
	var articles := {}
	for cle: String in stock:
		if vendeur_de(cle) == id_pnj:
			articles[cle] = stock[cle]
	return articles


## Le seul marchand qui vend cet objet : le premier de "rayons" qui en veut. Il se
## décide sur l'emplacement : une pièce ajoutée à objets.json trouve le sien seule.
## Un outil qui se tient (la longue-vue) reste un outil, pas une arme.
static func vendeur_de(cle: String) -> String:
	if Sacs.vendeur(cle) != "":
		var vendeur := Sacs.vendeur(cle)
		return Catalogue.reglages_marchand().get("remplacants", {}).get(vendeur, vendeur)  # apres_la_nuit.gd
	var emplacement: String = Catalogue.obtenir_objet(cle)["emplacement"] if Butin.a_un_niveau(cle) else ""
	var rayons: Dictionary = Catalogue.reglages_marchand().get("rayons", {})
	for id_pnj: String in rayons:
		var voulus: Array = rayons[id_pnj]
		if TOUT in voulus or emplacement != "" and (TOUT_L_EQUIPEMENT in voulus or emplacement in voulus):
			return id_pnj
	return ""


# Le joueur a pu gagner des niveaux depuis le tirage : mêmes articles, à son niveau.
func _mettre_au_niveau(niveau: int) -> void:
	var au_niveau := {}
	for cle: String in stock:
		var objet := Butin.objet_possede(cle)
		var voulue := cle
		if Butin.a_un_niveau(cle):
			voulue = Butin.cle(objet["id"], objet["rarete"], niveau, objet.get("tendance", ""))
		au_niveau[voulue] = int(au_niveau.get(voulue, 0)) + int(stock[cle])
	stock = au_niveau


## Poids des raretés chez le marchand, selon la réputation : une ligne par palier
## dans "raretes_par_reputation". Sans ces lignes, "peu commun" grandit un peu.
static func parts_de_rarete(reputation: int) -> Dictionary:
	var paliers: Array = Catalogue.reglages_marchand().get("raretes_par_reputation", [])
	if not paliers.is_empty():
		return paliers[clampi(reputation, 0, paliers.size() - 1)].duplicate()
	var parts := {}
	for rarete in Catalogue.lister_raretes():
		parts[rarete["id"]] = float(rarete["chance"])
	if parts.has("peu_commun"):
		parts["peu_commun"] *= 1.0 + reputation * float(
			Catalogue.reglages_marchand().get("bonus_peu_commun_par_palier", 0.0))
	return parts


## Ce que le joueur paie pour un exemplaire : sa valeur, rareté comprise, et
## "prix_par_niveau" (0,02 : 2 % de plus) à chaque niveau de l'objet. L'équipement de
## "equipements" a son prix à lui.
static func prix_achat(cle: String) -> int:
	var reglages := Catalogue.reglages_marchand()
	var choisis: Dictionary = reglages.get("equipements", {})
	if not choisis.is_empty() and _s_equipe(cle) and Catalogue.obtenir_objet(cle)["rarete"] == choisis["rarete"]:
		return int(choisis["prix"])
	var objet := Catalogue.obtenir_objet(cle)
	var niveau := int(objet.get("niveau", 1))
	# Le bleu et le violet des marchands sans hasard ont leur prix (GainsFixes.part_du_prix).
	var part := GainsFixes.part_du_prix(str(objet.get("rarete", ""))) if _s_equipe(cle) else 1.0
	return maxi(roundi(Butin.prix(cle) * float(reglages.get("multiplicateur_vente", 1.0))
		* (1.0 + float(reglages.get("prix_par_niveau", 0.0)) * (niveau - 1)) * part), 1)


## Ce que le marchand lui en donne : toujours moins que le prix d'achat.
static func prix_rachat(cle: String) -> int:
	# Une pièce de quête montée par ce que le héros portait : au prix de la couleur prévue.
	var prix := floori(Butin.prix(PiecesDesQuetes.pour_la_revente(cle)) * float(
		Catalogue.reglages_marchand().get("multiplicateur_rachat", 0.0)))
	return clampi(prix, 0, prix_achat(cle) - 1)


func acheter(cle: String, inventaire: Inventaire) -> String:
	if int(stock.get(cle, 0)) <= 0:
		return "Cet article est épuisé."
	if Sacs.est_un_sac(cle):  # il remplace le sien, sans entrer dans le sac
		return Sacs.acheter(self, cle, inventaire)
	if inventaire.pieces < prix_achat(cle):
		return "Pas assez de pièces."
	if not inventaire.peut_recevoir(cle):
		return "Sac plein."
	inventaire.payer(prix_achat(cle))
	inventaire.ramasser(cle)
	if cle not in Catalogue.reglages_marchand().get("sans_fin", []):
		stock[cle] -= 1
	return ""


func vendre(cle: String, inventaire: Inventaire) -> String:
	# Un clic droit de travers ferait perdre la hache : le meilleur outil reste.
	if Outils.est_un_outil(cle) and not Outils.est_en_trop(cle, inventaire):
		return "Gardez votre outil, vous en aurez besoin."
	if inventaire.est_protege(cle):
		return "Cet objet est protégé de la vente."
	if not inventaire.retirer(cle, 1):
		return "Vous n'en avez plus."
	inventaire.gagner_pieces(prix_rachat(cle))
	if Catalogue.systeme_actif("rachat_marchand"):
		_noter_vente(cle, 1, prix_rachat(cle))
	return ""


## Ce que « Tout vendre » prendrait dans le sac, une ligne par case : {"cle",
## "quantite", "prix"}. Restent les objets protégés et les types d'objets de
## "tout_vendre_garde" (marchand.json) : potions, outils, objets de quête. Reste aussi
## un exemplaire de [param arme], celle que le joueur reprendra (joueur.gd).
static func a_vendre(inventaire: Inventaire, arme := "") -> Array:
	var gardes: Array = Catalogue.reglages_marchand().get("tout_vendre_garde", [])
	var ventes: Array = []
	for pile in inventaire.cases():
		var cle: String = pile.get("cle", "")
		var objet := Catalogue.obtenir_objet(cle)
		if objet.is_empty() or objet["type"] in gardes or inventaire.est_protege(cle):
			continue
		var quantite := int(pile["quantite"])
		if cle == arme:
			arme = ""
			quantite -= 1
		if quantite > 0:
			ventes.append({"cle": cle, "quantite": quantite, "prix": prix_rachat(cle) * quantite})
	return ventes


## L'équipement blanc de a_vendre(), une ligne par objet. Reste aussi un exemplaire de
## chaque clé de [param gardes].
static func blancs_a_vendre(inventaire: Inventaire, gardes: Array) -> Array:
	var restent := gardes.duplicate()
	var ventes: Array = []
	for vente: Dictionary in a_vendre(inventaire):
		var cle: String = vente["cle"]
		if not _s_equipe(cle) or Catalogue.obtenir_objet(cle)["rarete"] != Butin.RARETE_COMMUNE:
			continue
		if cle in restent:
			restent.erase(cle)
		else:
			ventes.append(vente)
	return ventes


## Vend d'un coup tout ce que donne a_vendre(), et le renvoie ([] : rien à vendre).
func vendre_tout(inventaire: Inventaire, arme := "") -> Array:
	return vendre_le_lot(a_vendre(inventaire, arme), inventaire)


## Vend d'un coup [param ventes] (a_vendre(), blancs_a_vendre()), et les renvoie.
## Tout reste à racheter, même au-delà de "rachats_max" lignes.
func vendre_le_lot(ventes: Array, inventaire: Inventaire) -> Array:
	if ventes.is_empty() or not inventaire.retirer_piles(ventes):
		return []
	if Catalogue.systeme_actif("rachat_marchand"):
		var lot := 1
		for vente: Dictionary in rachats:
			lot = maxi(lot, int(vente.get("lot", 0)) + 1)
		rachats = ventes.map(func(v: Dictionary) -> Dictionary: return v.merged({"lot": lot})) + rachats
		_borner_rachats()
	inventaire.gagner_pieces(ventes.reduce(func(total: int, v: Dictionary) -> int: return total + v["prix"], 0))
	return ventes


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


## Un objet qui n'a pas été vendu par le joueur (larcin.gd) : il le reprend à [param prix].
func deposer(cle: String, quantite: int, prix: int) -> void:
	rachats.push_front({"cle": cle, "quantite": quantite, "prix": prix})
	_borner_rachats()


## Ce qui s'équipe quitte la liste de rachat : la mort coûte l'équipement, on ne le
## reprend pas ici.
func oublier_l_equipement() -> void:
	rachats = rachats.filter(func(vente: Dictionary) -> bool:
		return not _s_equipe(vente["cle"]))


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


# Garde les "rachats_max" dernières ventes. Un « Tout vendre » n'en fait qu'une, quel
# que soit son nombre de lignes : il ne pousse pas ses propres objets hors de la liste.
func _borner_rachats() -> void:
	var limite := int(Catalogue.reglages_marchand().get("rachats_max", 12))
	var ventes := 0
	var lot := 0
	for rang in rachats.size():
		var sien := int(rachats[rang].get("lot", 0))
		if sien == 0 or sien != lot:
			ventes += 1
		lot = sien
		if ventes > limite:
			rachats.resize(rang)
			return


func vers_dictionnaire() -> Dictionary:
	var ecrit := {"cycle": cycle, "edition": edition, "stock": stock.duplicate(), "rachats": rachats.duplicate(true),
		"tenue_proposee": tenue_proposee}
	if reputation_des_outils >= 0:
		ecrit["reputation_des_outils"] = reputation_des_outils
	if not pilles.is_empty():
		ecrit["pilles"] = pilles.duplicate()
	return ecrit


func charger_dictionnaire(donnees: Dictionary) -> void:
	cycle = int(donnees.get("cycle", -1))
	edition = int(donnees.get("edition", 0))
	reputation_des_outils = int(donnees.get("reputation_des_outils", -1))
	tenue_proposee = donnees.get("tenue_proposee", false) == true
	var lus: Variant = donnees.get("pilles", [])
	pilles = lus.filter(func(id: Variant) -> bool: return id is String) if lus is Array else []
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
		var lue := {"cle": vente["cle"], "quantite": int(vente["quantite"]), "prix": maxi(int(vente["prix"]), 0)}
		if vente.get("lot") is int or vente.get("lot") is float:
			lue["lot"] = int(vente["lot"])
		rachats.append(lue)
	_borner_rachats()
