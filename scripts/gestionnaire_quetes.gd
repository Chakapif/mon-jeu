## =============================================================================
## gestionnaire_quetes.gd — Modèle de données : toutes les quêtes du joueur
## =============================================================================
## Garde l'état de chaque quête (EtatQuete), rangé par identifiant. Propre
## au joueur : un PNJ n'a pas de "progression de quêtes" à lui (voir
## scripts/README_donnees.md pour l'extension PNJ).
##
## Pas encore enregistré en autoload (c'est joueur.gd qui en possède un).
class_name GestionnaireQuetes
extends RefCounted

## Émis quand une quête est ajoutée ou avance.
signal contenu_change

## String (id de la quête) -> EtatQuete
var _quetes: Dictionary = {}


## Crée et enregistre une nouvelle quête. Si une quête avec cet id existait
## déjà, elle est remplacée (utile pour relancer une quête de zéro en test).
func enregistrer_quete(id_quete: String, nombre_etapes: int = 1) -> EtatQuete:
	var quete := EtatQuete.new(id_quete, nombre_etapes)
	_quetes[id_quete] = quete
	quete.contenu_change.connect(contenu_change.emit)
	contenu_change.emit()
	return quete


## La quête demandée, ou null si elle n'a jamais été enregistrée.
func obtenir_quete(id_quete: String) -> EtatQuete:
	return _quetes.get(id_quete, null)


func vers_dictionnaire() -> Dictionary:
	var resultat: Dictionary = {}
	for id_quete in _quetes:
		resultat[id_quete] = _quetes[id_quete].vers_dictionnaire()
	return resultat


## Remplace le contenu actuel par celui lu dans [param donnees]. Ignore les
## entrées invalides plutôt que de planter sur un fichier corrompu.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_quetes.clear()
	for id_quete in donnees:
		var brut = donnees[id_quete]
		if typeof(brut) == TYPE_DICTIONARY:
			_quetes[id_quete] = EtatQuete.depuis_dictionnaire(brut)
			_quetes[id_quete].contenu_change.connect(contenu_change.emit)
	contenu_change.emit()
