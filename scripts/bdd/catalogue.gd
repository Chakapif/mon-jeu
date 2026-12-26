class_name Catalogue
extends RefCounted
## Couche de stockage du CATALOGUE (contenu écrit par l'auteur du jeu,
## lu en masse, jamais modifié en cours de partie : objets, sorts, gabarits
## de PNJ, dialogues, classes de personnage et leurs capacités).
##
## Ne contient PAS l'état courant de la partie (inventaire, PV, avancement
## des quêtes...) : ce modèle est construit séparément. Cette classe est
## l'endroit où il vient résoudre les identifiants qu'il stocke
## (ex: un slot d'inventaire qui référence "obj_0001" appelle
## Catalogue.obtenir_objet("obj_0001") pour en connaître le nom, le poids...).
##
## Choix : dictionnaires GDScript chargés depuis du JSON. Voir README.md
## dans ce dossier pour les mesures et la comparaison avec les Resources
## .tres et SQLite (godot-sqlite).
##
## API stable (à utiliser depuis le reste du jeu) :
##   Catalogue.obtenir_objet(id) / obtenir_sort(id) / obtenir_pnj(id) / obtenir_dialogue(id)
##       -> Dictionary, ou {} si l'identifiant est inconnu.
##   Catalogue.obtenir_classe(id) / obtenir_capacite(id) -> pareil.
##   Catalogue.lister_classes() / lister_capacites() -> Array de Dictionary.
##   Catalogue.niveau_max() / lister_niveaux() / obtenir_palier(niveau)
##   Catalogue.experience_requise(niveau) -> table des niveaux (data/niveaux.json).
##   Catalogue.obtenir_quete(id) / lister_quetes() -> définitions des quêtes
##       (data/quetes.json ; l'avancement est dans gestionnaire_quetes.gd).
##   Catalogue.lister_objets() / lister_sorts() / lister_pnjs() / lister_dialogues()
##       -> Array de Dictionary (toutes les entrées, lecture seule).
##   Catalogue.filtrer_objets(predicat) / filtrer_sorts(predicat) / filtrer_pnjs(predicat)
##       -> Array de Dictionary dont predicat.call(entree) == true.
##   Catalogue.ajouter_pnjs(chemin) -> ajoute les PNJ d'un autre fichier (tests).
##   Catalogue.completer_pnj(entree) -> un PNJ avec toutes ses cles.
##   Catalogue.recharger() -> force un rechargement depuis le disque (tests, hot-reload).
##
## Remarque JSON : JSON ne distingue pas entier/décimal, donc Godot décode
## tous les nombres en float. Les champs destinés à rester entiers (valeur,
## degats, armure, points_de_vie, cout_mana...) sont donc explicitement
## recastés en int au chargement ci-dessous, pour éviter des "498.0"
## qui traîneraient jusque dans l'interface.

const CHEMIN_OBJETS := "res://scripts/bdd/data/objets.json"
const CHEMIN_SORTS := "res://scripts/bdd/data/sorts.json"
const CHEMIN_PNJS := "res://scripts/bdd/data/pnjs.json"  # le vrai contenu
const CHEMIN_PNJS_ESSAI := "res://scripts/bdd/data/pnjs_essai.json"  # entrées générées
const ATTITUDES := ["hostile", "neutre", "amical"]
const CHEMIN_DIALOGUES := "res://scripts/bdd/data/dialogues.json"
const CHEMIN_CLASSES := "res://scripts/bdd/data/classes.json"
const CHEMIN_CAPACITES := "res://scripts/bdd/data/capacites.json"
const CHEMIN_NIVEAUX := "res://scripts/bdd/data/niveaux.json"
const CHEMIN_QUETES := "res://scripts/bdd/data/quetes.json"
const CHEMIN_REPUTATION := "res://scripts/bdd/data/reputation.json"

