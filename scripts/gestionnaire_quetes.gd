## =============================================================================
## gestionnaire_quetes.gd — Modèle de données : toutes les quêtes du joueur
## =============================================================================
## Garde l'état de chaque quête (EtatQuete), rangé par identifiant. Propre
## au joueur : un PNJ n'a pas de "progression de quêtes" à lui (voir
## scripts/README_donnees.md pour l'extension PNJ).
##
## Les quêtes du jeu (objectif, récompense, textes) sont des données :
## scripts/bdd/data/quetes.json. Ajouter une quête « tuer N cibles » ne demande
## aucune ligne de code.
##
## Une quête passe par quatre situations (voir situation()) :
##   "a_donner"  pas encore acceptée
##   "en_cours"  acceptée, objectif pas atteint
##   "a_rendre"  objectif atteint, récompense pas encore prise
##   "terminee"  rendue
## Une quête "repetable" revient à "a_donner" dès qu'elle est rendue.
##
## Pas encore enregistré en autoload (c'est joueur.gd qui en possède un).
class_name GestionnaireQuetes
extends RefCounted

## Émis quand une quête est acceptée, avance, est rendue ou est rechargée.
signal change
## Émis à chaque récompense donnée. [param nombre] : fois rendue en tout.
signal quete_rendue(id_quete: String, nombre: int)

## String (id de la quête) -> EtatQuete
var _quetes: Dictionary = {}


## Crée et enregistre une nouvelle quête. Si une quête avec cet id existait
## déjà, elle est remplacée (utile pour relancer une quête de zéro en test).
func enregistrer_quete(id_quete: String, nombre_etapes: int = 1) -> EtatQuete:
	var quete := EtatQuete.new(id_quete, nombre_etapes)
	_quetes[id_quete] = quete
	return quete


## La quête demandée, ou null si elle n'a jamais été enregistrée.
func obtenir_quete(id_quete: String) -> EtatQuete:
	return _quetes.get(id_quete, null)


# --- Quêtes du catalogue ------------------------------------------------------

func situation(id_quete: String) -> String:
	var quete := obtenir_quete(id_quete)
	if quete == null or quete.statut == EtatQuete.Statut.NON_COMMENCEE:
		return "a_donner"
	if quete.statut == EtatQuete.Statut.EN_COURS:
		return "en_cours"
	return "terminee" if quete.recompense_donnee else "a_rendre"


## Ce qui est compté vers l'objectif de [param id_quete].
func progres(id_quete: String) -> int:
	var quete := obtenir_quete(id_quete)
	return 0 if quete == null else quete.etape_actuelle


## Combien de fois [param id_quete] a été rendue.
func nombre_rendues(id_quete: String) -> int:
	var quete := obtenir_quete(id_quete)
	return 0 if quete == null else quete.fois_rendue


## Le palier de réputation : une quête rendue en vaut un, jusqu'au dernier.
## Calculé à partir des fois rendues, sans compteur à part.
func reputation() -> int:
	return mini(total_rendues(), Catalogue.paliers_reputation().size() - 1)


## "Inconnu (1 / 10)"
func texte_reputation() -> String:
	var paliers := Catalogue.paliers_reputation()
	return "%s (%d / %d)" % [paliers[reputation()], reputation(), paliers.size() - 1]


## Vrai si la dernière quête rendue a fait monter la réputation.
func reputation_vient_de_monter() -> bool:
	var total := total_rendues()
	return total > 0 and total < Catalogue.paliers_reputation().size()


## Toutes quêtes confondues.
func total_rendues() -> int:
	var total := 0
	for id_quete in _quetes:
		total += _quetes[id_quete].fois_rendue
	return total


func accepter(id_quete: String) -> bool:
	if Catalogue.obtenir_quete(id_quete).is_empty() or situation(id_quete) != "a_donner":
		return false
	_suivre(id_quete).commencer()
	change.emit()
	return true


## À appeler à chaque mort, avec la famille de la victime ("squelette"). Seules
## les quêtes déjà acceptées comptent : les ennemis réapparaissent.
func noter_mort(famille: String) -> void:
	var avance := false
	for definition in Catalogue.lister_quetes():
		var objectif: Dictionary = definition["objectif"]
		if objectif["type"] == "tuer" and objectif["cible"] == famille \
				and situation(definition["id"]) == "en_cours":
			_suivre(definition["id"]).avancer_etape()
			avance = true
	if avance:
		change.emit()


## Rend la quête et donne sa récompense à [param personnage]. Renvoie false,
## sans rien donner, si elle n'est pas "a_rendre".
func rendre(id_quete: String, personnage: Personnage) -> bool:
	var definition := Catalogue.obtenir_quete(id_quete)
	var quete := obtenir_quete(id_quete)
	if definition.is_empty() or quete == null or not quete.donner_recompense():
		return false
	quete.fois_rendue += 1
	var nombre := quete.fois_rendue
	if definition["repetable"]:
		quete.recommencer()
	personnage.gagner_niveaux(definition["recompense"]["niveaux"])
	personnage.ajouter_experience(definition["recompense"]["experience"])
	quete_rendue.emit(id_quete, nombre)
	change.emit()
	return true


## La quête dont [param id_pnj] doit parler : d'abord une à rendre, puis une en
## cours (il n'en donne pas deux à la fois), puis une à donner, puis une terminée.
## "" s'il n'en a aucune.
func quete_du_donneur(id_pnj: String) -> String:
	for voulue in ["a_rendre", "en_cours", "a_donner", "terminee"]:
		for definition in Catalogue.lister_quetes():
			if definition["donneur"] == id_pnj and situation(definition["id"]) == voulue:
				return definition["id"]
	return ""


# L'avancement d'une quête du catalogue, créé au besoin.
func _suivre(id_quete: String) -> EtatQuete:
	var quantite: int = Catalogue.obtenir_quete(id_quete)["objectif"]["quantite"]
	var quete := obtenir_quete(id_quete)
	if quete == null:
		return enregistrer_quete(id_quete, quantite)
	quete.nombre_etapes = quantite
	return quete


# --- Sérialisation ------------------------------------------------------------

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
	change.emit()
