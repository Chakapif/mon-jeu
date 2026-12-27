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
## Enregistré en autoload sous le nom "Joueur" (voir project.godot). Les
## tests en créent aussi des exemplaires séparés avec
## `preload("res://scripts/joueur.gd").new()`.

const Butin := preload("res://scripts/butin.gd")

var personnage: Personnage
var inventaire: Inventaire
var quetes: GestionnaireQuetes
var marchand: Marchand
## Vague en cours (vagues.gd), 0 : aucune série.
var vague := 0
## Secondes avant la prochaine potion, vie et mana ensemble (attente_potion_s
## dans data/butin.json). Comme les recharges des sorts, pas sauvegardée.
var attente_potion := 0.0

## La barre d'objets : une clé d'objet par case, "" si vide. Elle reste en place
## quand le sac n'en a plus. Nombre de cases provisoire.
const CASES_BARRE_OBJETS := 6
signal barre_change
var barre_objets: Array = _barre_lue([])


func _init() -> void:
	personnage = Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	inventaire = Inventaire.new()
	quetes = GestionnaireQuetes.new()
	marchand = Marchand.new()
	# Différé : en changeant d'arme, un objet n'est un instant nulle part.
	var oublier := func() -> void: oublier_equipements_perdus.call_deferred()
	inventaire.change.connect(oublier)
	personnage.equipement.change.connect(oublier)


func _process(delta: float) -> void:
	attente_potion = maxf(attente_potion - delta, 0.0)


## Équipe [param id_objet] dans [param emplacement]. L'objet doit être
## présent dans l'inventaire : il en est retiré au profit de l'équipement.
## Si l'emplacement contenait déjà un autre objet, celui-ci retourne
## d'abord dans l'inventaire (rien n'est jamais perdu).
func equiper(emplacement: String, id_objet: String) -> bool:
	if not Equipement.EMPLACEMENTS.has(emplacement):
		push_warning("joueur.gd : emplacement inconnu '%s'" % emplacement)
		return false

	if personnage.equipement.obtenir(emplacement) == id_objet:
		return true  # déjà équipé : rien à faire

	if not inventaire.possede(id_objet, 1):
		return false

	if emplacement == "arme":
		personnage.arme_rangee = personnage.equipement.obtenir("arme") if _est_un_outil(id_objet) else ""
	desequiper(emplacement)
	personnage.equipement.equiper_objet(emplacement, id_objet)
	inventaire.retirer(id_objet, 1)
	return true


## Déséquipe [param emplacement] et rend l'objet à l'inventaire.
## Renvoie false si l'emplacement était déjà vide.
func desequiper(emplacement: String) -> bool:
	var id_objet := personnage.equipement.retirer_objet(emplacement)
	if id_objet == "":
		return false
	inventaire.ajouter(id_objet, 1)
	return true


## Range l'outil tenu comme une arme (la longue-vue) et reprend l'arme d'avant. Si
## elle n'est plus dans le sac : la plus forte ; sans aucune arme, les mains vides.
func reprendre_l_arme() -> void:
	var arme := personnage.arme_rangee
	if arme == "" or not inventaire.possede(arme):
		arme = ""
		var degats := -1
		for cle: String in inventaire.vers_dictionnaire():
			var objet := Catalogue.obtenir_objet(cle)
			if objet.get("emplacement", "") == "arme" and not _est_un_outil(cle) and objet["degats"] > degats:
				arme = cle
				degats = objet["degats"]
	if arme == "":
		desequiper("arme")
	else:
		equiper("arme", arme)


static func _est_un_outil(cle: String) -> bool:
	return Catalogue.obtenir_objet(cle).get("type", "") == "outil"


## Le meilleur de ce qu'il a à cet emplacement, porté ou dans le sac : dégâts
## d'une arme, armure du reste (butin.gd). 0 s'il n'a rien.
func meilleure_force(emplacement: String) -> int:
	var meilleure := Butin.force(personnage.equipement.obtenir(emplacement))
	for cle: String in inventaire.vers_dictionnaire():
		if Catalogue.obtenir_objet(cle).get("emplacement", "") == emplacement:
			meilleure = maxi(meilleure, Butin.force(cle))
	return meilleure


