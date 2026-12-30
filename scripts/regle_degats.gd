extends RefCounted
## =============================================================================
## regle_degats.gd — Une seule règle pour les dégâts de toutes les attaques
## =============================================================================
## Système « regle_degats » (data/systemes.json), nombres dans
## data/regle_degats.json. capacites.json garde les dégâts de base de chaque
## attaque : cette règle dit ce qu'ils doivent valoir.
##
##   base, par cible = budget par seconde × (incantation + recharge) × coefficients
##   (« cycle_max_s » pour un coup ultime : il n'est pas payé pour ses 90 s d'attente)
##   dégâts réels    = base × (niveau + arme ÷ budget par seconde)
##
## L'arme ajoute ses dégâts au budget de chaque seconde : elle compte autant pour
## un gros coup lent que pour dix petits.
##
## La vie des ennemis en secondes (« tient_s ») a son propre système,
## « vie_en_secondes » : une carte peut garder l'un et éteindre l'autre. Le héros
## de référence aussi, « equipement_de_reference », et il est réservé aux cartes
## citées dans data/systemes_reserves.json.
##
## Une attaque de plus : lancer « /degats » (ou test_regle_degats.gd), qui donne le
## nombre attendu à côté de celui des données.

const CHEMIN := "res://scripts/bdd/data/regle_degats.json"
const SYSTEME := "regle_degats"
const SYSTEME_VIE := "vie_en_secondes"
const SYSTEME_REFERENCE := "equipement_de_reference"
## À partir de cette attente, un coup ultime : il ne compte que « cycle_max_s ».
const ULTIME_S := 60.0
## Outil de test, et seule exception à la règle : voir touche_1().
const TOUCHE_1 := "attaque_1_zone"
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const AttaqueFixee := preload("res://scripts/attaque_fixee.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Butin := preload("res://scripts/butin.gd")
const RegleUltimes := preload("res://scripts/regle_ultimes.gd")

static var _reglages := {}


static func active() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func vie_active() -> bool:
	return Catalogue.systeme_actif(SYSTEME_VIE)


static func reference_active() -> bool:
	return Catalogue.systeme_actif(SYSTEME_REFERENCE)


static func reglage(nom: String) -> float:
	return float(_nombres()[nom])


static func _nombres() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


# --- Le héros -----------------------------------------------------------------

## Par combien le niveau et l'arme multiplient une base.
static func facteur(niveau: float, arme: int) -> float:
	return niveau + arme / reglage("budget_par_seconde")


## Secondes avant de pouvoir relancer l'attaque.
static func cycle(attaque: Dictionary) -> float:
	return float(attaque.get("incantation_s", 0.0)) + float(attaque["delai_recharge"])


## La base que la règle donne à une attaque, par cible touchée.
static func attendu(attaque: Dictionary) -> float:
	if RegleUltimes.concerne(attaque):
		return RegleUltimes.base_de_reference(attaque)
	var compte := cycle(attaque)
	if compte >= ULTIME_S:
		compte = reglage("cycle_max_s")
	var base := reglage("budget_par_seconde") * compte
	if attaque["effet"] == "frappe":
		base *= reglage("contact")
	if float(attaque.get("incantation_s", 0.0)) > 0.0 and attaque.get("annulee_en_bougeant", false):
		base *= reglage("incantation")
	if attaque["effet"] == "projectile" and int(attaque.get("nombre", 1)) > 1:  # par flèche
		base *= reglage("zone") * reglage("eventail")
	if attaque["effet"] == "tourbillon_lames":  # par passe
		base *= reglage("contact") * reglage("zone") / int(attaque["nombre"])
	if (en_zone(attaque) or attaque["effet"] == "pluie_fleches") and not exceptee(attaque):
		base *= reglage("zone")
	base /= int(attaque.get("par_ennemi", 1))  # combien de fois elle touche le même
	if attaque.get("automatique", false):
		base *= reglage("automatique")
	if attaque["effet"] == "charge":  # il heurte tout sur son passage, et s'éloigne
		base *= reglage("contact") * reglage("zone") * reglage("mouvement")
	if attaque["effet"] == "tourbillon_lames":  # il ne peut ni se protéger ni esquiver
		base *= reglage("tourbillon")
	return base


static func en_zone(attaque: Dictionary) -> bool:
	return float(attaque.get("rayon_explosion", 0.0)) > 0.0 or attaque.has(TOUCHE_1)


## Vrai pour une attaque en zone à dégâts pleins, si « exceptions » la déclare.
static func exceptee(attaque: Dictionary) -> bool:
	return attaque.has(TOUCHE_1) and TOUCHE_1 in _nombres()["exceptions"]


## Rayon de l'outil de test, en mètres ; 0 : éteint.
static func zone_touche_1() -> float:
	return Catalogue.reglage("attaque_1_zone_m") if Catalogue.systeme_actif(TOUCHE_1) else 0.0


## L'attaque telle que la touche 1 la lance. Outil de test allumé, elle touche aussi
## les ennemis autour de sa cible, sans la réduction des zones. Celle qui a déjà sa
## propre zone garde la plus grande des deux, et ses dégâts.
static func touche_1(attaque: Dictionary) -> Dictionary:
	var rayon := zone_touche_1()
	if not attaque.has("degats") or rayon <= float(attaque.get("rayon_explosion", 0.0)):
		return attaque
	if attaque.has("rayon_explosion"):
		return attaque.merged({"rayon_explosion": rayon}, true)
	return attaque.merged({TOUCHE_1: rayon})


## Toutes les attaques du joueur, sous la forme de capacites.json : ses capacités,
## et l'arme qui frappe seule, au contact et à l'arc. Celles de contact au rythme de
## [param arme] (une clé d'objet).
static func attaques(arme := "") -> Array:
	# Pas celles d'un système éteint sur cette carte (les styles).
	var toutes := Catalogue.lister_capacites().filter(func(c): return c.has("degats") \
		and (not c.has("systeme") or Catalogue.systeme_actif(c["systeme"])))
	if Catalogue.systeme_actif("auto_attaque_joueur"):
		for auto in [["Coup automatique (contact)", "frappe", ""], ["Tir automatique (arc)", "projectile", "_distance"]]:
			toutes.append({"id": "auto_attaque" + auto[2], "nom": auto[0], "effet": auto[1], "automatique": true,
				"degats": int(Catalogue.reglage("auto_attaque_degats" + auto[2])),
				"delai_recharge": Catalogue.reglage("auto_attaque_intervalle%s_s" % auto[2]), "cout_mana": 0})
	return toutes.map(func(a): return Catalogue.au_rythme_de_l_arme(a, arme))


## Vrai si la base de l'attaque suit la règle, à la marge près.
static func dans_la_regle(attaque: Dictionary) -> bool:
	var voulu := attendu(attaque)
	return absf(int(attaque["degats"]) - voulu) <= maxf(voulu * reglage("marge"), 0.5) \
		and (exceptee(attaque) or not en_zone(attaque) or attaque["degats"] == attaque.get("degats_explosion"))


# --- Le héros de référence ----------------------------------------------------
# Du niveau du joueur, avec un équipement complet d'une rareté fixée par ennemi
# (« equipement_de_reference »). Les ennemis sont réglés pour lui, jamais pour ce
# que porte le joueur : mieux équipé, il gagne plus vite et encaisse mieux.
# Système éteint : rareté "", et les ennemis gardent leur vie et leurs coups d'avant.

## La rareté pour laquelle [param id] est réglé : la sienne, sinon celle de sa
## [param famille], sinon « defaut ». "" : pas de référence sur cette carte.
static func rarete_de_reference(id: String, famille := "") -> String:
	if not reference_active():
		return ""
	var table: Dictionary = _nombres()["equipement_de_reference"]
	return table.get(id, table.get(famille, table["defaut"]))


## Dégâts de son arme (les six sortes sont à égalité), sans arrondi. Avec les
## caractéristiques, tout son équipement y est compté, comme si l'arme faisait tout :
## facteur_du_niveau() et ce nombre donnent encore ses dégâts, critiques et hâte compris.
static func arme_de_reference(rarete: String, niveau: int) -> float:
	if Caracteristiques.actif():
		return (bilan_de_reference(rarete, niveau)["arme"] - facteur_du_niveau(niveau)) * reglage("budget_par_seconde")
	return int(Catalogue.obtenir_objet("epee")["degats"]) * _multiplicateur(rarete) \
		* Catalogue.facteur_de_niveau(niveau)


## Ce qu'il vaut (Caracteristiques.bilan) avec objets_de_reference(). Avec les
## caractéristiques.
static func bilan_de_reference(rarete: String, niveau: int, arme := "epee") -> Dictionary:
	var heros := Personnage.depuis_classe("Référence", Personnage.CLASSE_PAR_DEFAUT, niveau)
	return heros.caracteristiques.bilan(heros, objets_de_reference(rarete, niveau, arme).values())


## Ce qu'il porte, {emplacement: clé} : [param arme] et une pièce de cette rareté à chaque
## emplacement, toutes de la tendance de son arme. Les tests de durée portent la même chose.
static func objets_de_reference(rarete: String, niveau: int, arme := "epee") -> Dictionary:
	var portes := {}
	for emplacement in Catalogue.lister_emplacements():
		var id := arme
		if emplacement["accepte"] != "arme":
			id = Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["emplacement"] == emplacement["accepte"])[0]["id"]
		portes[emplacement["id"]] = Butin.cle(id, rarete, niveau, Caracteristiques.de_l_arme(arme))
	return portes


