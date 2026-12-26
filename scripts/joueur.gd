extends Node
## =============================================================================
## joueur.gd — Données du JOUEUR : un Personnage générique + ce qui lui est
## propre (inventaire, progression des quêtes)
## =============================================================================
## personnage.gd décrit ce que N'IMPORTE QUEL personnage a (identité, PV,
## mana, équipement, sorts). Ce script y ajoute ce qui n'a de sens QUE pour
## le joueur :
##   - un inventaire (sac à objets ramassés) ;
##   - l'avancement des quêtes.
##
## C'est aussi ICI, et nulle part ailleurs, qu'est garantie la règle
## « un objet équipé sort de l'inventaire, et y revient si on le
## déséquipe » : equipement.gd ne connaît pas l'inventaire (un PNJ n'en a
## pas forcément), donc cette cohérence ne peut vivre que dans le modèle
## qui connaît les deux à la fois : celui-ci.
##
## PAS ENCORE enregistré en autoload (ce sera fait par quelqu'un d'autre,
## voir scripts/README_donnees.md). En attendant, s'utilise directement :
## `preload("res://scripts/joueur.gd").new()`.

var personnage: Personnage
var inventaire: Inventaire
var quetes: GestionnaireQuetes


func _init() -> void:
	personnage = Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	inventaire = Inventaire.new()
	quetes = GestionnaireQuetes.new()


## Équipe [param nom_objet] dans [param emplacement]. L'objet doit être
## présent dans l'inventaire : il en est retiré au profit de l'équipement.
## Si l'emplacement contenait déjà un autre objet, celui-ci retourne
## d'abord dans l'inventaire (rien n'est jamais perdu).
func equiper(emplacement: String, nom_objet: String) -> bool:
	if not Equipement.EMPLACEMENTS.has(emplacement):
		push_warning("joueur.gd : emplacement inconnu '%s'" % emplacement)
		return false

	if personnage.equipement.obtenir(emplacement) == nom_objet:
		return true  # déjà équipé : rien à faire

	if not inventaire.possede(nom_objet, 1):
		return false

	desequiper(emplacement)
	personnage.equipement.equiper_objet(emplacement, nom_objet)
	inventaire.retirer(nom_objet, 1)
	return true


## Déséquipe [param emplacement] et rend l'objet à l'inventaire.
## Renvoie false si l'emplacement était déjà vide.
func desequiper(emplacement: String) -> bool:
	var nom_objet := personnage.equipement.retirer_objet(emplacement)
	if nom_objet == "":
		return false
	inventaire.ajouter(nom_objet, 1)
	return true


## Tout ce qui décrit le joueur, prêt à être sérialisé par sauvegarde.gd.
func vers_dictionnaire() -> Dictionary:
	return {
		"personnage": personnage.vers_dictionnaire(),
		"inventaire": inventaire.vers_dictionnaire(),
		"quetes": quetes.vers_dictionnaire(),
	}


func charger_dictionnaire(donnees: Dictionary) -> void:
	var donnees_personnage = donnees.get("personnage", {})
	if typeof(donnees_personnage) == TYPE_DICTIONARY:
		personnage.charger_dictionnaire(donnees_personnage)

	var donnees_inventaire = donnees.get("inventaire", {})
	if typeof(donnees_inventaire) == TYPE_DICTIONARY:
		inventaire.charger_dictionnaire(donnees_inventaire)

	var donnees_quetes = donnees.get("quetes", {})
	if typeof(donnees_quetes) == TYPE_DICTIONARY:
		quetes.charger_dictionnaire(donnees_quetes)
