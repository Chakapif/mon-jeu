extends Node
## Commandes du terminal pour essayer les styles sans jouer des heures :
## /style guerrier | elfe | mage | rien, /niveau 10, /carte armure orange et /ulti (jauge
## pleine). Créé par main.gd avec le système « styles ».

const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const COULEURS := {"blanc": "commun", "vert": "peu_commun", "bleu": "rare", "violet": "epique", "orange": "legendaire"}
const AUTRES_NOMS := {"chevalier": "guerrier", "magicien": "mage"}
const AUTRES_RARETES := {"epic": "epique", "épic": "epique", "épique": "epique", "légendaire": "legendaire"}

var _combat: Node

@onready var _joueur: Node = get_node("/root/Joueur")


func _init(combat: Node) -> void:
	name = "CommandesStyles"
	_combat = combat


func _ready() -> void:
	Commandes.ajouter("style", "enfiler un style : guerrier, elfe, mage ou rien (ajoute une couleur : /style elfe violet)", style)
	Commandes.ajouter("niveau", "changer de niveau et revoir l'arrivée des sorts : /niveau 10", niveau)
	Commandes.ajouter("carte", "recevoir une carte, d'une couleur ou en blanc : /carte armure orange", carte)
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
		return Commandes.refuser("Usage : /style guerrier, /style elfe, /style mage ou /style rien")
	var rarete := arguments[1].to_lower() if arguments.size() > 1 else Butin.RARETE_COMMUNE
	rarete = COULEURS.get(rarete, AUTRES_RARETES.get(rarete, rarete))
	if not Catalogue.lister_raretes().any(func(r: Dictionary) -> bool: return r["id"] == rarete):
		return Commandes.refuser("Couleur inconnue : blanc, vert, bleu, violet ou orange")
	_joueur.assaut.essai = true  # pas de record avec un équipement offert
	var tenue: String = reglages["tenues"].find_key(voulu)
	for piece in [["torse", tenue], ["casque", reglages["tete_du_style"][voulu]], ["arme", reglages["arme_du_style"][voulu]],
			["bouclier", reglages["accessoire_du_style"][voulu]]]:
		var cle := Butin.creer_objet(_joueur, piece[1], rarete)
		if not _joueur.inventaire.possede(cle) and _joueur.personnage.equipement.obtenir(piece[0]) != cle:
			_joueur.inventaire.ajouter(cle)
			JournalObjets.noter({cle: 1}, "commande d'essai /style")
		_joueur.equiper(piece[0], cle)
	return "Te voilà %s. /ulti remplit la jauge." % str(reglages["noms"][voulu]).to_lower()


func niveau(arguments: PackedStringArray) -> String:
	var voulu := arguments[0].to_int() if arguments.size() == 1 and arguments[0].is_valid_int() else 0
	if voulu < 1 or voulu > Catalogue.niveau_max():
		return Commandes.refuser("Usage : /niveau suivi d'un nombre de 1 à %d" % Catalogue.niveau_max())
	var personnage: Personnage = _joueur.personnage
	personnage.perdre_les_niveaux()
	_joueur.oublier_les_sorts_vus()
	_joueur.ameliorations.oublier_les_choix()
	personnage.gagner_niveaux(voulu - 1)
	_joueur.assaut.essai = true
	return "Te voilà au niveau %d." % voulu


func carte(arguments: PackedStringArray) -> String:
	var definition := Catalogue.obtenir_amelioration(arguments[0].to_lower()) if not arguments.is_empty() else {}
	var couleur := arguments[1].to_lower() if arguments.size() > 1 else "blanc"
	if definition.is_empty() or not COULEURS.has(couleur):
		return Commandes.refuser("Usage : /carte puis un nom, et une couleur si tu veux (blanc, vert, bleu, violet, orange). Les noms : %s" % \
			", ".join(PackedStringArray(Catalogue.lister_ameliorations().map(func(a: Dictionary) -> String: return a["id"]))))
	if not _joueur.ameliorations.donner(definition["id"], COULEURS[couleur]):
		return Commandes.refuser("%s : tu l'as déjà au plus haut." % definition["nom"])
	_joueur.assaut.essai = true
	return "%s. %s" % [definition["nom"], Ameliorations.texte_effet(Ameliorations.a_la_rarete(definition, COULEURS[couleur]))]


func ulti(_arguments: PackedStringArray) -> String:
	var palier := Styles.niveau_du_sort(Styles.ultime_de(_joueur.personnage.equipement))
	if _joueur.personnage.obtenir_niveau() < palier:
		return Commandes.refuser("Ton coup ultime arrive au niveau %d : /niveau %d" % [palier, palier])
	_joueur.assaut.essai = true
	_combat.pouvoirs.remplir_la_jauge()
	return "Jauge pleine : touche %s." % NomsDeTouches.des_actions(["sort_6"])
