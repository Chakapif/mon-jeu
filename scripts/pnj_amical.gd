extends "res://scripts/pnj.gd"
## =========================================================================
## pnj_amical.gd — PNJ à qui l'on parle
## =========================================================================
## scenes/pnj_amical.tscn. Comme tout PNJ, il est décrit par son entrée de
## pnjs.json ("attitude": "amical") et la scène ne donne que "id_pnj". Ses
## quêtes sont celles de quetes.json dont il est le "donneur". Un nouveau PNJ
## ne demande donc que des données et une instance de la scène.
##
## Il reste sur place, n'a pas de subir_degats() (invulnérable) et n'est pas
## dans le groupe "ennemis" (les attaques ne le visent pas). Le dialogue
## (dialogue.gd) et les cartes le trouvent par le groupe "pnj_amicaux".

const MARQUES := {"a_donner": "!", "a_rendre": "?", "": ""}

@onready var marque: Label3D = $Marque


func _ready() -> void:
	add_to_group("pnj_amicaux")
	super()
	if donnees["attitude"] != "amical":
		push_warning("pnj_amical.gd : '%s' n'est pas amical dans le catalogue" % id_pnj)
	_quetes().change.connect(_actualiser_marque)
	_actualiser_marque()


## "a_donner", "a_rendre" ou "" : ce que ce PNJ attend du joueur.
func etat_quete() -> String:
	var id_quete: String = _quetes().quete_du_donneur(id_pnj)
	if id_quete == "":
		return ""
	var situation: String = _quetes().situation(id_quete)
	return situation if situation in ["a_donner", "a_rendre"] else ""


## Les cartes lui donnent son propre repère.
func est_marchand() -> bool:
	return donnees.get("marchand", false)


func tourner_vers(position_visee: Vector3) -> void:
	var direction := position_visee - global_position
	modele_racine.global_rotation.y = atan2(direction.x, direction.z) + decalage_orientation


func _actualiser_marque() -> void:
	marque.text = MARQUES[etat_quete()]


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _quetes() -> GestionnaireQuetes:
	return get_node("/root/Joueur").quetes
