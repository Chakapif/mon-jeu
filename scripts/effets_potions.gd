extends RefCounted
## =============================================================================
## effets_potions.gd — Ce que les potions bues changent, pour un temps
## =============================================================================
## Un Personnage en a un ("effets"). Ce que fait une potion est dans objets.json,
## champ "effet" :
##   "duree_s"        combien de secondes
##   "nom"            un mot ou deux, sous l'icône à l'écran
##   "vitesse"        multiplie la vitesse de course (1.3 : +30 %)
##   "degats"         multiplie les dégâts donnés
##   "degats_recus"   multiplie les dégâts reçus (0.7 : -30 %)
##   "pv_part_par_s"  part de la vie maximum rendue chaque seconde
## Système « une_potion_a_la_fois » : en boire une autre remplace celle en cours.
## Éteint, des potions différentes agissent ensemble. La même ne se reboit qu'une
## fois son effet fini. Les potions qui rendent leur vie ou leur mana d'un coup ne
## comptent pas : elles ont leur propre attente. Rien n'est montré ici : voir
## barre_effets.gd.

const SYSTEME_UNE_SEULE := "une_potion_a_la_fois"

signal commence(id: String)
## [param reste] : secondes perdues. 0 si l'effet est allé au bout, plus si la
## mort ou une autre potion l'a arrêté.
signal fini(id: String, reste: float)

var _restant := {}  # id de la potion -> secondes, dans l'ordre où elles ont été bues


static func effet(id: String) -> Dictionary:
	return Catalogue.obtenir_objet(id).get("effet", {})


static func duree(id: String) -> float:
	return float(effet(id).get("duree_s", 0.0))


## La règle, pour les info-bulles ; "" si plusieurs potions agissent ensemble.
static func regle() -> String:
	return "Un seul effet à la fois : il remplace celui en cours" \
		if Catalogue.systeme_actif(SYSTEME_UNE_SEULE) else ""


## Renvoie les potions que celle-ci remplace.
func commencer(id: String) -> Array:
	var remplacees := en_cours().filter(func(autre: String) -> bool: return autre != id) \
		if Catalogue.systeme_actif(SYSTEME_UNE_SEULE) else []
	for autre: String in remplacees:
		_arreter(autre)
	_restant[id] = duree(id)
	commence.emit(id)
	return remplacees


func en_cours() -> Array:
	return _restant.keys()


func restant(id: String) -> float:
	return _restant.get(id, 0.0)


## Par combien multiplier "vitesse", "degats" ou "degats_recus". 1 sans potion.
func facteur(champ: String) -> float:
	var produit := 1.0
	for id: String in _restant:
		produit *= float(effet(id).get(champ, 1.0))
	return produit


## Fait passer [param delta] secondes. Renvoie la part de la vie maximum à rendre :
## elle vient en une fois à chaque seconde, pas à chaque image.
func avancer(delta: float) -> float:
	var part := 0.0
	for id: String in _restant.keys():
		var avant := duree(id) - restant(id)
		var apres := minf(avant + delta, duree(id))
		part += (floorf(apres + 0.001) - floorf(avant + 0.001)) * float(effet(id).get("pv_part_par_s", 0.0))
		_restant[id] = duree(id) - apres
		if apres >= duree(id):
			_restant.erase(id)
			fini.emit(id, 0.0)
	return part


## Tout s'arrête (mort, autre partie).
func vider() -> void:
	for id: String in _restant.keys():
		_arreter(id)


func _arreter(id: String) -> void:
	var reste := restant(id)
	_restant.erase(id)
	fini.emit(id, reste)


## Une ligne par effet, pour l'info-bulle : « Vitesse +30 % ».
static func lignes(id: String) -> Array:
	var textes: Array = []
	for champ in [["vitesse", "Vitesse"], ["degats", "Dégâts"], ["degats_recus", "Dégâts reçus"]]:
		if effet(id).has(champ[0]):
			textes.append("%s %+d %%" % [champ[1], roundi((float(effet(id)[champ[0]]) - 1.0) * 100.0)])
	if effet(id).has("pv_part_par_s"):
		textes.append("Vie +%d %% par seconde" % roundi(float(effet(id)["pv_part_par_s"]) * 100.0))
	return textes
