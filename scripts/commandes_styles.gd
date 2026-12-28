extends Node
## Commandes du terminal pour essayer les styles sans jouer des heures :
## /style guerrier | elfe | mage | rien, et /ulti (jauge pleine). Créé par main.gd
## avec le système « styles ».

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const AUTRES_NOMS := {"chevalier": "guerrier", "magicien": "mage"}

var _combat: Node

@onready var _joueur: Node = get_node("/root/Joueur")


func _init(combat: Node) -> void:
	name = "CommandesStyles"
	_combat = combat


func _ready() -> void:
	Commandes.ajouter("style", "enfiler un style : guerrier, elfe, mage ou rien (ajoute une rareté : /style elfe legendaire)", style)
	Commandes.ajouter("ulti", "remplir la jauge de coup ultime", ulti)


func style(arguments: PackedStringArray) -> String:
	var voulu := arguments[0].to_lower() if not arguments.is_empty() else ""
	voulu = AUTRES_NOMS.get(voulu, voulu)
	var reglages := Styles.reglages()
	if voulu == "rien":
		for emplacement in ["torse", "casque"]:
			_joueur.desequiper(emplacement)
		return "Tenue retirée."
	if not reglages["arme_du_style"].has(voulu):
		return "Usage : /style guerrier, /style elfe, /style mage ou /style rien"
	var rarete := arguments[1].to_lower() if arguments.size() > 1 else Butin.RARETE_COMMUNE
	if Catalogue.obtenir_rarete(rarete).is_empty():
		return "Rareté inconnue : commun, peu_commun, rare, epique ou legendaire"
	var tenue: String = reglages["tenues"].find_key(voulu)
	for piece in [["torse", tenue], ["casque", reglages["tete_du_style"][voulu]], ["arme", reglages["arme_du_style"][voulu]],
			["bouclier", reglages["accessoire_du_style"][voulu]]]:
		var cle := Butin.creer_objet(_joueur, piece[1], rarete)
		if not _joueur.inventaire.possede(cle) and _joueur.personnage.equipement.obtenir(piece[0]) != cle:
			_joueur.inventaire.ajouter(cle)
			JournalObjets.noter({cle: 1}, "commande d'essai /style")
		_joueur.equiper(piece[0], cle)
	return "Te voilà %s. /ulti remplit la jauge." % str(reglages["noms"][voulu]).to_lower()


func ulti(_arguments: PackedStringArray) -> String:
	if Styles.style_de(_joueur.personnage.equipement) == "":
		return "Il te faut une tenue : /style guerrier, elfe ou mage"
	_combat.pouvoirs.remplir_la_jauge()
	return "Jauge pleine : touche 6."
