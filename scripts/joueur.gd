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

const Talents := preload("res://scripts/talents.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")

var personnage: Personnage
var talents: Talents
var inventaire: Inventaire
var quetes: GestionnaireQuetes
var marchand: Marchand
## Vague en cours (vagues.gd), 0 : aucune série.
var vague := 0
## Secondes avant la prochaine potion, vie et mana ensemble (attente_potion_s
## dans data/butin.json). Comme les recharges des sorts, pas sauvegardée.
var attente_potion := 0.0
## Secondes avant le prochain objet à lancer (data/objets_a_lancer.json).
var attente_objet := 0.0

## Un coup du héros vient d'arriver sur [param cible] (coup_donne.gd, le seul qui
## l'émet). [param sort] : son nom, "auto_attaque" pour le coup automatique, "?" si
## personne ne l'a annoncé. [param voulu] : la force du coup. [param pris] : la vie
## vraiment perdue. [param evite] : pourquoi rien n'a été perdu, "" sinon.
## [param critique] : le coup a été doublé, « voulu » compris.
## À ne pas confondre avec ennemi.coup_donne : là, c'est l'ennemi qui frappe.
signal coup_donne(cible: Node3D, sort: String, voulu: int, pris: int, evite: String, critique: bool)

## La barre d'objets : une clé d'objet par case, "" si vide. Elle reste en place
## quand le sac n'en a plus. Nombre de cases provisoire.
const CASES_BARRE_OBJETS := 6
signal barre_change
var barre_objets: Array = _barre_lue([])

## Les cadeaux de départ déjà donnés dans cette partie ("fournis", butin.json) :
## chacun ne l'est qu'une fois (butin_joueur.gd). null : sauvegarde d'avant cette note.
var cadeaux = []


func _init() -> void:
	personnage = Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	talents = Talents.new(personnage)
	talents.points_remis.connect(_noter_talents_remis)
	inventaire = Inventaire.new()
	quetes = GestionnaireQuetes.new()
	marchand = Marchand.new()
	# Différé : en changeant d'arme, un objet n'est un instant nulle part.
	var oublier := func() -> void: oublier_equipements_perdus.call_deferred()
	inventaire.change.connect(oublier)
	personnage.equipement.change.connect(oublier)
	personnage.pv_change.connect(func(pv: int, _pv_max: int) -> void:
		if pv <= 0:
			personnage.effets.vider())


## Ce que lance vraiment la case du sort [param id] : l'arme tenue peut changer
## la capacité (un tir), et les talents l'améliorent. {} : rien.
func capacite(id: String) -> Dictionary:
	return talents.capacite(Catalogue.capacite_selon_arme(id, personnage.equipement.obtenir("arme")))


func _process(delta: float) -> void:
	attente_potion = maxf(attente_potion - delta, 0.0)
	personnage.avancer_effets(delta)
	attente_objet = maxf(attente_objet - delta, 0.0)


## Équipe [param id_objet] dans [param emplacement] ("anneau_2"), ou dans un
## emplacement de cette sorte ("anneau" : le premier libre, sinon celui du moins
## bon anneau). L'objet doit être présent dans l'inventaire : il en est retiré au
## profit de l'équipement.
## Si l'emplacement contenait déjà un autre objet, celui-ci retourne
## d'abord dans l'inventaire (rien n'est jamais perdu).
func equiper(emplacement: String, id_objet: String) -> bool:
	emplacement = _emplacement_a_remplir(emplacement)
	if emplacement == "":
		return false

	if personnage.equipement.obtenir(emplacement) == id_objet:
		return true  # déjà équipé : rien à faire

	if not inventaire.possede(id_objet, 1):
		return false

	if emplacement == "arme":
		personnage.arme_rangee = personnage.equipement.obtenir("arme") if _est_un_outil(id_objet) else ""
	# D'un coup : entre les deux, la vie d'un anneau remplacé serait perdue.
	var ancien := personnage.equipement.obtenir(emplacement)
	personnage.equipement.equiper_objet(emplacement, id_objet)
	if ancien != "":
		inventaire.ajouter(ancien, 1)
		_noter("retiré", ancien)
	inventaire.retirer(id_objet, 1)
	_noter("équipé", id_objet)
	if is_inside_tree() and Caracteristiques.actif():
		get_node("/root/Debug").noter("stats", ", ".join(Caracteristiques.reglage("liste").map(
			func(fiche: Dictionary) -> String: return "%s %s" % [
				fiche["nom"].to_lower(), Caracteristiques.en_texte(fiche, personnage.caracteristique(fiche["id"]))])))
	return true


