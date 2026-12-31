## =============================================================================
## inventaire.gd — Modèle de données : sac d'objets (identifiant + quantité)
## =============================================================================
## Un inventaire ne connaît que des identifiants d'objets (ex. "obj_0001") et
## des quantités (int). Le nom, le poids, l'icône... se demandent à
## Catalogue.obtenir_objet(id). Il ne sait rien afficher
## et ne connaît aucune scène : une future quête peut lui demander « as-tu 3
## champignons ? » via possede() sans jamais toucher au dictionnaire interne.
##
## Générique : utilisé par le joueur (via joueur.gd) comme sac à objets, et
## réutilisable plus tard comme « butin » d'un PNJ si besoin.
##
## LES CASES : à côté des quantités, qui font toujours foi, il retient quelle
## pile est dans quelle case (cases()). Le joueur les range (deplacer()) ou les
## envoie dans un autre inventaire (envoyer()) : le coffre personnel est un
## Inventaire lui aussi (coffre_personnel.gd). Sans le système « ranger_sac »,
## le sac reste rangé tout seul, sans trou.
##
## Pas encore enregistré en autoload (c'est joueur.gd qui en possède un, cf.
## scripts/README_donnees.md). Utilisable directement : `Inventaire.new()`.
class_name Inventaire
extends RefCounted

## String (identifiant de l'objet) -> int (quantité, toujours strictement positive ;
## un objet à quantité 0 est retiré du dictionnaire, jamais laissé à 0).
var _objets: Dictionary = {}

## La pile de chaque case : {"cle", "quantite"}, {} pour une case vide. À lire
## par cases(), qui la remet d'accord avec _objets. Une pile n'est jamais
## modifiée sur place, toujours remplacée.
var _cases: Array[Dictionary] = []
## Réglage qui donne le nombre de cases d'un coffre ; "" pour le sac du joueur.
var _reglage_cases := ""
## Les cases d'un sac acheté (sacs.gd), 0 : celui de départ. Gardé à la mort, avec le compte.
var cases_achetees := 0

## Bien au-delà de ce qu'un sac peut contenir. Plus que ça dans une sauvegarde : elle est
## abîmée, sauvegarde.gd ramène la quantité à cette borne et garde le fichier d'origine.
const QUANTITE_MAX := 1000000
## Un milliard de dagues feraient un milliard de cases, et plus de mémoire. À partir
## d'ici, tout ce qui reste d'un objet va dans une seule case : rien ne se perd.
const CASES_MAX := 1000

## Un objet de ce type (objets.json) reste dans le sac du joueur.
const TYPE_QUETE := "quete"

## Émis quand le contenu du sac ou de la bourse change.
signal change

## La bourse, en cuivre (voir Butin.monnaie) : elle ne prend pas de case.
var pieces: int = 0

## Les objets que le joueur ne veut pas vendre : des clés (butin.gd). Le numéro d'un
## objet (exemplaires.gd) n'y est pas, donc deux objets de même clé sont protégés
## ensemble, même portés ou au coffre. À lire par est_protege() ; écrit avec la partie
## (joueur.gd).
var proteges: Array = []


## Sans argument, le sac du joueur. [param reglage_cases] : le nom du réglage
## (reglages.json) qui donne le nombre de cases d'un coffre.
func _init(reglage_cases := "") -> void:
	_reglage_cases = reglage_cases


func nombre_de_cases() -> int:
	if _reglage_cases != "":
		return int(Catalogue.reglage(_reglage_cases))
	var depart := int(Catalogue.reglages_butin().get("cases_sac", 0))
	return maxi(cases_achetees, depart) if cases_achetees > 0 and Catalogue.systeme_actif("sacs_a_vendre") else depart


## Vrai si les objets gardent la place que le joueur leur donne.
func se_range() -> bool:
	return _reglage_cases != "" or Catalogue.systeme_actif("ranger_sac")