static var _objets: Dictionary = {}
static var _sorts: Dictionary = {}
static var _pnjs: Dictionary = {}
static var _dialogues: Dictionary = {}
static var _classes: Dictionary = {}
static var _capacites: Dictionary = {}
static var _quetes: Dictionary = {}
static var _niveaux: Array = []  # rangés dans l'ordre : indice = niveau - 1
static var _charge: bool = false


static func _assurer_chargement() -> void:
	if _charge:
		return
	_objets = _charger_objets()
	_sorts = _charger_sorts()
	_pnjs = _charger_pnjs()
	_dialogues = _charger_dialogues()
	_classes = _charger_classes()
	_capacites = _charger_capacites()
	_quetes = _charger_quetes()
	_charger_niveaux()
	_charge = true


static func recharger() -> void:
	_charge = false
	_assurer_chargement()


# ---------------------------------------------------------------------------
# Objets
# ---------------------------------------------------------------------------

static func obtenir_objet(id: String) -> Dictionary:
	_assurer_chargement()
	return _objets.get(id, {})


static func lister_objets() -> Array:
	_assurer_chargement()
	return _objets.values()


static func filtrer_objets(predicat: Callable) -> Array:
	_assurer_chargement()
	var resultat: Array = []
	for objet in _objets.values():
		if predicat.call(objet):
			resultat.append(objet)
	return resultat


# ---------------------------------------------------------------------------
# Sorts
# ---------------------------------------------------------------------------

static func obtenir_sort(id: String) -> Dictionary:
	_assurer_chargement()
	return _sorts.get(id, {})


static func lister_sorts() -> Array:
	_assurer_chargement()
	return _sorts.values()


static func filtrer_sorts(predicat: Callable) -> Array:
	_assurer_chargement()
	var resultat: Array = []
	for sort in _sorts.values():
		if predicat.call(sort):
			resultat.append(sort)
	return resultat


# ---------------------------------------------------------------------------
# Gabarits de PNJ (un ennemi est un PNJ dont l'attitude est "hostile")
# ---------------------------------------------------------------------------

static func obtenir_pnj(id: String) -> Dictionary:
	_assurer_chargement()
	return _pnjs.get(id, {})


static func lister_pnjs() -> Array:
	_assurer_chargement()
	return _pnjs.values()


static func filtrer_pnjs(predicat: Callable) -> Array:
	_assurer_chargement()
	var resultat: Array = []
	for pnj in _pnjs.values():
		if predicat.call(pnj):
			resultat.append(pnj)
	return resultat


static func ajouter_pnjs(chemin: String) -> void:
	_assurer_chargement()
	for p in _lire_json(chemin):
		_pnjs[p.id] = completer_pnj(p)


## Rend une entrée complète : toute clé absente prend sa valeur par défaut
## (un marchand n'écrit donc aucune valeur de combat).
static func completer_pnj(p: Dictionary) -> Dictionary:
	var animations: Dictionary = p.get("animations", {})
	var attitude: String = p.get("attitude", "neutre")
	if attitude not in ATTITUDES:
		push_error("Catalogue : attitude inconnue '%s' pour %s" % [attitude, p.get("id", "?")])
	return {
		"id": p.get("id", ""),
		"nom": p.get("nom", "PNJ"),
		"famille": p.get("famille", ""),
		"attitude": attitude,
		"essai": bool(p.get("essai", false)),
		"niveau": int(p.get("niveau", 1)),
		"description": p.get("description", ""),
		"modele": p.get("modele", ""),
		"orientation": float(p.get("orientation", 0.0)),  # radians
		"animations": {
			"repos": animations.get("repos", "Idle"),
			"poursuite": animations.get("poursuite", "Running_A"),
			"attaque": animations.get("attaque", "1H_Melee_Attack_Chop"),
			"touche": animations.get("touche", "Hit_B"),
			"recul": animations.get("recul", "Walking_Backwards"),
			"mort": animations.get("mort", "Death_A"),
		},
		# Objets portés : [{"modele": chemin, "os": nom de l'os}], et au besoin
		# "position" (mètres) et "rotation_degres" par rapport à l'os.
		"equipement": p.get("equipement", []),
		# Attaque à distance, mêmes clés qu'une capacité ("effet": "projectile",
		# vitesse_projectile, portee, modele, effet_visuel). Vide : corps à corps.
		"attaque": p.get("attaque", {}),
		"distance_min": float(p.get("distance_min", 0.0)),  # un tireur recule en deçà
		"points_de_vie": int(p.get("points_de_vie", 20)),
		"degats": int(p.get("degats", 0)),
		"cadence_attaque": float(p.get("cadence_attaque", 1.6)),
		"delai_impact": float(p.get("delai_impact", 0.6)),
		"portee_attaque": float(p.get("portee_attaque", 1.6)),
		"distance_detection": float(p.get("distance_detection", 15.0)),
		"distance_abandon": float(p.get("distance_abandon", 50.0)),  # depuis son poste
		"vitesse": float(p.get("vitesse", 3.5)),
		"duree_reaction": float(p.get("duree_reaction", 0.25)),
		"niveaux_donnes": int(p.get("niveaux_donnes", 0)),
		"experience_donnee": int(p.get("experience_donnee", 0)),
		"reapparition": float(p.get("reapparition", 0.0)),  # secondes, 0 = jamais
		"duree_cadavre": float(p.get("duree_cadavre", 8.0)),
		"butin_table": p.get("butin_table", []),
		"dialogue_id": p.get("dialogue_id", ""),
	}


