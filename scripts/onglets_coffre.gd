extends RefCounted
## =============================================================================
## onglets_coffre.gd — Le coffre personnel en quatre onglets de 25 cases
## =============================================================================
## Système « coffre_onglets » (carte d'essai). Le coffre reste un seul Inventaire de
## 100 cases (sauvegarde.gd) : la case n est dans l'onglet n / 25. Le fichier ne change
## donc pas de forme, et une version d'avant le relit sans rien perdre.
## Les noms des onglets sont dans Sauvegarde.compte["onglets_coffre"] : ils survivent
## à la mort avec le coffre. Leur présence dit aussi que le coffre est déjà rangé en
## onglets ; sans eux, à la première ouverture, remettre_en_onglets() fait remonter ce
## qui est au-delà de la 25e case dans les trous du premier onglet.
## Réglages : « coffre_onglets », « coffre_pile_max », « coffre_nom_onglet_max »
## (data/reglages.json). La fenêtre : fenetre_coffre.gd.

const CLE := "onglets_coffre"


static func actif() -> bool:
	return Catalogue.systeme_actif("coffre_onglets")


static func nombre() -> int:
	return maxi(int(Catalogue.reglage("coffre_onglets")), 1)


## Cases par onglet : 25 pour 100 cases et quatre onglets.
static func cases_par_onglet(coffre: Inventaire) -> int:
	return ceili(float(coffre.nombre_de_cases()) / nombre())


static func longueur_max() -> int:
	return maxi(int(Catalogue.reglage("coffre_nom_onglet_max")), 1)


static func nom_de_depart(onglet: int) -> String:
	return "Onglet %d" % (onglet + 1)


## Les noms lus dans [param compte] ; un nom absent ou abîmé reprend celui de départ.
static func noms(compte: Dictionary) -> Array[String]:
	var lus = compte.get(CLE, {}).get("noms", []) if compte.get(CLE) is Dictionary else []
	var resultat: Array[String] = []
	for onglet in nombre():
		var nom = lus[onglet] if lus is Array and onglet < lus.size() else null
		resultat.append(nettoyer(nom, onglet))
	return resultat


## Vingt lettres au plus, sans retour à la ligne ; vide, celui de départ.
static func nettoyer(nom, onglet: int) -> String:
	if not nom is String:
		return nom_de_depart(onglet)
	var propre := ""
	for lettre in nom:
		if lettre.unicode_at(0) >= 32 and lettre.unicode_at(0) != 127:
			propre += lettre
	propre = propre.strip_edges().left(longueur_max())
	return propre if propre != "" else nom_de_depart(onglet)


## Renvoie le nom gardé.
static func renommer(compte: Dictionary, onglet: int, nom: String) -> String:
	var tous := noms(compte)
	tous[onglet] = nettoyer(nom, onglet)
	compte[CLE] = {"noms": tous}
	return tous[onglet]


## Vrai si le coffre vient d'être rangé en onglets (une partie d'avant). Ce qui est dans
## les 25 premières cases y reste, à sa place. Le reste, dans l'ordre, prend le premier
## trou avant lui : d'abord dans le premier onglet, puis dans le deuxième... Un coffre
## plein ou sans trou ne bouge pas. Rien ne se crée ni ne se perd : seules les places
## changent (Inventaire.ranger_comme).
static func remettre_en_onglets(compte: Dictionary, coffre: Inventaire) -> bool:
	if compte.get(CLE) is Dictionary:
		return false
	var places := coffre.cases()
	var premier := cases_par_onglet(coffre)
	for rang in range(premier, places.size()):
		if places[rang].is_empty():
			continue
		var trou := places.find({})
		if trou >= 0 and trou < rang:
			places[trou] = places[rang]
			places[rang] = {}
	compte[CLE] = {"noms": noms(compte)}
	if places == coffre.cases():
		return true
	while not places.is_empty() and places.back().is_empty():
		places.pop_back()
	coffre.ranger_comme(places)
	return true


## Combien de cases sont prises dans [param onglet].
static func prises(coffre: Inventaire, onglet: int) -> int:
	var places := coffre.cases()
	var debut := onglet * cases_par_onglet(coffre)
	var compte := 0
	for rang in range(debut, mini(debut + cases_par_onglet(coffre), places.size())):
		compte += int(not places[rang].is_empty())
	return compte