## Un coup de ce héros, de base [param base] : [param attaque] est dans capacites.json,
## {} pour le coup automatique. [param heros] donne le niveau. Critiques et hâte y sont
## comptés en moyenne : personne ne rate un examen par malchance.
static func coup_de_reference(heros: Personnage, base: int, rarete: String, attaque := {}, arme := "epee") -> int:
	var niveau := heros.obtenir_niveau()
	if not Caracteristiques.actif():
		return heros.degats_de(base, roundi(arme_de_reference(rarete, niveau)))
	var de_l_arme := Caracteristiques.de_l_attaque(attaque, arme) == Caracteristiques.de_l_arme(arme)
	return roundi(base * bilan_de_reference(rarete, niveau, arme)["arme" if de_l_arme else "sorts"])


## Part des dégâts que son armure arrête : une protection à chaque emplacement.
static func armure_de_reference(rarete: String) -> float:
	var reglages := Catalogue.reglages_butin()
	var total := 0.0
	for emplacement in Catalogue.lister_emplacements():
		var mieux := 0
		for objet in Catalogue.lister_objets():
			if objet["emplacement"] == emplacement["accepte"]:
				mieux = maxi(mieux, int(objet["armure"]))
		total += mieux * _multiplicateur(rarete)
	return minf(total * float(reglages["reduction_par_point_armure"]), float(reglages["reduction_armure_max"]))


