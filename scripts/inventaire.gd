## =============================================================================
## inventaire.gd — Modèle de données : sac d'objets (nom + quantité)
## =============================================================================
## Un inventaire ne connaît que des noms d'objets (String) et des quantités
## (int). Il ne sait rien afficher et ne connaît aucune scène : une future
## quête peut lui demander « as-tu 3 champignons ? » via possede() sans
## jamais toucher au dictionnaire interne.
##
## Générique : utilisé par le joueur (via joueur.gd) comme sac à objets, et
## réutilisable plus tard comme « butin » d'un PNJ si besoin.
##
## Pas encore enregistré en autoload (c'est joueur.gd qui en possède un, cf.
## scripts/README_donnees.md). Utilisable directement : `Inventaire.new()`.
class_name Inventaire
extends RefCounted

## String (nom de l'objet) -> int (quantité, toujours strictement positive ;
## un objet à quantité 0 est retiré du dictionnaire, jamais laissé à 0).
var _objets: Dictionary = {}


## Ajoute [param quantite] exemplaires de [param nom]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive.
func ajouter(nom: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour ajouter '%s' (%d)" % [nom, quantite])
		return false
	_objets[nom] = compter(nom) + quantite
	return true


## Retire [param quantite] exemplaires de [param nom]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive, ou s'il n'y en a pas
## assez en stock.
func retirer(nom: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour retirer '%s' (%d)" % [nom, quantite])
		return false

	var quantite_actuelle := compter(nom)
	if quantite_actuelle < quantite:
		return false

	var quantite_restante := quantite_actuelle - quantite
	if quantite_restante > 0:
		_objets[nom] = quantite_restante
	else:
		_objets.erase(nom)
	return true


## Nombre d'exemplaires de [param nom] actuellement en stock (0 si absent).
func compter(nom: String) -> int:
	return _objets.get(nom, 0)


## Vrai si on a au moins [param quantite] exemplaires de [param nom].
## C'est la question qu'une quête doit poser (« as-tu 3 champignons ? »)
## sans jamais regarder directement le dictionnaire interne.
func possede(nom: String, quantite: int = 1) -> bool:
	return compter(nom) >= quantite


## Vide complètement l'inventaire.
func vider() -> void:
	_objets.clear()


## Copie du contenu, prête à être sérialisée (ex. par sauvegarde.gd).
func vers_dictionnaire() -> Dictionary:
	return _objets.duplicate()


## Remplace le contenu actuel par celui lu dans [param donnees] (ex. relu
## depuis une sauvegarde). Ignore silencieusement les entrées invalides
## plutôt que de planter sur un fichier corrompu.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_objets.clear()
	for nom in donnees:
		var quantite := int(donnees[nom])
		if quantite > 0:
			_objets[nom] = quantite
