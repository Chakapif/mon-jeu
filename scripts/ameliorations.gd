class_name Ameliorations
extends Node
## =============================================================================
## ameliorations.gd — Les cartes gagnées pendant la partie (#47, #68, #239)
## =============================================================================
## Enfant de l'autoload "Joueur" : sauvegardé et remis à zéro avec la partie. Ce
## qu'une carte change est dans bdd/data/ameliorations.json ("agit_sur" : les noms
## sont dans styles.gd). L'écran est dans ecran_choix.gd.
##
## Une carte de classe améliore un ou plusieurs sorts (« sorts ») : elle n'est proposée
## que si l'arme ou la tenue portée en donne un, même pas encore appris, et elle DORT
## dès qu'on porte autre chose. Elle n'est pas perdue : elle se réveille quand on y
## revient. « style » dit seulement sa classe.
##
## Un choix est dû tous les "niveaux_par_choix" niveaux (reglages.json), plus ceux
## qu'on offre (offrir_choix). Système « ameliorations ».

## Émis quand une carte est prise, qu'un choix devient dû, ou au chargement.
signal change
## Émis quand un choix est offert hors des niveaux : celui-là s'ouvre tout de suite.
signal cadeau

## Les tests en fixent la graine.
var hasard := RandomNumberGenerator.new()

var _joueur: Node
var _acquises := {}        # identifiant -> nombre de fois prise
var _paliers_choisis := 0  # choix de niveau déjà faits
var _offerts := 0          # choix gagnés autrement (Maëlle), pas encore faits
var _tirage: Array = []    # identifiants du choix en cours : le refermer garde ses cartes


func _init(joueur: Node) -> void:
	name = "Ameliorations"
	_joueur = joueur
	hasard.randomize()
	joueur.personnage.niveau_change.connect(func(_niveau: int) -> void: change.emit())


## [param base] modifiée par toutes les cartes éveillées.
func valeur(nom: String, base: float) -> float:
	var resultat := base
	for id in _acquises:
		var definition := Catalogue.obtenir_amelioration(id)
		if definition.get("agit_sur", "") == nom and eveillee(definition):
			resultat = resultat * pow(definition["multiplie"], _acquises[id]) \
				+ definition["ajoute"] * _acquises[id]
	return resultat


## Vrai si la carte va avec la tenue et l'arme portées en ce moment.
func eveillee(definition: Dictionary) -> bool:
	var equipement: Equipement = _joueur.personnage.equipement
	return definition["sorts"].is_empty() \
		or definition["sorts"].any(func(id: String) -> bool: return Styles.donne(equipement, id))


## Combien de fois [param id] a été prise.
func nombre(id: String) -> int:
	return _acquises.get(id, 0)


## Celles que le joueur possède, dans l'ordre où il les a prises.
func acquises() -> Array:
	return _acquises.keys().filter(func(id: String) -> bool:
		return not Catalogue.obtenir_amelioration(id).is_empty())


# --- Choix ---------------------------------------------------------------------

## Celles qu'on peut encore proposer avec ce qu'on porte.
func possibles() -> Array:
	return Catalogue.lister_ameliorations().filter(func(a: Dictionary) -> bool:
		return nombre(a["id"]) < a["maximum"] and eveillee(a))


## [param combien] cartes différentes. Celles de classe passent
## d'abord, sauf la dernière : il y a toujours une carte pour tous.
func tirer(combien: int) -> Array:
	var propres := possibles().filter(func(a: Dictionary) -> bool: return a["style"] != "")
	var communes := possibles().filter(func(a: Dictionary) -> bool: return a["style"] == "")
	var tirage: Array = []
	while tirage.size() < combien and not (propres.is_empty() and communes.is_empty()):
		var derniere := tirage.size() == combien - 1
		var pile := communes if propres.is_empty() or (derniere and not communes.is_empty()) else propres
		tirage.append(pile.pop_at(hasard.randi_range(0, pile.size() - 1)))
	return tirage