## Une pile par case, dans l'ordre : {"cle", "quantite"}, {} pour un trou. Les
## cases vides de la fin n'y sont pas.
func cases() -> Array[Dictionary]:
	_accorder()
	return _cases.duplicate()


## Cases prises. Avec [param contenu] (clé -> quantité), celles qu'il lui
## faudrait : les objets identiques partagent une case jusqu'à leur "pile_max"
## (20 pour les potions, 1 pour une arme).
func places_prises(contenu = null) -> int:
	var piles := cases() if contenu == null else _grouper(contenu)
	return piles.filter(func(pile: Dictionary) -> bool: return not pile.is_empty()).size()


## Combien d'exemplaires peuvent encore entrer. Aucun dans un sac qui déborde
## (objet rendu de force), même sur une pile entamée.
func place_pour(cle_objet: String) -> int:
	_accorder()
	if _cases.size() > nombre_de_cases():
		return 0
	var place := 0
	for rang in nombre_de_cases():
		place += _place_dans(rang, cle_objet)
	return place


func peut_recevoir(cle_objet: String, quantite: int = 1) -> bool:
	return place_pour(cle_objet) >= quantite


## Comme ajouter(), mais refuse si le sac n'a pas la place. C'est la porte
## d'entrée du butin et des achats ; ajouter() ne refuse jamais (rien ne se
## perd quand on déséquipe).
func ramasser(cle_objet: String, quantite: int = 1) -> bool:
	return peut_recevoir(cle_objet, quantite) and ajouter(cle_objet, quantite)


func gagner_pieces(montant: int) -> void:
	if montant > 0:
		pieces += montant
		change.emit()


## Renvoie false, sans rien retirer, si la bourse ne suffit pas.
func payer(montant: int) -> bool:
	if montant < 0 or montant > pieces:
		return false
	pieces -= montant
	change.emit()
	return true


