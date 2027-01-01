extends Node3D
## =============================================================================
## parler_au_roi.gd — Clic droit sur le vieux roi, assis sur son trône : on lui parle
## =============================================================================
## Enfant d'Osric (scenes/osric/osric.tscn), posé au niveau du sol, à ses pieds : son nom et son
## signe se placent comme ceux des autres gens. Ce qu'attend dialogue.gd d'un « pnj_amicaux » :
## id_pnj, tourner_vers(), une « ZoneClic ». Ce qu'il répond vient de l'histoire (personnages.json,
## « osric », et l'étape qui l'attend) ; sans elle (Jeanzantest), personne à qui parler.

const PnjAmical := preload("res://scripts/pnj_amical.gd")
const Signes := preload("res://scripts/signes/signes.gd")

@export var id_pnj := "pnj_vieux_roi"

var donnees: Dictionary

@onready var marque: Label3D = $Marque


func _ready() -> void:
	if not Catalogue.systeme_actif("histoire"):
		queue_free()
		return
	donnees = Catalogue.obtenir_pnj(id_pnj)
	add_to_group("pnj_amicaux")
	_actualiser_marque()


## Il ne quitte pas la porte des yeux.
func tourner_vers(_position_visee: Vector3) -> void:
	pass


## Il ne vend rien : les cartes et les marchands le demandent à chacun (pnj_amical.gd).
func est_marchand() -> bool:
	return false


## « a_rendre » quand l'étape en cours l'attend, "" sinon.
func etat_quete() -> String:
	var ecran := get_node_or_null("/root/Histoire/EcranHistoire")
	return ecran.signe_de_quete(id_pnj) if ecran != null else ""


# Appelé à chaque changement d'étape (ecran_histoire.gd).
func _actualiser_marque() -> void:
	var voulue: String = PnjAmical.MARQUES[etat_quete()]
	if voulue == marque.text:
		return
	marque.text = voulue
	if voulue != "":
		Signes.habiller(marque, "quete_a_donner" if voulue == "!" else "quete_a_rendre")
	elif marque.has_node(Signes.NOM):
		marque.get_node(Signes.NOM).queue_free()
