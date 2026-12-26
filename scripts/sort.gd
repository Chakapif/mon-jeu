## =============================================================================
## sort.gd — Modèle de données : un sort (identifiant, nom, coût, recharge)
## =============================================================================
## Dans le jeu on parle aussi de « capacité » : un coup d'épée est un Sort
## de type physique. "Sort" est seulement le nom historique de la classe.
##
## Décrit UN sort connu par un personnage. Ne sait pas se lancer tout seul :
## ça viendra avec le système de combat (étape 2.5). Pour l'instant, c'est
## juste assez de champs pour exister dans une barre et dans une sauvegarde.
##
## Générique (joueur ou PNJ) : réutilisable tel quel.
class_name Sort
extends RefCounted

## Physique ou magique. Aucune magie n'existe encore : le champ servira à
## brancher plus tard les résistances et les bonus d'équipement.
const TYPE_PHYSIQUE := "physique"
const TYPE_MAGIQUE := "magique"

var id: String             ## identifiant unique (ex. "boule_de_feu")
var nom: String             ## nom affiché (ex. "Boule de feu")
var cout_mana: int          ## mana consommée à chaque lancer
var delai_recharge: float   ## secondes à attendre avant de relancer ce sort
var type: String            ## TYPE_PHYSIQUE ou TYPE_MAGIQUE


func _init(id_sort: String, nom_sort: String, cout_mana_sort: int, delai_recharge_sort: float, type_sort: String = TYPE_PHYSIQUE) -> void:
	id = id_sort
	nom = nom_sort
	cout_mana = cout_mana_sort
	delai_recharge = delai_recharge_sort
	type = TYPE_MAGIQUE if type_sort == TYPE_MAGIQUE else TYPE_PHYSIQUE


func vers_dictionnaire() -> Dictionary:
	return {
		"id": id,
		"nom": nom,
		"cout_mana": cout_mana,
		"delai_recharge": delai_recharge,
		"type": type,
	}


## Reconstruit un Sort à partir d'un dictionnaire (ex. relu depuis une
## sauvegarde). Les champs manquants prennent une valeur par défaut sûre.
static func depuis_dictionnaire(donnees: Dictionary) -> Sort:
	return Sort.new(
		String(donnees.get("id", "")),
		String(donnees.get("nom", "")),
		int(donnees.get("cout_mana", 0)),
		float(donnees.get("delai_recharge", 0.0)),
		String(donnees.get("type", TYPE_PHYSIQUE))
	)