## Ajoute [param quantite] exemplaires de [param id_objet]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive.
func ajouter(id_objet: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour ajouter '%s' (%d)" % [id_objet, quantite])
		return false
	_objets[id_objet] = compter(id_objet) + quantite
	change.emit()
	return true


## Retire [param quantite] exemplaires de [param id_objet]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive, ou s'il n'y en a pas
## assez en stock.
func retirer(id_objet: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour retirer '%s' (%d)" % [id_objet, quantite])
		return false

	var quantite_actuelle := compter(id_objet)
	if quantite_actuelle < quantite:
		return false

	var quantite_restante := quantite_actuelle - quantite
	if quantite_restante > 0:
		_objets[id_objet] = quantite_restante
	else:
		_objets.erase(id_objet)
	change.emit()
	return true


## Retire d'un coup plusieurs piles (la forme de cases()), avec un seul signal.
## Refuse (et ne change rien) s'il en manque.
func retirer_piles(piles: Array) -> bool:
	var reste := _objets.duplicate()
	for pile: Dictionary in piles:
		reste[pile["cle"]] = int(reste.get(pile["cle"], 0)) - int(pile["quantite"])
		if reste[pile["cle"]] < 0:
			return false
	for cle in reste.keys():
		if reste[cle] == 0:
			reste.erase(cle)
	_objets = reste
	change.emit()
	return true


## Toujours faux sur une carte sans le système "tout_vendre" : rien n'y enlèverait
## la protection.
func est_protege(cle_objet: String) -> bool:
	return cle_objet in proteges and Catalogue.systeme_actif("tout_vendre")


## Protège [param cle_objet] de la vente, ou ne le protège plus.
func proteger(cle_objet: String, oui := true) -> void:
	proteges.erase(cle_objet)
	if oui:
		proteges.append(cle_objet)
	change.emit()


## Nombre d'exemplaires de [param id_objet] actuellement en stock (0 si absent).
func compter(id_objet: String) -> int:
	return _objets.get(id_objet, 0)


## Vrai si on a au moins [param quantite] exemplaires de [param id_objet].
## C'est la question qu'une quête doit poser (« as-tu 3 champignons ? »)
## sans jamais regarder directement le dictionnaire interne.
func possede(id_objet: String, quantite: int = 1) -> bool:
	return compter(id_objet) >= quantite


## Vide complètement l'inventaire.
func vider() -> void:
	_objets.clear()
	_cases.clear()


## Copie du contenu, prête à être sérialisée (ex. par sauvegarde.gd).
func vers_dictionnaire() -> Dictionary:
	return _objets.duplicate()


## Remplace le contenu actuel par celui lu dans [param donnees] (ex. relu
## depuis une sauvegarde). Ignore silencieusement les entrées invalides
## plutôt que de planter sur un fichier corrompu. Le même contenu garde ses
## places, un autre est rangé à neuf.
func charger_dictionnaire(donnees: Dictionary) -> void:
	var avant := _objets
	_objets = {}
	for id_objet in donnees:
		var quantite := int(donnees[id_objet])
		if quantite > 0:
			_objets[id_objet] = quantite
	if _objets != avant:
		_cases.clear()
	change.emit()


## Remet les objets aux places lues dans une sauvegarde (la forme de cases()).
## Les quantités déjà chargées font foi : une place fausse ne crée ni ne perd rien.
func ranger_comme(places: Array) -> void:
	_cases = _lire_cases(places)
	change.emit()


## Remplace tout le contenu par ces cases (la forme de cases()). Renvoie false si
## une case abîmée a été ignorée.
func charger_cases(places: Array) -> bool:
	_cases = _lire_cases(places)
	_recompter()
	change.emit()
	return range(places.size()).all(func(rang: int) -> bool:
		return not _case(rang).is_empty() or (places[rang] is Dictionary and places[rang].is_empty()))


## --- Ranger ---------------------------------------------------------------
## Les deux inventaires sont à jour avant que l'un d'eux ne prévienne : aucun
## abonné, sauvegarde comprise, ne voit un objet en double ou absent.

## Déplace la pile de la case [param de] vers la case [param vers_case] de
## [param autre] (ce sac ou un autre) : la pose si elle est vide, complète la pile
## du même objet, sinon échange. Renvoie "" ou la raison du refus.
func deplacer(de: int, autre: Inventaire, vers_case: int) -> String:
	_accorder()
	autre._accorder()
	var prise := _case(de)
	if prise.is_empty() or (autre == self and vers_case == de) \
			or vers_case < 0 or vers_case >= maxi(autre.nombre_de_cases(), autre._cases.size()):
		return ""
	var cle: String = prise["cle"]
	var posee := autre._case(vers_case)
	if autre != self:
		var refus := autre._refus(cle)
		if refus == "" and not posee.is_empty():
			refus = _refus(posee["cle"])
		if refus != "":
			return refus
	var place := autre._place_dans(vers_case, cle)
	if autre != self and posee.is_empty() and prise["quantite"] > place:
		# Une pile du coffre à onglets (99) vers le sac (20) : ce qui tient part, le reste reste.
		_mettre(de, _pile(cle, prise["quantite"] - place))
		autre._mettre(vers_case, _pile(cle, place))
	elif posee.is_empty() or place == 0:
		if autre != self and not posee.is_empty() and (prise["quantite"] > autre.pile_max(cle)
				or posee["quantite"] > pile_max(posee["cle"])):
			return "Pile trop grande pour un échange : pose-la sur une case vide."
		_mettre(de, posee)
		autre._mettre(vers_case, prise)
	else:
		var nombre := mini(place, prise["quantite"])
		_mettre(de, _pile(cle, prise["quantite"] - nombre))
		autre._mettre(vers_case, _pile(cle, posee["quantite"] + nombre))
	_apres_rangement(autre)
	return ""


## Envoie la pile de la case [param de] dans [param autre], là où il y a de la
## place. Ce qui ne rentre pas reste ici. Renvoie "" ou ce qui l'a empêché.
func envoyer(de: int, autre: Inventaire) -> String:
	_accorder()
	var prise := _case(de)
	if prise.is_empty() or autre == self:
		return ""
	var cle: String = prise["cle"]
	var refus := autre._refus(cle)
	if refus != "":
		return refus
	var nombre := mini(autre.place_pour(cle), prise["quantite"])
	if nombre > 0:
		_mettre(de, _pile(cle, prise["quantite"] - nombre))
		autre._verser(cle, nombre)
		_apres_rangement(autre)
	if nombre < prise["quantite"]:
		return "Plus de place dans le coffre." if autre._reglage_cases != "" else "Ton sac est plein."
	return ""


## Ce qui dépasse du sac (une partie faite avec plus de cases) part dans [param autre].
## Ce qui n'y entre pas reste ici : rien ne se perd. Renvoie {clé: quantité}.
func envoyer_le_surplus(autre: Inventaire) -> Dictionary:
	var partis := {}
	for rang in range(cases().size() - 1, nombre_de_cases() - 1, -1):
		var cle: String = _case(rang).get("cle", "")
		if cle == "":
			continue
		var avant := autre.compter(cle)
		envoyer(rang, autre)
		if autre.compter(cle) > avant:
			partis[cle] = int(partis.get(cle, 0)) + autre.compter(cle) - avant
	return partis


## Vide cette case-là, toute sa pile avec (retirer() choisit les plus petites).
func vider_case(rang: int) -> void:
	_accorder()
	if not _case(rang).is_empty():
		_mettre(rang, {})
		_apres_rangement(self)


func _apres_rangement(autre: Inventaire) -> void:
	var touches: Array[Inventaire] = [self]
	if autre != self:
		touches.append(autre)
	for inventaire in touches:
		inventaire._resserrer()
		inventaire._recompter()
	for inventaire in touches:
		inventaire.change.emit()


# Ce qui n'a pas le droit d'entrer ici, venant d'un autre inventaire.
func _refus(cle: String) -> String:
	var objet := Catalogue.obtenir_objet(cle)
	if objet.is_empty():
		# Le sac perdrait à la relecture un objet absent du catalogue.
		return "Objet inconnu : il reste où il est."
	if _reglage_cases != "" and objet.get("type", "") == TYPE_QUETE:
		return "Un objet de quête reste dans ton sac."
	return ""


## --- Les cases ------------------------------------------------------------

func _case(rang: int) -> Dictionary:
	return _cases[rang] if rang >= 0 and rang < _cases.size() else {}


func _mettre(rang: int, pile: Dictionary) -> void:
	while _cases.size() <= rang:
		_cases.append({})
	_cases[rang] = pile


static func _pile(cle: String, quantite: int) -> Dictionary:
	return {"cle": cle, "quantite": quantite} if quantite > 0 else {}


# Un objet absent du catalogue tient dans une seule case.
static func _pile_max(cle: String) -> int:
	var objet := Catalogue.obtenir_objet(cle)
	return 1 << 30 if objet.is_empty() else maxi(int(objet.get("pile_max", 1)), 1)


## Combien d'exemplaires de cet objet tiennent dans une case d'ici. Au coffre à onglets
## (système « coffre_onglets »), ce qui s'empile va jusqu'à « coffre_pile_max ».
func pile_max(cle: String) -> int:
	var pile := _pile_max(cle)
	if _reglage_cases != "" and pile > 1 and not Catalogue.obtenir_objet(cle).is_empty() \
			and Catalogue.systeme_actif("coffre_onglets"):
		return maxi(int(Catalogue.reglage("coffre_pile_max")), 1)
	return pile


# Ce que la case peut encore prendre de cet objet.
func _place_dans(rang: int, cle: String) -> int:
	var pile := _case(rang)
	if pile.is_empty():
		return pile_max(cle)
	return maxi(pile_max(cle) - pile["quantite"], 0) if pile["cle"] == cle else 0


# Remet les cases d'accord avec les quantités (ajouter, retirer, chargement).
func _accorder() -> void:
	if not se_range():
		_cases = _grouper(_objets)
		return
	var ranges := _totaux()
	for cle in ranges:
		_oter(cle, ranges[cle] - compter(cle))
	for cle in _objets:
		_verser(cle, _objets[cle] - int(ranges.get(cle, 0)))
	_resserrer()


# Les plus petites piles d'abord : les cases se libèrent plus vite.
func _oter(cle: String, quantite: int) -> void:
	while quantite > 0:
		var choisie := -1
		for rang in _cases.size():
			if _case(rang).get("cle", "") == cle \
					and (choisie < 0 or _cases[rang]["quantite"] <= _cases[choisie]["quantite"]):
				choisie = rang
		var nombre := mini(quantite, _cases[choisie]["quantite"])
		_cases[choisie] = _pile(cle, _cases[choisie]["quantite"] - nombre)
		quantite -= nombre


# Sur les piles déjà commencées, puis dans les cases libres, puis au-delà du sac,
# jusqu'à CASES_MAX : rien ne se perd.
func _verser(cle: String, quantite: int) -> void:
	for vide in [false, true]:
		for rang in nombre_de_cases() if quantite > 0 else 0:
			var nombre := mini(quantite, _place_dans(rang, cle))
			if nombre > 0 and _case(rang).is_empty() == vide:
				_mettre(rang, _pile(cle, int(_case(rang).get("quantite", 0)) + nombre))
				quantite -= nombre
	while quantite > 0 and _cases.size() < CASES_MAX:
		var nombre := mini(quantite, pile_max(cle))
		_mettre(maxi(_cases.size(), nombre_de_cases()), _pile(cle, nombre))
		quantite -= nombre
	if quantite > 0:
		var rang := _cases.rfind_custom(func(pile: Dictionary) -> bool: return pile.get("cle") == cle)
		if rang < 0:
			rang = _cases.size()
		_mettre(rang, _pile(cle, int(_case(rang).get("quantite", 0)) + quantite))


# Ce qui dépasse du sac prend une case libérée.
func _resserrer() -> void:
	while _cases.size() > nombre_de_cases():
		var surplus: Dictionary = _cases.back()
		if not surplus.is_empty():
			var libre := _cases.find({})
			if libre < 0:
				break
			_cases[libre] = surplus
		_cases.pop_back()
	while not _cases.is_empty() and _cases.back().is_empty():
		_cases.pop_back()


func _totaux() -> Dictionary:
	var totaux := {}
	for pile in _cases:
		if not pile.is_empty():
			totaux[pile["cle"]] = int(totaux.get(pile["cle"], 0)) + pile["quantite"]
	return totaux


func _recompter() -> void:
	_objets = _totaux()


# Les objets identiques à la suite, sans trou.
static func _grouper(contenu: Dictionary) -> Array[Dictionary]:
	var piles: Array[Dictionary] = []
	for cle in contenu:
		var reste: int = contenu[cle]
		while reste > 0:
			var nombre := mini(reste, _pile_max(cle)) if piles.size() < CASES_MAX else reste
			piles.append(_pile(cle, nombre))
			reste -= nombre
	return piles


# Une case abîmée devient vide.
static func _lire_cases(places: Array) -> Array[Dictionary]:
	var lues: Array[Dictionary] = []
	for place in places:
		var cle = place.get("cle") if place is Dictionary else null
		var quantite = place.get("quantite") if place is Dictionary else null
		var bonne: bool = cle is String and cle != "" and (quantite is float or quantite is int) \
			and quantite >= 1 and quantite <= 1 << 30
		lues.append(_pile(cle, int(quantite)) if bonne else {})
	return lues
