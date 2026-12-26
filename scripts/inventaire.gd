## =============================================================================
## inventaire.gd — Modèle de données : sac d'objets (identifiant + quantité)
## =============================================================================
## Un inventaire ne connaît que des identifiants d'objets (ex. "obj_0001") et
## des quantités (int). Le nom, le poids, l'icône... se demandent à
## Catalogue.obtenir_objet(id). Il ne sait rien afficher
## et ne connaît aucune scène : une future quête peut lui demander « as-tu 3
## champignons ? » via possede() sans jamais toucher au dictionnaire interne.
##
## Générique : utilisé par le joueur (via joueur.gd) comme sac à objets, et
## réutilisable plus tard comme « butin » d'un PNJ si besoin.
##
## Pas encore enregistré en autoload (c'est joueur.gd qui en possède un, cf.
## scripts/README_donnees.md). Utilisable directement : `Inventaire.new()`.
class_name Inventaire
extends RefCounted

## Émis quand le contenu change.
signal contenu_change

## String (identifiant de l'objet) -> int (quantité, toujours strictement positive ;
## un objet à quantité 0 est retiré du dictionnaire, jamais laissé à 0).
var _objets: Dictionary = {}


## Ajoute [param quantite] exemplaires de [param id_objet]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive.
func ajouter(id_objet: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour ajouter '%s' (%d)" % [id_objet, quantite])
		return false
	_objets[id_objet] = compter(id_objet) + quantite
	contenu_change.emit()
	return true


## Retire [param quantite] exemplaires de [param id_objet]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive, ou s'il n'y en a pas
## assez en stock.
func retirer(id_objet: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour retirer '%s' (%d)" % [id_objet, quantite])
		return false

	var quantite_actuelle := compter(id_objet)
	if quantite_actuelle < quantite:
		return false

	var quantite_restante := quantite_actuelle - quantite
	if quantite_restante > 0:
		_objets[id_objet] = quantite_restante
	else:
		_objets.erase(id_objet)
	contenu_change.emit()
	return true


## Nombre d'exemplaires de [param id_objet] actuellement en stock (0 si absent).
func compter(id_objet: String) -> int:
	return _objets.get(id_objet, 0)


## Vrai si on a au moins [param quantite] exemplaires de [param id_objet].
## C'est la question qu'une quête doit poser (« as-tu 3 champignons ? »)
## sans jamais regarder directement le dictionnaire interne.
func possede(id_objet: String, quantite: int = 1) -> bool:
	return compter(id_objet) >= quantite


## Vide complètement l'inventaire.
func vider() -> void:
	_objets.clear()
	contenu_change.emit()


## Copie du contenu, prête à être sérialisée (ex. par sauvegarde.gd).
func vers_dictionnaire() -> Dictionary:
	return _objets.duplicate()


## Remplace le contenu actuel par celui lu dans [param donnees] (ex. relu
## depuis une sauvegarde). Ignore silencieusement les entrées invalides
## plutôt que de planter sur un fichier corrompu.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_objets.clear()
	for id_objet in donnees:
		var quantite := int(donnees[id_objet])
		if quantite > 0:
			_objets[id_objet] = quantite
	contenu_change.emit()
