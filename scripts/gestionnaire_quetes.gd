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

const Butin := preload("res://scripts/butin.gd")
## Ce que chaque quête de l'histoire donne de réputation, et comment elles sont rangées ici
## (deroulement.gd, PREFIXE).
const REPUTATION_DE_L_HISTOIRE := "res://scripts/bdd/data/essai/histoire/reputation.json"
const QUETE_DE_L_HISTOIRE := "histoire_"

static var _donnee_par_l_histoire := {}

## Émis quand une quête est acceptée, refusée, avance, est rendue ou rechargée.
signal change
## Émis à chaque récompense donnée. [param nombre] : fois rendue en tout.
signal quete_rendue(id_quete: String, nombre: int)
## Une quête de l'histoire vient de faire monter la réputation (histoire.gd).
signal reputation_montee
## Un ennemi vient de tomber, compté ou non dans une quête.
signal ennemi_tue(famille: String)

## String (id de la quête) -> EtatQuete
var _quetes: Dictionary = {}
## Ce que dit le donneur à la place des textes de la quête : id -> phrase.
var textes_en_plus := {}
## Ceux qui ne donnent plus leurs quêtes (id_pnj -> true) : l'histoire parle à leur place
## (histoire.gd, « taire_ses_quetes » dans personnages.json). Pas écrit dans la partie.
var donneurs_muets := {}
## Ceux que l'histoire fait venir jusqu'au héros (id_pnj -> true), muets ou non : une étape
## « parler » avec « vient » (deroulement.gd, appeler()). Ils le rejoignent (accompagnement.gd).
var donneurs_appeles := {}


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


## Ce que le joueur a à faire en ce moment, pour suivi_quetes.gd (la forme y est
## décrite) : les quêtes acceptées et pas encore rendues.
func suivis() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for id_quete: String in _quetes:
		var definition := Catalogue.obtenir_quete(id_quete)
		var ou_en_est := situation(id_quete)
		if definition.is_empty() or not ou_en_est in ["en_cours", "a_rendre"]:
			continue
		if ou_en_est == "en_cours" and definition["objectif"]["type"] == "vague":
			continue  # vagues_chateau.gd compte lui-même les ennemis
		var suite := ""
		if ou_en_est == "a_rendre":
			var donneur := Catalogue.obtenir_pnj(definition["donneur"])
			suite = ("%s arrive : parle-lui" if not donneur["rejoint"].is_empty() else "Va voir %s") % donneur["nom"]
		var objectif: Dictionary = definition["objectif"]
		liste.append({
			"id": id_quete, "titre": definition["titre"], "suite": suite,
			"objectifs": [{"texte": objectif["libelle"], "fait": progres(id_quete), "total": objectif["quantite"]}],
		})
	return liste


## Combien de fois [param id_quete] a été rendue.
func nombre_rendues(id_quete: String) -> int:
	var quete := obtenir_quete(id_quete)
	return 0 if quete == null else quete.fois_rendue


## Le palier de réputation : une quête rendue en vaut un, plus ce que donnent celles de
## l'histoire, jusqu'au dernier. Calculé à partir des quêtes faites, sans compteur à part : une
## partie d'avant a tout de suite la sienne. Pour ce qui se vend d'autre que les outils :
## total_rendues(), que l'histoire ne change pas.
func reputation() -> int:
	return mini(total_rendues() + reputation_de_l_histoire(), Catalogue.paliers_reputation().size() - 1)


## Ce que l'histoire a donné, quête finie par quête finie ; 0 sur une carte sans elle.
func reputation_de_l_histoire() -> int:
	if not Catalogue.systeme_actif("histoire"):
		return 0
	var total := 0
	for id: String in _table_de_l_histoire():
		var quete := obtenir_quete(QUETE_DE_L_HISTOIRE + id)
		if quete != null and quete.recompense_donnee:
			total += reputation_donnee_par(id)
	return total


## Ce que donne la quête de l'histoire [param id] (« 02_la_porte »), 0 si rien.
static func reputation_donnee_par(id: String) -> int:
	return int(_table_de_l_histoire().get(id, 0))


static func _table_de_l_histoire() -> Dictionary:
	if _donnee_par_l_histoire.is_empty():
		_donnee_par_l_histoire = JSON.parse_string(FileAccess.get_file_as_string(REPUTATION_DE_L_HISTOIRE))["quetes"]
	return _donnee_par_l_histoire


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


## Un pas vers l'objectif d'une quête en cours, pour ce qui ne se compte pas en morts.
func avancer(id_quete: String) -> void:
	if situation(id_quete) == "en_cours":
		_suivre(id_quete).avancer_etape()
		change.emit()


## La quête redevient à donner, sans récompense. Ce qui a été rendu avant reste compté.
func abandonner(id_quete: String) -> void:
	var quete := obtenir_quete(id_quete)
	if quete == null:
		return
	var rendues := quete.fois_rendue
	enregistrer_quete(id_quete, quete.nombre_etapes).fois_rendue = rendues
	change.emit()