static func _multiplicateur(rarete: String) -> float:
	return float(Catalogue.obtenir_rarete(rarete)["multiplicateur"])


## Part de la vie à envoyer pour qu'il en perde [param part] une fois son armure
## comptée. Un héros sans armure n'en perd jamais plus de « coup_max_sans_armure »,
## sauf si la part écrite dépasse déjà ce plafond. Sans rareté : la part écrite.
static func avant_armure(part: float, rarete: String) -> float:
	if rarete == "" or not active():
		return part
	return minf(part / (1.0 - armure_de_reference(rarete)), maxf(part, reglage("coup_max_sans_armure")))


# --- Les ennemis --------------------------------------------------------------

## Part de la vie du héros que retire un coup régulier.
static func part_reguliere(intervalle_s: float) -> float:
	return reglage("ennemi_part_par_seconde") * intervalle_s


## Part de la vie du héros que retire un coup annoncé par une zone au sol.
static func part_annoncee(annonce_s: float) -> float:
	return reglage("ennemi_part_par_seconde_d_annonce") * annonce_s * reglage("zone")


## Vie d'un ennemi qui doit tenir [param tient_s] secondes face au héros de
## référence du niveau [param niveau].
static func vie(tient_s: float, niveau: int, rarete: String) -> float:
	return tient_s * reglage("ennemi_budgets") \
		* (reglage("budget_par_seconde") * facteur_du_niveau(niveau) + arme_de_reference(rarete, niveau))


