extends Node
## =============================================================================
## commande_epreuve.gd — /epreuve : essayer un coin sans jouer les vagues d'avant
## =============================================================================
## Posée par epreuves.gd, donc absente des autres cartes. Elle marque la partie comme un
## essai : pas de record.

const Assaut := preload("res://scripts/assaut.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const NOM := "epreuve"
const FERME := "Aucun coin ouvert : /epreuve 1 d'abord."
const USAGE := "Usage : /epreuve 1 (de 1 à %d : ouvrir ce coin), /epreuve alerte (plus qu'une seconde avant la vague), /epreuve depart (la vague part, et le gardien avec elle)"

var _epreuves: Node3D
var _assaut: Assaut


func _init(epreuves: Node3D, assaut: Assaut) -> void:
	name = "CommandeEpreuve"
	_epreuves = epreuves
	_assaut = assaut


func _ready() -> void:
	Commandes.ajouter(NOM, "ouvrir un coin gardé (N : le coin N, alerte : la vague part dans une seconde, depart : tout de suite, avec le gardien)", executer)


# Les commandes passent d'une carte à l'autre : ailleurs, celle-ci n'existe pas.
func _exit_tree() -> void:
	Commandes.oublier(NOM)


func executer(arguments: PackedStringArray) -> String:
	var mot := arguments[0].to_lower() if not arguments.is_empty() else ""
	if mot == "alerte":
		return _sauter_a_l_alerte()
	if mot == "depart":
		return _faire_partir()
	if not mot.is_valid_int() or not _epreuves.forcer(int(mot)):
		return USAGE % _epreuves.reglages()["coins"].size()
	_assaut.essai = true
	var coin: Dictionary = _epreuves.coin(int(mot))
	return "Coin %s ouvert : %s, %s" % [mot, coin["nom"], coin["ou"]]


func _sauter_a_l_alerte() -> String:
	if not _epreuves.ouverte():
		return FERME
	if _epreuves.temps_restant() <= 1.0:
		return "L'alerte a déjà sonné pour ce coin."
	_assaut.essai = true
	_assaut.epreuve["temps_s"] = float(_epreuves.reglages()["alerte_s"]) - 1.0
	return "La vague part dans une seconde."


func _faire_partir() -> String:
	if not _epreuves.ouverte():
		return FERME
	var vague_partie: bool = _epreuves.get_parent().en_cours()
	if vague_partie and not _epreuves.garde_son_coin():
		return "La vague est déjà partie, et le gardien n'est plus dans son coin."
	_assaut.essai = true
	if not vague_partie:
		_epreuves.sonner()
	if not _epreuves.garde_son_coin():
		return "La vague %d part." % _assaut.prochaine
	_epreuves.presser_le_depart()
	return "La vague %d part, et %s avec elle." % [_assaut.prochaine, _epreuves.coin(_assaut.epreuve["rang"])["qui"]]
