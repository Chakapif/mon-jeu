## =============================================================================
## etat_quete.gd — Modèle de données : avancement d'UNE quête à étapes
## =============================================================================
## Représente l'avancement d'une quête : son statut, l'étape atteinte, et si
## sa récompense a déjà été donnée. Aucune logique de jeu ici (pas de PNJ,
## pas d'affichage) : juste les données, et la règle qui doit rester vraie
## quoi qu'il arrive : la récompense ne peut être donnée qu'UNE SEULE FOIS.
##
## Une quête répétable recommence une fois rendue (recommencer) : la règle vaut
## alors pour chaque cycle, et fois_rendue les compte.
##
## C'est pour ça que recompense_donnee est un champ à part de statut : on
## ne devine jamais "récompense déjà donnée" en comparant autre chose, on le
## LIT directement.
class_name EtatQuete
extends RefCounted

enum Statut { NON_COMMENCEE, EN_COURS, TERMINEE }

var id: String
var nombre_etapes: int
var etape_actuelle: int = 0
var statut: Statut = Statut.NON_COMMENCEE
var recompense_donnee: bool = false
var fois_rendue: int = 0
## Rendue, et le donneur attend qu'on accepte ou refuse le cycle suivant.
var attend_reponse: bool = false


## [param id_quete] : identifiant unique (ex. "trouver_champignons").
## [param nombre_etapes_quete] : nombre d'étapes à accomplir (1 si la quête
## n'a qu'un seul objectif global, ex. "rapporter 3 objets" en une étape).
func _init(id_quete: String, nombre_etapes_quete: int = 1) -> void:
	id = id_quete
	nombre_etapes = maxi(nombre_etapes_quete, 1)


## Démarre la quête. Sans effet si elle est déjà commencée ou terminée.
func commencer() -> void:
	if statut == Statut.NON_COMMENCEE:
		statut = Statut.EN_COURS
		attend_reponse = false


## Fait progresser la quête d'une étape. Passe automatiquement à TERMINEE
## en atteignant la dernière étape. Sans effet si la quête n'est pas en
## cours (pas commencée, ou déjà terminée).
func avancer_etape() -> void:
	if statut != Statut.EN_COURS:
		return
	etape_actuelle = mini(etape_actuelle + 1, nombre_etapes)
	if etape_actuelle >= nombre_etapes:
		statut = Statut.TERMINEE


func est_terminee() -> bool:
	return statut == Statut.TERMINEE


## Marque la récompense comme donnée, UNE SEULE FOIS.
## Renvoie true la première fois (c'est alors à l'appelant de donner la
## récompense : objets, points...). Renvoie false sinon (quête pas
## terminée, ou récompense déjà donnée) : dans ce cas l'appelant ne doit
## RIEN donner de plus. C'est la seule porte d'entrée pour donner la
## récompense : pas de deuxième vérification ailleurs dans le jeu.
func donner_recompense() -> bool:
	if statut != Statut.TERMINEE or recompense_donnee:
		return false
	recompense_donnee = true
	return true


## Remet l'avancement à zéro pour un nouveau cycle. fois_rendue est gardé.
func recommencer() -> void:
	statut = Statut.NON_COMMENCEE
	etape_actuelle = 0
	recompense_donnee = false
	attend_reponse = true


func vers_dictionnaire() -> Dictionary:
	return {
		"id": id,
		"nombre_etapes": nombre_etapes,
		"etape_actuelle": etape_actuelle,
		"statut": statut,
		"recompense_donnee": recompense_donnee,
		"fois_rendue": fois_rendue,
		"attend_reponse": attend_reponse,
	}


## Reconstruit un EtatQuete à partir d'un dictionnaire (ex. relu depuis une
## sauvegarde). Les champs manquants prennent une valeur par défaut sûre.
static func depuis_dictionnaire(donnees: Dictionary) -> EtatQuete:
	var quete := EtatQuete.new(
		String(donnees.get("id", "")), int(donnees.get("nombre_etapes", 1))
	)
	quete.etape_actuelle = int(donnees.get("etape_actuelle", 0))
	quete.statut = int(donnees.get("statut", Statut.NON_COMMENCEE)) as Statut
	quete.recompense_donnee = bool(donnees.get("recompense_donnee", false))
	# Une sauvegarde d'avant ce champ : une récompense donnée vaut une fois rendue.
	quete.fois_rendue = int(donnees.get("fois_rendue", 1 if quete.recompense_donnee else 0))
	quete.attend_reponse = bool(donnees.get("attend_reponse", false))
	return quete