## Ce qui changerait en équipant [param cle] : {} s'il n'y a rien à comparer, sinon
## "ecarts" (voir Caracteristiques.ecarts()) et "arme", le nom de celle qu'il aurait
## alors en main.
func comparer(cle: String) -> Dictionary:
	var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
	if not Caracteristiques.actif() or not Butin.a_un_niveau(cle) or Equipement.emplacements_pour(sorte).is_empty():
		return {}
	var portes := {}
	for place: String in Equipement.emplacements():
		portes[place] = personnage.equipement.obtenir(place)
	portes["arme"] = personnage.arme_de_combat()
	var place := _emplacement_a_remplir(sorte)
	if portes[place] == cle:
		return {}
	var avant := personnage.bilan()
	portes[place] = cle
	return {
		"ecarts": Caracteristiques.ecarts(avant, personnage.caracteristiques.bilan(personnage, portes.values())),
		"arme": Catalogue.obtenir_objet(portes["arme"]).get("nom", "mains nues"),
	}


# "" si cette carte n'a pas d'emplacement pour ça.
func _emplacement_a_remplir(sorte: String) -> String:
	if Equipement.emplacements().has(sorte):
		return sorte
	var places := Equipement.emplacements_pour(sorte)
	if places.is_empty():
		push_warning("joueur.gd : emplacement inconnu '%s'" % sorte)
		return ""
	# Un emplacement vide a une force de 0 : il passe avant les autres.
	var force := func(place: String) -> float: return Butin.cote(self, personnage.equipement.obtenir(place))
	return places.reduce(func(a: String, b: String) -> String:
		return b if force.call(b) < force.call(a) else a)


## Déséquipe [param emplacement] et rend l'objet à l'inventaire.
## Renvoie false si l'emplacement était déjà vide.
func desequiper(emplacement: String) -> bool:
	var id_objet := personnage.equipement.retirer_objet(emplacement)
	if id_objet == "":
		return false
	inventaire.ajouter(id_objet, 1)
	_noter("retiré", id_objet)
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


## L'arme du sac que reprendre_l_arme() remettra en main, "" sans outil tenu.
func arme_en_attente() -> String:
	return personnage.arme_rangee if _est_un_outil(personnage.equipement.obtenir("arme")) else ""


static func _est_un_outil(cle: String) -> bool:
	return Catalogue.obtenir_objet(cle).get("type", "") == "outil"


## La cote (Butin.cote) qu'un objet de cette sorte doit dépasser pour lui servir :
## celle du meilleur qu'il a, porté, dans le sac ou au coffre personnel. Avec deux
## emplacements (les anneaux), celle du deuxième. 0 s'il lui en manque un.
func meilleure_force(sorte: String) -> float:
	return meilleures_forces().get(sorte, 0)


## La même chose pour toutes les sortes, {sorte: cote}, en lisant le sac une fois.
func meilleures_forces() -> Dictionary:
	var forces := {}  # sorte -> cote de chaque objet ; 0 pour un emplacement vide
	var places := {}
	for emplacement: Dictionary in Catalogue.lister_emplacements():
		var sorte: String = emplacement["accepte"]
		places[sorte] = places.get(sorte, 0) + 1
		forces.get_or_add(sorte, []).append(Butin.cote(self, personnage.equipement.obtenir(emplacement["id"])))
	var ranges := [inventaire.vers_dictionnaire()]
	if is_inside_tree() and has_node("/root/Sauvegarde"):
		ranges.append(get_node("/root/Sauvegarde").coffre.vers_dictionnaire())
	for contenu: Dictionary in ranges:
		for cle: String in contenu:
			var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
			for i in mini(contenu[cle], places.get(sorte, 0)):
				forces[sorte].append(Butin.cote(self, cle))
	for sorte: String in forces:
		forces[sorte].sort()
		forces[sorte] = forces[sorte][-places[sorte]]
	return forces


## Perd tout ce qui s'équipe, porté, dans le sac ou à racheter chez le marchand,
## et repart avec ce qu'a un joueur neuf. Or, consommables, outils et quêtes restent.
func perdre_l_equipement() -> void:
	var ventes := marchand.rachats
	marchand.oublier_l_equipement()
	for vente: Dictionary in ventes:
		if not marchand.rachats.has(vente):
			_noter("perdu", vente["cle"], vente["quantite"], "n'est plus à racheter")
	if _est_un_outil(personnage.equipement.obtenir("arme")):
		desequiper("arme")
	for emplacement in personnage.equipement.vers_dictionnaire():
		_noter("perdu", personnage.equipement.retirer_objet(emplacement))
	var sac := inventaire.vers_dictionnaire()
	for id_objet: String in sac:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "" and not _est_un_outil(id_objet):
			inventaire.retirer(id_objet, sac[id_objet])
			_noter("perdu", id_objet, sac[id_objet])
	var neuf: Node = (get_script() as GDScript).new()
	for emplacement: String in neuf.personnage.equipement.vers_dictionnaire():
		personnage.equipement.equiper_objet(emplacement, neuf.personnage.equipement.obtenir(emplacement))
		_noter("reçu", personnage.equipement.obtenir(emplacement), 1, "équipement de départ")
	var depart: Dictionary = neuf.inventaire.vers_dictionnaire()
	for id_objet: String in depart:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "":
			inventaire.ajouter(id_objet, depart[id_objet])
			_noter("reçu", id_objet, depart[id_objet], "équipement de départ")
	neuf.free()


