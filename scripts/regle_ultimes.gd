extends RefCounted
## =============================================================================
## regle_ultimes.gd — Ce que vaut un coup ultime de l'arbre, et comment il se partage
## =============================================================================
## Un coup (une flèche, un météore) vaut un pourcentage de l'attaque automatique, comme
## tous les sorts : data/force_des_sorts.json (système « sorts_en_pourcentage »). La cible
## principale en prend « par_ennemi » coups entiers. Chaque autre ennemi en prend « autres »,
## et tous ensemble pas plus de « autres_au_plus » : « ultimes », dans data/regle_degats.json.

const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const CHEMIN := "res://scripts/bdd/data/regle_degats.json"
const EFFETS := ["geant", "pluie_fleches", "pluie_meteores"]

static var _nombres := {}


# Lus ici : regle_degats.gd se sert de ce fichier, il ne peut pas s'en servir en retour.
static func nombres() -> Dictionary:
	if _nombres.is_empty():
		_nombres = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["ultimes"]
	return _nombres


## Vrai pour un coup ultime de l'arbre de talents. Ceux de Jeanzantest ont leur propre règle.
static func concerne(capacite: Dictionary) -> bool:
	return capacite.get("systeme", "") == "arbre_talents" and capacite.get("effet", "") in EFFETS


## Combien de coups prend un même ennemi. Un talent qui allonge le tir en ajoute.
static func coups(capacite: Dictionary) -> int:
	if capacite.has("salve_s"):
		return roundi(float(capacite["duree"]) / float(capacite["salve_s"]))
	return int(capacite.get("par_ennemi", 1))


## La part d'un coup que prend un ennemi autre que la cible principale, s'ils sont [param combien].
static func part_d_un_autre(combien: int) -> float:
	return minf(float(nombres()["autres"]), float(nombres()["autres_au_plus"]) / maxi(combien, 1))


## La base d'un coup de [param capacite] (capacites.json), d'après son pourcentage dans la
## colonne « reference » de son effet, au niveau 1 et sans arme. 0 : il ne frappe pas lui-même
## (le Géant multiplie les autres coups).
static func base(capacite: Dictionary) -> float:
	var ou: String = nombres()["reference"].get(capacite.get("effet", ""), "")
	if ou == "":
		return 0.0
	return ForceDesSorts.pour_cent(capacite["id"], ou) * ForceDesSorts.attaque(ou) / 100.0
