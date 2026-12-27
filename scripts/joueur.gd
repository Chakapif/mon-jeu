extends Node
## =============================================================================
## joueur.gd — Données du JOUEUR : un Personnage générique + ce qui lui est
## propre (inventaire, progression des quêtes)
## =============================================================================
## personnage.gd décrit ce que N'IMPORTE QUEL personnage a (identité, PV,
## mana, équipement, sorts). Ce script y ajoute ce qui n'a de sens QUE pour
## le joueur :
##   - un inventaire (sac à objets ramassés) ;
##   - l'avancement des quêtes ;
##   - ses cartes (ameliorations.gd, un nœud enfant) et son style (styles.gd).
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

const JournalObjets := preload("res://scripts/journal_objets.gd")

var personnage: Personnage
var inventaire: Inventaire
var quetes: GestionnaireQuetes
var marchand: Marchand
var ameliorations: Ameliorations

## Son style, ses cartes, son arme ou son niveau ont changé : sa barre est à jour.
## Émis une fois par image au plus.
signal style_change
## A déjà eu une tenue de style depuis sa dernière mort (tenues.gd).
var tenue_trouvee := false
## Les bisous de Maëlle : chacun ajoute une part de vie maximale, jusqu'à la mort.
var bisous := 0
## Récompenses de Maëlle pas encore choisies (recompense_quete.gd).
var recompenses_dues := 0
var _depart_donne := false
# La barre vient des styles, pas de la classe ni du joueur.
var _barre_des_styles := false
var _style_prevu := false
var _equipement_change := false  # depuis la dernière mise à jour du style
## Vague en cours (vagues.gd), 0 : aucune série.
var vague := 0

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
	ameliorations = Ameliorations.new(self)
	add_child(ameliorations)
	personnage.equipement.change.connect(func() -> void:
		_equipement_change = true
		prevoir_le_style())
	personnage.niveau_change.connect(prevoir_le_style.unbind(1))
	ameliorations.change.connect(prevoir_le_style)


# --- Styles (système « styles », #239) ----------------------------------------

## Refait la barre et les maximums à la fin de l'image : changer de tenue passe un
## instant par « rien au torse », il ne faut pas y réagir.
func prevoir_le_style() -> void:
	if _style_prevu:
		return
	_style_prevu = true
	actualiser_le_style.call_deferred()


func actualiser_le_style() -> void:
	_style_prevu = false
	if not Styles.actif():
		return
	if Styles.style_de(personnage.equipement) != "":
		tenue_trouvee = true
	personnage.sorts.remplacer(Styles.barre(self))
	_barre_des_styles = true
	personnage.definir_maximums_en_plus(roundi(Styles.valeur(self, "vie_max", 0.0)),
		pow(1.0 + float(Styles.reglages()["bisou_part_de_vie"]), bisous),
		Styles.valeur(self, "mana_max", 1.0), _equipement_change)
	_equipement_change = false
	style_change.emit()


## L'arme d'une partie neuve, une seule fois. Sans effet sans le système.
func donner_le_depart() -> void:
	if not Styles.actif():
		return
	if not _depart_donne:
		_depart_donne = true
		if personnage.equipement.obtenir("arme") == "":
			var arme: String = Styles.reglages()["arme_de_depart"]
			personnage.equipement.equiper_objet("arme", arme)
			JournalObjets.noter({arme: 1}, "arme de départ")
	actualiser_le_style()


## Un baiser de Maëlle.
func recevoir_un_bisou() -> void:
	bisous += 1
	prevoir_le_style()


## Ce que la mort efface en plus de l'équipement : cartes, bisous, style.
func perdre_le_style() -> void:
	if not Styles.actif():
		return
	bisous = 0
	tenue_trouvee = false
	_depart_donne = false
	ameliorations.reinitialiser()
	donner_le_depart()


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


## Tout ce qui s'équipe, porté ou dans le sac : clé -> quantité.
func equipements() -> Dictionary:
	var tous := {}
	for id_objet: String in inventaire.vers_dictionnaire():
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "":
			tous[id_objet] = inventaire.compter(id_objet)
	for id_objet: String in personnage.equipement.vers_dictionnaire().values():
		tous[id_objet] = int(tous.get(id_objet, 0)) + 1
	return tous


## Perd tout ce qui s'équipe, porté ou dans le sac, et repart avec ce qu'a un
## joueur neuf. Or, consommables et quêtes restent.
func perdre_l_equipement() -> void:
	for emplacement in Equipement.EMPLACEMENTS:
		personnage.equipement.retirer_objet(emplacement)
	var sac := inventaire.vers_dictionnaire()
	for id_objet: String in sac:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "":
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
		"ameliorations": ameliorations.vers_dictionnaire(),
		"style": {"depart_donne": _depart_donne, "tenue_trouvee": tenue_trouvee, "bisous": bisous,
			"recompenses_dues": recompenses_dues, "barre": _barre_des_styles},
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
	barre_objets = _barre_lue(donnees.get("barre_objets"))
	oublier_equipements_perdus()
	barre_change.emit()

	var donnees_quetes = donnees.get("quetes", {})
	if typeof(donnees_quetes) == TYPE_DICTIONARY:
		quetes.charger_dictionnaire(donnees_quetes)

	var donnees_marchand = donnees.get("marchand", {})
	marchand.charger_dictionnaire(donnees_marchand if typeof(donnees_marchand) == TYPE_DICTIONARY else {})

	var donnees_style = donnees.get("style", {})
	if typeof(donnees_style) != TYPE_DICTIONARY:
		donnees_style = {}
	_depart_donne = bool(donnees_style.get("depart_donne", false))
	tenue_trouvee = bool(donnees_style.get("tenue_trouvee", false))
	bisous = maxi(int(donnees_style.get("bisous", 0)), 0)
	recompenses_dues = maxi(int(donnees_style.get("recompenses_dues", 0)), 0)
	_barre_des_styles = false
	if bool(donnees_style.get("barre", false)) and not Styles.actif():
		# Les styles ont été coupés depuis : leurs coups ne feraient plus rien.
		personnage.reprendre_les_capacites_de_classe()
	var donnees_ameliorations = donnees.get("ameliorations", {})
	ameliorations.charger_dictionnaire(donnees_ameliorations if typeof(donnees_ameliorations) == TYPE_DICTIONARY else {})
	# Tout de suite : la vie et la mana relues dépendent de la tenue, des cartes et
	# des bisous, connus seulement maintenant.
	actualiser_le_style()