## Le choix en cours : tiré une fois, le même tant qu'on n'a rien pris. Retiré au sort
## si une de ses cartes ne va plus (tenue changée, carte disparue du jeu).
func tirage_en_cours(combien: int) -> Array:
	var restent := possibles().filter(func(a: Dictionary) -> bool: return a["id"] in _tirage)
	if _tirage.is_empty() or restent.size() < _tirage.size():
		_tirage = tirer(combien).map(func(a: Dictionary) -> String: return a["id"])
	return _tirage.map(func(id: String) -> Dictionary: return Catalogue.obtenir_amelioration(id))


## Combien de choix le joueur doit encore faire.
func choix_dus() -> int:
	# Demandé à chaque image : la liste des cartes n'est parcourue que s'il en est dû une.
	var dus := _paliers_dus() + _offerts
	if dus == 0 or not Catalogue.systeme_actif("ameliorations") or possibles().is_empty():
		return 0
	return dus


## Le palier de niveau du prochain choix, ou 0 si c'est un cadeau.
func palier_du_choix() -> int:
	return (_paliers_choisis + 1) * _niveaux_par_choix() if _paliers_dus() > 0 else 0


## Un choix en plus, hors niveaux (Maëlle).
func offrir_choix() -> void:
	_offerts += 1
	change.emit()
	cadeau.emit()


## Prend [param id] et décompte un choix dû. Renvoie false si c'est impossible.
func choisir(id: String) -> bool:
	if choix_dus() == 0 or not possibles().any(func(a: Dictionary) -> bool: return a["id"] == id):
		return false
	if _paliers_dus() > 0:
		_paliers_choisis += 1
	else:
		_offerts -= 1
	_acquises[id] = nombre(id) + 1
	_tirage = []
	change.emit()
	return true


## Oublie tout (la mort).
func reinitialiser() -> void:
	charger_dictionnaire({})


func _niveaux_par_choix() -> int:
	return maxi(int(Catalogue.reglage("niveaux_par_choix")), 1)


func _paliers_dus() -> int:
	return maxi(_joueur.personnage.obtenir_niveau() / _niveaux_par_choix() - _paliers_choisis, 0)


# --- Textes --------------------------------------------------------------------

## L'effet d'une prise, chiffré d'après les données : « +25 % de vitesse ».
static func texte_effet(definition: Dictionary) -> String:
	var ajoute := absf(definition["ajoute"])
	var chiffre := absf(definition["multiplie"] - 1.0) * 100.0
	if ajoute != 0.0:
		chiffre = ajoute if ajoute >= 1.0 else ajoute * 100.0  # 0,15 s'écrit 15 %
	return definition["effet"].replace("{n}", str(roundi(chiffre)))


## Avec quoi la carte sert : « Cuirasse », « Arc, arbalète »... ou "" si c'est toujours.
static func texte_style(definition: Dictionary) -> String:
	return Styles.sources_de(definition["sorts"])


# --- Sérialisation -------------------------------------------------------------

func vers_dictionnaire() -> Dictionary:
	return {"acquises": _acquises.duplicate(), "paliers_choisis": _paliers_choisis, "offerts": _offerts,
		"tirage": _tirage.duplicate()}


func charger_dictionnaire(donnees: Dictionary) -> void:
	_acquises.clear()
	_paliers_choisis = maxi(int(donnees.get("paliers_choisis", 0)), 0)
	_offerts = maxi(int(donnees.get("offerts", 0)), 0)
	var tirage = donnees.get("tirage", [])
	_tirage = tirage.duplicate() if tirage is Array else []
	var lues = donnees.get("acquises", {})
	if typeof(lues) == TYPE_DICTIONARY:
		for id in lues:
			if int(lues[id]) <= 0:
				continue
			if Catalogue.obtenir_amelioration(id).is_empty() and not Catalogue.table_abimee("ameliorations"):
				_offerts += int(lues[id])  # une carte retirée du jeu : on en choisit une autre
			else:
				_acquises[id] = int(lues[id])
	change.emit()