## La même, sur une carte sans héros de référence : [param facteur], ce que le
## niveau du héros ajoute à ses dégâts (Personnage.facteur_de_degats).
static func vie_sans_reference(tient_s: float, facteur: float) -> float:
	return tient_s * reglage("ennemi_vie_par_seconde") * facteur


# --- Le tableau, dans le terminal du jeu ---------------------------------------

static func declarer_la_commande() -> void:
	Commandes.ajouter("degats", "fixe chaque coup de ton attaque automatique, au même rythme : /degats 1000 ; normal : ta vraie force",
		func(mots: PackedStringArray) -> String: return AttaqueFixee.executer(Engine.get_main_loop(), mots))
	Commandes.ajouter("degats_tableau", "dégâts de chaque attaque (N : au niveau N, avec une arme commune à niveau)", _commande)


static func _commande(arguments: PackedStringArray) -> String:
	var heros: Personnage = Engine.get_main_loop().root.get_node("Joueur").personnage
	var niveau := heros.obtenir_niveau()
	var niveau_de_degats := heros.facteur_de_degats()
	var arme := heros.bonus_de_degats()
	if not arguments.is_empty():
		if not arguments[0].is_valid_int() or int(arguments[0]) < 1:
			return "Usage : /degats_tableau, /degats_tableau 30"
		niveau = mini(int(arguments[0]), Catalogue.niveau_max())
		niveau_de_degats = facteur_du_niveau(niveau)
		arme = arme_du_niveau(niveau)
	var lignes := PackedStringArray(["Niveau %d, arme +%d :" % [niveau, arme]])
	var ou := ForceDesSorts.colonne_de(heros.equipement.obtenir("arme"))
	for attaque in attaques(heros.equipement.obtenir("arme")):
		# Un sort est une part de l'attaque (force_des_sorts.gd) : même force, même caractéristique.
		var vraie: Dictionary = ForceDesSorts.appliquer(attaque, ForceDesSorts.attaque(ou), ou)
		var id := heros.caracteristique_de({} if ForceDesSorts.actif() else attaque)
		var compense := 1.0
		if arguments.is_empty():
			niveau_de_degats = heros.facteur_de_degats(id)
			compense = heros.compensation(id)
		var coup := roundi(int(vraie["degats"]) * facteur(niveau_de_degats, arme) * compense)
		lignes.append("%s : %d%s, %d par s (base %d, règle %d)%s" % [attaque["nom"], coup,
			" par cible" if en_zone(attaque) else "", roundi(coup / cycle(vraie)),
			vraie["degats"], roundi(attendu(attaque)), "" if dans_la_regle(attaque) else " HORS RÈGLE"])
	return "\n".join(lignes)


static func facteur_du_niveau(niveau: int) -> float:
	return 1.0 + float(Catalogue.obtenir_classe(Personnage.CLASSE_PAR_DEFAUT).get(
		"gain_degats_par_niveau", 0.0)) * (niveau - 1)


## Dégâts d'une arme commune de ce niveau.
static func arme_du_niveau(niveau: int) -> int:
	return roundi(arme_de_reference("commun", niveau))