## Perd tout ce qui s'équipe, porté, dans le sac ou à racheter chez le marchand,
## et repart avec ce qu'a un joueur neuf. Or, consommables, outils et quêtes restent.
func perdre_l_equipement() -> void:
	marchand.oublier_l_equipement()
	if _est_un_outil(personnage.equipement.obtenir("arme")):
		desequiper("arme")
	for emplacement in Equipement.EMPLACEMENTS:
		personnage.equipement.retirer_objet(emplacement)
	var sac := inventaire.vers_dictionnaire()
	for id_objet: String in sac:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "" and not _est_un_outil(id_objet):
			inventaire.retirer(id_objet, sac[id_objet])
	var neuf: Node = (get_script() as GDScript).new()
	for emplacement: String in neuf.personnage.equipement.vers_dictionnaire():
		personnage.equipement.equiper_objet(emplacement, neuf.personnage.equipement.obtenir(emplacement))
	var depart: Dictionary = neuf.inventaire.vers_dictionnaire()
	for id_objet: String in depart:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "":
			inventaire.ajouter(id_objet, depart[id_objet])
	neuf.free()


## Met [param cle] dans la case (""  la vide). Un objet n'y est qu'une fois : s'il
## était ailleurs, les deux cases s'échangent.
func poser_dans_barre(case: int, cle: String) -> void:
	var ailleurs := barre_objets.find(cle) if cle != "" else -1
	if ailleurs >= 0:
		barre_objets[ailleurs] = barre_objets[case]
	barre_objets[case] = cle
	barre_change.emit()


func echanger_cases_barre(une: int, autre: int) -> void:
	var cle: String = barre_objets[une]
	barre_objets[une] = barre_objets[autre]
	barre_objets[autre] = cle
	barre_change.emit()


## Un équipement perdu (mort, vente) libère sa case : ni dans le sac ni porté.
## Une potion épuisée garde la sienne.
func oublier_equipements_perdus() -> void:
	for i in CASES_BARRE_OBJETS:
		var cle: String = barre_objets[i]
		if cle == "" or inventaire.possede(cle):
			continue
		var emplacement := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
		if emplacement != "" and personnage.equipement.obtenir(emplacement) != cle:
			barre_objets[i] = ""
			barre_change.emit()


# Une sauvegarde ancienne n'a pas de barre ; une abîmée ne casse rien.
static func _barre_lue(donnees) -> Array:
	var barre: Array = []
	for i in CASES_BARRE_OBJETS:
		var cle = donnees[i] if typeof(donnees) == TYPE_ARRAY and i < donnees.size() else ""
		barre.append(cle if typeof(cle) == TYPE_STRING else "")
	return barre


## Redevient un joueur neuf, sans changer d'objets (leurs abonnés restent).
func reinitialiser() -> void:
	var neuf: Node = (get_script() as GDScript).new()
	charger_dictionnaire(neuf.vers_dictionnaire())
	neuf.free()


## Relit ses capacités après un changement de réglages du Catalogue.
func relire_donnees() -> void:
	charger_dictionnaire(vers_dictionnaire())


## Tout ce qui décrit le joueur, prêt à être sérialisé par sauvegarde.gd.
func vers_dictionnaire() -> Dictionary:
	return {
		"personnage": personnage.vers_dictionnaire(),
		"inventaire": inventaire.vers_dictionnaire(),
		"pieces": inventaire.pieces,
		"quetes": quetes.vers_dictionnaire(),
		"marchand": marchand.vers_dictionnaire(),
		"vague": vague,
		"barre_objets": barre_objets.duplicate(),
	}


func charger_dictionnaire(donnees: Dictionary) -> void:
	var donnees_personnage = donnees.get("personnage", {})
	if typeof(donnees_personnage) == TYPE_DICTIONARY:
		personnage.charger_dictionnaire(donnees_personnage)

	var donnees_inventaire = donnees.get("inventaire", {})
	if typeof(donnees_inventaire) == TYPE_DICTIONARY:
		inventaire.charger_dictionnaire(donnees_inventaire)
	inventaire.pieces = maxi(int(donnees.get("pieces", 0)), 0)
	vague = maxi(int(donnees.get("vague", 0)), 0)
	attente_potion = 0.0
	barre_objets = _barre_lue(donnees.get("barre_objets"))
	oublier_equipements_perdus()
	barre_change.emit()

	var donnees_quetes = donnees.get("quetes", {})
	if typeof(donnees_quetes) == TYPE_DICTIONARY:
		quetes.charger_dictionnaire(donnees_quetes)

	var donnees_marchand = donnees.get("marchand", {})
	marchand.charger_dictionnaire(donnees_marchand if typeof(donnees_marchand) == TYPE_DICTIONARY else {})
