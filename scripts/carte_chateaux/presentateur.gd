extends "res://scripts/pnj_amical.gd"
## =============================================================================
## presentateur.gd — Celui à qui l'on parle devant un modèle, pour le noter
## =============================================================================
## Un habitant comme un autre (pnj_amical.tscn) : le clic droit, la portée et le nom au-dessus de la tête sont ceux
## du jeu. Il a la fiche du montreur de bêtes, avec un autre nom et un autre corps ; dialogue.gd prévient donc par
## « montreur_demande ». Dans une rangée de personnages, c'est le modèle lui-même qui parle : il n'a alors pas de
## corps à lui, seulement l'endroit où cliquer.

const MONTREUR := "pnj_montreur"

var place: Node3D         # place.gd
var corps := ""           # le modèle de l'habitant ; "" : le modèle de la place parle
var nom_affiche := ""


func _lire_la_fiche() -> Dictionary:
	var sienne := Catalogue.obtenir_pnj(MONTREUR).duplicate(true)
	sienne["nom"] = nom_affiche
	sienne["modele"] = corps
	return sienne


func _installer_modele() -> void:
	if corps != "":
		super()


func tourner_vers(position_visee: Vector3) -> void:
	if corps != "":
		super(position_visee)
