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

## String (identifiant de l'objet) -> int (quantité, toujours strictement positive ;
## un objet à quantité 0 est retiré du dictionnaire, jamais laissé à 0).
var _objets: Dictionary = {}

## Émis quand le contenu du sac ou de la bourse change.
signal change

## La bourse, en cuivre (voir Butin.monnaie) : elle ne prend pas de case.
var pieces: int = 0


## Cases prises : les objets identiques partagent une case jusqu'à leur
## "pile_max" (20 pour les potions, 1 pour une arme).
func places_prises(contenu: Dictionary = _objets) -> int:
	var total := 0
	for cle_objet in contenu:
		var pile := maxi(int(Catalogue.obtenir_objet(cle_objet).get("pile_max", 1)), 1)
		total += ceili(float(contenu[cle_objet]) / pile)
	return total


func peut_recevoir(cle_objet: String, quantite: int = 1) -> bool:
	var apres := _objets.duplicate()
	apres[cle_objet] = int(apres.get(cle_objet, 0)) + quantite
	return places_prises(apres) <= int(Catalogue.reglages_butin().get("cases_sac", 0))


## Comme ajouter(), mais refuse si le sac n'a pas la place. C'est la porte
## d'entrée du butin et des achats ; ajouter() ne refuse jamais (rien ne se
## perd quand on déséquipe).
func ramasser(cle_objet: String, quantite: int = 1) -> bool:
	return peut_recevoir(cle_objet, quantite) and ajouter(cle_objet, quantite)


func gagner_pieces(montant: int) -> void:
	if montant > 0:
		pieces += montant
		change.emit()


## Renvoie false, sans rien retirer, si la bourse ne suffit pas.
func payer(montant: int) -> bool:
	if montant < 0 or montant > pieces:
		return false
	pieces -= montant
	change.emit()
	return true


## Ajoute [param quantite] exemplaires de [param id_objet]. Refuse (et ne change
## rien) si la quantité n'est pas strictement positive.
func ajouter(id_objet: String, quantite: int = 1) -> bool:
	if quantite <= 0:
		push_warning("inventaire.gd : quantité invalide pour ajouter '%s' (%d)" % [id_objet, quantite])
		return false
	_objets[id_objet] = compter(id_objet) + quantite
	change.emit()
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
	change.emit()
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
	change.emit()