# ---------------------------------------------------------------------------
# Dialogues
# ---------------------------------------------------------------------------

static func obtenir_dialogue(id: String) -> Dictionary:
	_assurer_chargement()
	return _dialogues.get(id, {})


static func lister_dialogues() -> Array:
	_assurer_chargement()
	return _dialogues.values()


# ---------------------------------------------------------------------------
# Classes de personnage et capacités
# ---------------------------------------------------------------------------

static func obtenir_classe(id: String) -> Dictionary:
	_assurer_chargement()
	return _classes.get(id, {})


static func lister_classes() -> Array:
	_assurer_chargement()
	return _classes.values()


static func obtenir_capacite(id: String) -> Dictionary:
	_assurer_chargement()
	return _capacites.get(id, {})


static func lister_capacites() -> Array:
	_assurer_chargement()
	return _capacites.values()


# ---------------------------------------------------------------------------
# Quêtes
# ---------------------------------------------------------------------------

static func obtenir_quete(id: String) -> Dictionary:
	_assurer_chargement()
	return _quetes.get(id, {})


static func lister_quetes() -> Array:
	_assurer_chargement()
	return _quetes.values()


# ---------------------------------------------------------------------------
# Réputation
# ---------------------------------------------------------------------------
## Les noms des paliers, du palier 0 au dernier : leur nombre fixe le maximum.
static func paliers_reputation() -> Array:
	return _lire_json(CHEMIN_REPUTATION).map(func(p): return p.nom)


# ---------------------------------------------------------------------------
# Niveaux et expérience
# ---------------------------------------------------------------------------

## Le niveau maximum est le nombre de lignes de la table : nulle part ailleurs.
static func niveau_max() -> int:
	_assurer_chargement()
	return _niveaux.size()


static func lister_niveaux() -> Array:
	_assurer_chargement()
	return _niveaux


static func obtenir_palier(niveau: int) -> Dictionary:
	_assurer_chargement()
	if niveau < 1 or niveau > _niveaux.size():
		return {}
	return _niveaux[niveau - 1]


## Expérience à gagner pour passer de [param niveau] au suivant ; 0 au maximum.
static func experience_requise(niveau: int) -> int:
	if niveau < 1 or niveau >= niveau_max():
		return 0
	return obtenir_palier(niveau + 1)["seuil"] - obtenir_palier(niveau)["seuil"]


# ---------------------------------------------------------------------------
# Chargement interne
# ---------------------------------------------------------------------------

static func _lire_json(chemin: String) -> Array:
	var texte := FileAccess.get_file_as_string(chemin)
	var analyse = JSON.parse_string(texte)
	if analyse == null:
		push_error("Catalogue : impossible de lire ou d'analyser %s" % chemin)
		return []
	return analyse


