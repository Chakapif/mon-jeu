extends RefCounted
## =============================================================================
## regle_ultimes.gd — Ce que vaut un coup ultime de l'arbre : tant de secondes d'attaques normales
## =============================================================================
## Au total, sur une cible : « secondes » d'attaques normales de l'arme en main, données
## pendant la durée du sort. Attaques normales : le coup automatique et les sorts de base de
## cette arme, avec le niveau, l'équipement, la hâte et les talents du moment. Aucun nombre
## fixe : mieux armé, le coup ultime suit. Les critiques se tirent à part, des deux côtés.
## Chaque autre ennemi en prend « autres », et tous ensemble pas plus de « autres_au_plus ».
## Nombres : « ultimes », dans data/regle_degats.json.

const CHEMIN := "res://scripts/bdd/data/regle_degats.json"
const EFFETS := ["geant", "pluie_fleches", "pluie_meteores"]
const AUTOMATIQUE := {true: ["tir_auto", "auto_attaque_degats_distance", "auto_attaque_intervalle_distance_s"],
	false: ["frappe_auto", "auto_attaque_degats", "auto_attaque_intervalle_s"]}

static var _nombres := {}


# Lus ici : regle_degats.gd se sert de ce fichier, il ne peut pas s'en servir en retour.
static func nombres() -> Dictionary:
	if _nombres.is_empty():
		_nombres = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["ultimes"]
	return _nombres


## Vrai pour un coup ultime de l'arbre de talents. Ceux de Jeanzantest ont leur propre règle.
static func concerne(capacite: Dictionary) -> bool:
	return capacite.get("systeme", "") == "arbre_talents" and capacite.get("effet", "") in EFFETS


## Dégâts d'un coup ultime sur la cible principale, pour ce héros, maintenant.
static func total(combat: Node) -> float:
	return combat.get_node("/root/Joueur").suivre_l_attaque(float(nombres()["secondes"]) * par_seconde(combat))


## Dégâts par seconde de ses attaques normales sur une cible, sans critique.
static func par_seconde(combat: Node) -> float:
	var joueur: Node = combat.get_node("/root/Joueur")
	var heros: Personnage = joueur.personnage
	var arme: String = heros.equipement.obtenir("arme")
	var somme := 0.0
	# Les sorts de base de l'arme comptent même s'il ne les a pas encore pris dans l'arbre :
	# sans eux, un mage sans boule de feu lancerait une pluie de météores sans dégâts.
	for fiche: Dictionary in _sorts(arme):
		var a_lui: Dictionary = heros.presser(joueur.talents.capacite(fiche))
		somme += heros.degats_portes(int(a_lui["degats"]), combat.bonus_degats, heros.caracteristique_de(a_lui)) / _cycle(a_lui)
	var auto := _automatique(arme)
	if not auto.is_empty():
		var geste: String = auto[0]
		var base: float = joueur.talents.valeur(geste + ".degats", Catalogue.reglage(auto[1]))
		var rythme: Dictionary = heros.presser({"delai_recharge": joueur.talents.valeur(geste + ".intervalle", Catalogue.reglage(auto[2]))})
		somme += heros.degats_portes(roundi(base), combat.bonus_degats, heros.caracteristique_de({})) / float(rythme["delai_recharge"])
	return somme


## La part de ce total que prend un ennemi autre que la cible principale, s'ils sont [param combien].
static func part_d_un_autre(combien: int) -> float:
	return minf(float(nombres()["autres"]), float(nombres()["autres_au_plus"]) / maxi(combien, 1))


## Les dégâts de base d'un coup de [param capacite] (capacites.json), pour l'arme « reference » du
## sort, sans talent ni équipement. 0 : il ne frappe pas lui-même.
static func base_de_reference(capacite: Dictionary) -> float:
	var arme: String = nombres()["reference"].get(capacite["effet"], "")
	if arme == "" or not capacite.has("par_ennemi"):
		return 0.0
	var somme := 0.0
	for fiche: Dictionary in _sorts(arme):
		somme += int(fiche["degats"]) / _cycle(fiche)
	var auto := _automatique(arme)
	if not auto.is_empty():
		somme += Catalogue.reglage(auto[1]) / Catalogue.reglage(auto[2])
	return float(nombres()["secondes"]) * somme / int(capacite["par_ennemi"])


static func _sorts(arme: String) -> Array:
	var id: String = Catalogue.obtenir_objet(arme).get("id", "")
	var siens: Array = nombres()["attaques"].get(id, nombres()["attaques"]["defaut"])
	return siens.map(func(sort: String) -> Dictionary: return Catalogue.capacite_selon_arme(sort, arme))


static func _cycle(fiche: Dictionary) -> float:
	return maxf(float(fiche.get("delai_recharge", 0.0)), float(fiche.get("duree_action", 0.0))) + float(fiche.get("incantation_s", 0.0))


# [geste, dégâts, intervalle] du coup automatique de cette arme ; vide si on ne s'en sert pas.
static func _automatique(arme: String) -> Array:
	var fiche := Catalogue.obtenir_objet(arme)
	if fiche.get("id", "") in nombres()["sans_automatique"]:
		return []
	return AUTOMATIQUE[fiche.get("combat", "") == "distance"]
