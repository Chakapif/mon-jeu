class_name PlateformeElement
extends Node3D
## =============================================================================
## plateforme_element.gd — La plateforme d'un élément : un miniboss, un autel
## =============================================================================
## Racine de scenes/boss_final/<module>/plateforme.tscn. Le combat final la crée,
## y pose les joueurs (repère « Arrivee »), appelle demarrer(), et attend :
##     miniboss_vaincu          le miniboss est mort, l'autel se découvre
##     autel_touche(element)    un joueur a cliqué l'autel
##     a_dire(phrase)           à écrire en grand (facultatif)
## Il la supprime ensuite. Un passage raté se refait donc toujours en entier, avec
## une plateforme neuve : rien à remettre à zéro.
##
## Un module hérite de cette classe et complète demarrer() et arreter(), en
## appelant d'abord super(...).

signal miniboss_vaincu
signal autel_touche(element: String)
## Une phrase à écrire en grand : ce que le joueur vient de rater, et quoi faire.
signal a_dire(phrase: String)

const ARRIVEE := "Arrivee"

## « air », « eau », « feu », « terre » ou « foudre ».
@export var element := ""

## Ceux qui se battent ici.
var joueurs: Array = []
## Les éléments posés dans le Néant : leurs esprits aident, leurs bonus marchent.
var acquis: Array = []
var en_cours := false
## Prêtes après demarrer() : celles du combat, ou à elle si on l'essaie seule.
var punitions: Punitions


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	joueurs = les_joueurs
	acquis = les_acquis
	punitions = Punitions.pour(self)
	punitions.acquis = acquis
	en_cours = true


## Plus rien n'attaque ni ne bouge.
func arreter() -> void:
	en_cours = false


## Les 3 minutes sont passées : l'esprit du lieu renvoie les joueurs dans le
## Néant. Le combat les déplace lui-même, tant de secondes plus tard : le temps, pour un
## module, de le montrer (il appelle alors super() lui-même, ou laisse le combat arrêter tout).
func renvoyer() -> float:
	arreter()
	return 0.0


## Où les joueurs arrivent, dans le monde.
func arrivee() -> Transform3D:
	var repere := find_child(ARRIVEE, true, false) as Node3D
	if repere == null:
		push_warning("%s : pas de repère « %s »" % [name, ARRIVEE])
		return global_transform
	return repere.global_transform