# Fichier de partie. Les exemplaires des tests, hors de l'arbre, n'y écrivent pas.
func _noter(quoi: String, cle: String, quantite := 1, suite := "") -> void:
	if cle != "" and is_inside_tree():
		get_node("/root/Debug").noter_objet(quoi, cle, quantite, suite)


func _noter_talents_remis(nombre: int) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("talents", "arbre %d remis : %d de plus, %d en attente"
			% [talents.utilise + 1, nombre, talents.points_en_attente()])


## Écrit dans le fichier de partie tout ce qu'il a, juste avant qu'il le perde.
func noter_tout_perdu() -> void:
	for cle: String in personnage.equipement.vers_dictionnaire().values():
		_noter("perdu", cle)
	var sac := inventaire.vers_dictionnaire()
	for cle: String in sac:
		_noter("perdu", cle, sac[cle])
	if inventaire.pieces > 0:
		get_node("/root/Debug").noter("butin", "perdu : " + Butin.texte_monnaie(inventaire.pieces))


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
		if emplacement != "" and not personnage.equipement.vers_dictionnaire().values().has(cle):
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
	var donnees := {
		"personnage": personnage.vers_dictionnaire(),
		"inventaire": inventaire.vers_dictionnaire(),
		"pieces": inventaire.pieces,
		"quetes": quetes.vers_dictionnaire(),
		"marchand": marchand.vers_dictionnaire(),
		"vague": vague,
		"barre_objets": barre_objets.duplicate(),
		"talents": talents.vers_dictionnaire(),
	}
	if cadeaux != null:
		donnees["cadeaux"] = cadeaux.duplicate()
	if not inventaire.proteges.is_empty():
		donnees["proteges"] = inventaire.proteges.duplicate()
	return donnees


func charger_dictionnaire(donnees: Dictionary) -> void:
	personnage.immortel = false  # jamais d'un personnage à l'autre
	var donnees_personnage = donnees.get("personnage", {})
	talents.commencer_le_chargement()
	if typeof(donnees_personnage) == TYPE_DICTIONARY:
		if is_inside_tree():
			get_node("/root/Debug").annoncer_soin(personnage, "partie chargée")
		personnage.charger_dictionnaire(donnees_personnage)
	else:
		donnees_personnage = {}
	var donnees_talents = donnees.get("talents", {})
	var donnees_sorts = donnees_personnage.get("sorts")
	var sus = donnees_sorts.get("connus") if donnees_sorts is Dictionary else null
	talents.charger_dictionnaire(donnees_talents if typeof(donnees_talents) == TYPE_DICTIONARY else {},
		sus if sus is Array else [])
	# Relues avant les talents qui relèvent les maximums : elles ont pu être rognées.
	personnage.definir_pv(maxi(personnage.obtenir_pv(), int(donnees_personnage.get("points_de_vie", 0))))
	personnage.definir_mana(maxi(personnage.obtenir_mana(), int(donnees_personnage.get("mana", 0))))

	# Deux clés ont pu devenir la même (niveau ramené au maximum, sauvegarde.gd).
	inventaire.proteges = []
	var proteges = donnees.get("proteges")
	for cle in proteges if proteges is Array else []:
		if cle is String and cle != "" and not cle in inventaire.proteges:
			inventaire.proteges.append(cle)

	var donnees_inventaire = donnees.get("inventaire", {})
	if typeof(donnees_inventaire) == TYPE_DICTIONARY:
		inventaire.charger_dictionnaire(donnees_inventaire)
	inventaire.pieces = maxi(int(donnees.get("pieces", 0)), 0)
	vague = maxi(int(donnees.get("vague", 0)), 0)
	attente_potion = 0.0
	personnage.effets.vider()
	attente_objet = 0.0
	barre_objets = _barre_lue(donnees.get("barre_objets"))
	oublier_equipements_perdus()
	barre_change.emit()

	var recus = donnees.get("cadeaux")
	cadeaux = recus.duplicate() if recus is Array else null

	var donnees_quetes = donnees.get("quetes", {})
	if typeof(donnees_quetes) == TYPE_DICTIONARY:
		quetes.charger_dictionnaire(donnees_quetes)

	var donnees_marchand = donnees.get("marchand", {})
	marchand.charger_dictionnaire(donnees_marchand if typeof(donnees_marchand) == TYPE_DICTIONARY else {})
