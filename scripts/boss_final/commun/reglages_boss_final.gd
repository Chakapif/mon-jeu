class_name ReglagesBossFinal
extends RefCounted
## =============================================================================
## reglages_boss_final.gd — Les nombres du boss final, un fichier par module
## =============================================================================
##     ReglagesBossFinal.lire("air")               -> tout air.json
##     ReglagesBossFinal.lire("commun")["examen"]  -> une partie
## Fichiers : scripts/bdd/data/boss_final/<module>.json, lus une seule fois.

const DOSSIER := "res://scripts/bdd/data/boss_final/"
const SYSTEME := "boss_final"
## Les cinq éléments, dans l'ordre des passages. Un esprit porte le nom de son
## élément : l'Esprit du vent est « air ».
const ELEMENTS := ["air", "eau", "feu", "terre", "foudre"]

## Les deux sortes d'adversaires, pour l'équipement de référence.
const MINIBOSS := "miniboss"
const SORCIER := "sorcier"
const REGLE_DEGATS := "res://scripts/bdd/data/regle_degats.json"

static var _lus := {}


static func lire(module: String) -> Dictionary:
	if not _lus.has(module):
		var lu = JSON.parse_string(FileAccess.get_file_as_string(DOSSIER + module + ".json"))
		if typeof(lu) != TYPE_DICTIONARY:
			push_error("boss_final : réglages illisibles « %s.json »" % module)
			lu = {}
		_lus[module] = lu
	return _lus[module]


## La rareté de l'équipement qu'on attend du héros contre [param adversaire] : la
## référence commune à tout le jeu si elle est là, sinon celle de commun.json. Le
## seul endroit qui la lit.
static func rarete(adversaire: String) -> String:
	if not _lus.has(REGLE_DEGATS):
		var lu = JSON.parse_string(FileAccess.get_file_as_string(REGLE_DEGATS)) if FileAccess.file_exists(REGLE_DEGATS) else null
		_lus[REGLE_DEGATS] = lu.get("equipement_de_reference", {}) if lu is Dictionary else {}
	return _lus[REGLE_DEGATS].get(adversaire, lire("commun")["reference"][adversaire])


## Oublie ce qui a été lu (tests).
static func recharger() -> void:
	_lus = {}
