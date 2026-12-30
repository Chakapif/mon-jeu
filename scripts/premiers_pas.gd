extends "res://scripts/liste_a_tester.gd"
## =============================================================================
## premiers_pas.gd — L'onglet « Premiers pas » : jouer pour la première fois
## =============================================================================
## Une liste comme l'autre (liste_a_tester.gd), à côté d'elle : elle a ses lignes à elle
## (data/premiers_pas.json, par carte), son fichier d'état, et se coche même quand l'autre
## onglet est montré. Les touches d'une ligne sont celles du joueur, relues chaque seconde :
## un sort déplacé dans la barre change le texte. La porte de l'assistant ne la voit pas.
## Ce que le journal ne disait pas encore est écrit par premiers_pas_gestes.gd.

const Gestes := preload("res://scripts/premiers_pas_gestes.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const LIGNES := "res://scripts/bdd/data/premiers_pas.json"


func _ready() -> void:
	super()
	name = "PremiersPas"
	remove_from_group("liste_a_tester")
	if not tout_fait():
		add_child(Gestes.new())


## Ses lignes pour [param carte], [] s'il n'y en a pas.
static func lignes_de(carte: String) -> Array:
	if livree == "":  # un test sans liste livrée
		return []
	var lue: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIGNES))
	return lue["listes"].get(carte, []) if lue is Dictionary else []


func tout_fait() -> bool:
	return lignes.all(func(ligne: Dictionary) -> bool: return est_cochee(ligne["id"]))


func _lire_les_fiches() -> void:
	pass  # ses lignes n'en nomment aucune : l'autre onglet les a déjà lues


func _lignes_livrees() -> Array:
	return lignes_de(_carte)


func _quelle_sorte() -> String:
	return PREMIERS_PAS


func _lire_le_fichier() -> void:
	pass  # la liste personnelle est dans l'autre onglet


func _lire_la_source() -> String:
	var barre: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	return "\n".join(_livrees.map(func(ligne: Dictionary) -> String:
		return JSON.stringify(ligne.merged({"texte": NomsDeTouches.dans(ligne["texte"], barre)}, true), "", false)))