## La quête est terminée sans rien donner : une commande d'essai la saute.
func passer(id_quete: String) -> void:
	if situation(id_quete) == "terminee" or Catalogue.obtenir_quete(id_quete).is_empty():
		return
	abandonner(id_quete)
	var quete := _suivre(id_quete)
	quete.commencer()
	while situation(id_quete) == "en_cours":
		quete.avancer_etape()
	quete.donner_recompense()
	change.emit()


## Ce que dit le donneur de [param id_quete] en ce moment.
func texte_de(id_quete: String) -> String:
	if textes_en_plus.has(id_quete):
		return textes_en_plus[id_quete]
	var textes: Dictionary = Catalogue.obtenir_quete(id_quete)["textes"]
	var cle := situation(id_quete)
	if cle == "a_donner":
		cle = "proposition_suivante" if nombre_rendues(id_quete) > 0 and textes.has("proposition_suivante") else "proposition"
	return textes[cle]


## Le joueur ne veut pas (encore) de la quête : elle reste proposée.
func refuser(id_quete: String) -> void:
	var quete := obtenir_quete(id_quete)
	if quete != null and quete.attend_reponse:
		quete.attend_reponse = false
		change.emit()


## Vrai si [param id_pnj] attend le joueur : une quête à rendre, ou qu'on vient de
## lui rendre et qu'il propose de refaire.
func donneur_attend(id_pnj: String) -> bool:
	if donneurs_appeles.has(id_pnj):
		return true
	if donneurs_muets.has(id_pnj):
		return false
	for definition in Catalogue.lister_quetes():
		if definition["donneur"] == id_pnj:
			var quete := obtenir_quete(definition["id"])
			if quete != null and (quete.attend_reponse or situation(definition["id"]) == "a_rendre"):
				return true
	return false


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
	ennemi_tue.emit(famille)


## Les objets (clés de butin.gd) entre lesquels choisir en rendant la quête ; vide
## si sa récompense n'est pas au choix. Seul endroit qui fabrique ces objets : la
## fenêtre les montre et rendre() les donne.
func objets_au_choix(id_quete: String) -> Array[String]:
	var choix: Dictionary = Catalogue.obtenir_quete(id_quete).get("recompense", {}).get("choix", {})
	var cles: Array[String] = []
	var ids: Array = choix.get("objets", [])
	if choix.has("liste"):  # voir Butin.lignes()
		ids = Butin.lignes(choix["liste"]).map(func(ligne: Dictionary) -> String: return ligne["objet"])
	for id in ids:
		if Butin._existe({"objet": id}):  # pas ceux d'un système éteint
			cles.append(Butin.cle(id, choix.get("rarete", Butin.RARETE_COMMUNE)))
	return cles


## La somme (en cuivre) proposée à la place d'un de ces objets, 0 s'il n'y en a pas :
## ce qu'un marchand paierait le plus cher d'entre eux, fois "argent" (quetes.json).
func argent_au_choix(id_quete: String) -> int:
	var choix: Dictionary = Catalogue.obtenir_quete(id_quete).get("recompense", {}).get("choix", {})
	var prix: Array = objets_au_choix(id_quete).map(Marchand.prix_rachat)
	return 0 if prix.is_empty() else roundi(prix.max() * float(choix.get("argent", 0.0)))


## Rend la quête et donne sa récompense à [param personnage]. Si elle est au choix,
## [param choisi] (un de objets_au_choix, au niveau voulu, ou Butin.MONNAIE pour
## argent_au_choix) va dans [param inventaire].
## Renvoie false, sans rien donner, si la quête n'est pas "a_rendre", s'il manque un
## choix valable, s'il n'y a pas de place ou si le joueur est mort.
func rendre(id_quete: String, personnage: Personnage, inventaire: Inventaire = null, choisi := "") -> bool:
	var definition := Catalogue.obtenir_quete(id_quete)
	var quete := obtenir_quete(id_quete)
	if definition.is_empty() or quete == null:
		return false
	var au_choix := objets_au_choix(id_quete)
	var argent := argent_au_choix(id_quete) if choisi == Butin.MONNAIE else 0
	if not au_choix.is_empty():
		var voulu := Butin.objet_possede(choisi)
		if inventaire == null or not personnage.est_vivant():
			return false
		if argent == 0 and (not Butin.cle(voulu["id"], voulu["rarete"]) in au_choix
				or not inventaire.peut_recevoir(choisi)):
			return false
	if not quete.donner_recompense():
		return false
	if argent > 0:
		inventaire.gagner_pieces(argent)
	elif not au_choix.is_empty():
		inventaire.ramasser(choisi)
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
	if donneurs_muets.has(id_pnj):
		return ""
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
