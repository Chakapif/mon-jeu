extends RefCounted
## =============================================================================
## classes_jouables.gd — Les classes que le joueur choisit
## =============================================================================
## Système « classes_jouables », réservé à la carte d'essai ; données dans
## bdd/data/classes_jouables.json. Il demande l'arbre de talents, qui tient la liste
## des sorts connus : une classe s'y comporte comme une tenue qu'on n'enlève pas.
##
## La classe choisie est dans Personnage.classe_jouee ("" : le héros d'avant). Elle
## reste d'une partie à l'autre (sauvegarde.gd, « compte »). Ne pas confondre avec
## classes.json, qui dit la vie et les gains de niveau : elle ne change pas.
##
## Code maison : Godot n'a pas de système de classes de personnage.

const SYSTEME := "classes_jouables"
const CHEMIN := "res://scripts/bdd/data/classes_jouables.json"
const Commandes := preload("res://scripts/commandes_terminal.gd")
## Pour /classe : le mot qui rend le héros d'avant.
const HEROS := "heros"

static var _toutes: Array = []


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) and Catalogue.systeme_actif("arbre_talents")


## Toutes les classes écrites, même système éteint (l'écran d'accueil).
static func toutes() -> Array:
	if _toutes.is_empty():
		_toutes = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["classes"]
	return _toutes


## La classe [param id] ; {} pour le héros d'avant, une classe inconnue, ou sur une
## carte sans ce système.
static func fiche(id: String) -> Dictionary:
	if id == "" or not actif():
		return {}
	for classe: Dictionary in toutes():
		if classe["id"] == id:
			return classe
	return {}


## Ce qui remplace la mana pour cette classe ; {} : la mana.
static func ressource(id: String) -> Dictionary:
	return fiche(id).get("ressource", {})


# --- /classe -------------------------------------------------------------------

static func declarer_la_commande() -> void:
	Commandes.ajouter("classe", "la classe jouée ; « nom » en change, « %s » rend le héros d'avant" % HEROS, _commande)


static func _commande(mots: PackedStringArray) -> String:
	var racine: Node = Engine.get_main_loop().root
	var personnage: Personnage = racine.get_node("Joueur").personnage
	var noms := toutes().map(func(classe: Dictionary) -> String: return classe["id"])
	if not actif():
		return "Pas de classes sur cette carte"
	if mots.is_empty():
		return "Classe : %s. Au choix : %s, %s" % [
			fiche(personnage.classe_jouee).get("nom", "héros d'avant"), HEROS, ", ".join(noms)]
	var voulue := mots[0].to_lower()
	if voulue != HEROS and not voulue in noms:
		return "Classe inconnue : %s. Au choix : %s, %s" % [mots[0], HEROS, ", ".join(noms)]
	personnage.jouer_la_classe("" if voulue == HEROS else voulue)
	racine.get_node("Sauvegarde").demander_sauvegarde()
	return "Classe : %s" % fiche(personnage.classe_jouee).get("nom", "héros d'avant")