static func _charger_objets() -> Dictionary:
	var dict := {}
	for o in _lire_json(CHEMIN_OBJETS):
		dict[o.id] = {
			"id": o.id,
			"nom": o.nom,
			"type": o.type,
			"valeur": int(o.valeur),
			"poids": float(o.poids),
			"rarete": o.rarete,
			"degats": int(o.degats),
			"armure": int(o.armure),
			"description": o.description,
			"tags": o.tags,
			"icone": o.get("icone", ""),
		}
	return dict


static func _charger_sorts() -> Dictionary:
	var dict := {}
	for s in _lire_json(CHEMIN_SORTS):
		dict[s.id] = {
			"id": s.id,
			"nom": s.nom,
			"ecole": s.ecole,
			"cout_mana": int(s.cout_mana),
			"degats": int(s.degats),
			"portee": float(s.portee),
			"cooldown": float(s.cooldown),
			"description": s.description,
		}
	return dict


static func _charger_pnjs() -> Dictionary:
	var dict := {}
	for p in _lire_json(CHEMIN_PNJS_ESSAI):
		p["essai"] = true
		dict[p.id] = completer_pnj(p)
	for p in _lire_json(CHEMIN_PNJS):
		dict[p.id] = completer_pnj(p)
	return dict


static func _charger_dialogues() -> Dictionary:
	var dict := {}
	for d in _lire_json(CHEMIN_DIALOGUES):
		dict[d.id] = {
			"id": d.id,
			"pnj_id": d.pnj_id,
			"texte": d.texte,
			"suivant": d.suivant,
		}
	return dict


static func _charger_classes() -> Dictionary:
	var dict := {}
	for c in _lire_json(CHEMIN_CLASSES):
		dict[c.id] = {
			"id": c.id,
			"nom": c.nom,
			"description": c.description,
			"points_de_vie": int(c.points_de_vie),
			"mana": int(c.mana),
			"capacites": c.capacites,
			# Nombre de cases de la barre d'action.
			"emplacements_barre": int(c.get("emplacements_barre", CarnetSorts.EMPLACEMENTS_PAR_DEFAUT)),
		}
	return dict


static func _charger_capacites() -> Dictionary:
	var dict := {}
	for c in _lire_json(CHEMIN_CAPACITES):
		# Tous les champs sont gardés : chaque effet a les siens (voir
		# combat_joueur.gd). Seuls les entiers sont recastés.
		var entree: Dictionary = c.duplicate()
		entree["cout_mana"] = int(c.cout_mana)
		for champ in ["degats", "degats_explosion"]:
			if entree.has(champ):
				entree[champ] = int(c[champ])
		dict[c.id] = entree
	return dict


static func _charger_quetes() -> Dictionary:
	var dict := {}
	for q in _lire_json(CHEMIN_QUETES):
		dict[q.id] = {
			"id": q.id,
			"titre": q.titre,
			"description": q.description,
			"donneur": q.donneur,
			"repetable": bool(q.get("repetable", false)),
			"objectif": {
				"type": q.objectif.type,
				"cible": q.objectif.cible,
				"quantite": int(q.objectif.quantite),
				"libelle": q.objectif.libelle,
			},
			"recompense": {
				"niveaux": int(q.recompense.get("niveaux", 0)),
				"experience": int(q.recompense.get("experience", 0)),
			},
			"textes": q.textes,
		}
	return dict


static func _charger_niveaux() -> void:
	_niveaux = []
	var analyse = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_NIVEAUX))
	if typeof(analyse) != TYPE_DICTIONARY:
		push_error("Catalogue : impossible de lire ou d'analyser %s" % CHEMIN_NIVEAUX)
		return
	for n in analyse.niveaux:
		_niveaux.append({
			"niveau": int(n.niveau),
			"seuil": int(n.seuil),
			"gain_pv": int(n.gain_pv),
			"gain_mana": int(n.gain_mana),
			"gain_degats": int(n.gain_degats),
		})