## Envoie la pile de la case [param rang] de [param depuis] dans [param onglet] du coffre :
## sur les piles du même objet, puis dans les cases vides. Avec [param ailleurs], ce qui
## n'y tient pas va dans le reste du coffre. Ce qui ne tient nulle part reste où il est.
## Renvoie "" ou la raison ; [param nom] : celui de l'onglet, pour la dire.
static func envoyer(depuis: Inventaire, rang: int, coffre: Inventaire, onglet: int, ailleurs: bool,
		nom := "") -> String:
	var taille := cases_par_onglet(coffre)
	var debut := onglet * taille
	if depuis == coffre and rang >= debut and rang < debut + taille:
		return ""  # déjà dans cet onglet
	for vide in [false, true]:
		for vers in range(debut, debut + taille):
			var pile := _pile(depuis, rang)
			if pile.is_empty():
				return ""
			var la := _pile(coffre, vers)
			var bonne: bool = la.is_empty() if vide else \
				(la.get("cle") == pile["cle"] and int(la["quantite"]) < coffre.pile_max(pile["cle"]))
			if bonne:
				var refus := depuis.deplacer(rang, coffre, vers)
				if refus != "":
					return refus
	if _pile(depuis, rang).is_empty():
		return ""
	if ailleurs and depuis != coffre:
		return depuis.envoyer(rang, coffre)
	return "L'onglet « %s » est plein." % (nom if nom != "" else nom_de_depart(onglet))


## Range [param onglet] : les objets identiques s'empilent, puis tout se suit, par
## emplacement d'équipement (dans l'ordre du profil), puis du plus rare au plus courant,
## puis par nom. Les autres onglets ne bougent pas. Renvoie vrai si quelque chose a bougé.
static func ranger(coffre: Inventaire, onglet: int) -> bool:
	var places := coffre.cases()
	var taille := cases_par_onglet(coffre)
	var debut := onglet * taille
	while places.size() < debut + taille:
		places.append({})
	var piles := {}  # clé -> quantités de ses piles, dans l'ordre
	for rang in range(debut, debut + taille):
		if not places[rang].is_empty():
			var cle: String = places[rang]["cle"]
			if not piles.has(cle):
				piles[cle] = []
			piles[cle].append(int(places[rang]["quantite"]))
	var cles := piles.keys()
	cles.sort_custom(func(a: String, b: String) -> bool: return _ordre(a) < _ordre(b))
	var rangees: Array[Dictionary] = []
	for cle: String in cles:
		var total := 0
		for quantite: int in piles[cle]:
			total += quantite
		var maxi_pile := coffre.pile_max(cle)
		# Une pile d'avant plus haute que la borne reste entière : rien ne déborde de l'onglet.
		if ceili(float(total) / maxi_pile) > piles[cle].size():
			for quantite: int in piles[cle]:
				rangees.append({"cle": cle, "quantite": quantite})
			continue
		while total > 0:
			rangees.append({"cle": cle, "quantite": mini(total, maxi_pile)})
			total -= maxi_pile
	for rang in taille:
		places[debut + rang] = rangees[rang] if rang < rangees.size() else {}
	while not places.is_empty() and places.back().is_empty():
		places.pop_back()
	if places == coffre.cases():
		return false
	coffre.ranger_comme(places)
	return true


static func _pile(inventaire: Inventaire, rang: int) -> Dictionary:
	var places := inventaire.cases()
	return places[rang] if rang >= 0 and rang < places.size() else {}


# [emplacement, rareté (la plus rare d'abord), nom, clé] : de quoi trier.
static func _ordre(cle: String) -> Array:
	var objet := Catalogue.obtenir_objet(cle)
	var emplacement := 1000
	var emplacements := Catalogue.lister_emplacements()
	for i in emplacements.size():
		if String(objet.get("emplacement", "")) != "" and emplacements[i].get("accepte") == objet.get("emplacement"):
			emplacement = i
			break
	var raretes := Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var rarete: int = raretes.find(String(objet.get("rarete", "")))
	if rarete < 0:
		rarete = raretes.size() if Catalogue.rarete_a_part(String(objet.get("rarete", ""))) else -1
	return [emplacement, -rarete, String(objet.get("nom", cle)), cle]
