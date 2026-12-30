extends Node
## =============================================================================
## quatre_coups.gd — Quatre coups de la touche 1 allument les touches 2 et 4
## =============================================================================
## Posé par pouvoirs.gd avec le système « quatre_coups ». Les chiffres sont dans
## styles.json (« quatre_coups »).
##
## Un coup de la touche 1 qui touche compte pour un point, même s'il touche dix ennemis.
## Au dernier point, les touches 2 et 4 s'allument quelques secondes. Ce qu'on frappe
## pendant ce temps ne compte pas, et un coup parti avant un changement non plus : chacun
## garde la « serie » de son départ.

## Les coups déjà donnés, ou combien il en faut, ont changé.
signal points_change(faits: int, requis: int)
## Les sorts allumés ont changé. [] : tout est éteint.
signal allumage_change(ids: Array)

const SYSTEME := "quatre_coups"

var faits := 0

var _combat: Node
var _donnees: Node          # l'autoload Joueur
var _allumees: Array = []
var _reste := 0.0
var _total := 0.0
var _serie := 0
var _portes: Array = []     # l'arme et la tenue qui ont donné ces points


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	return Styles.reglages()["quatre_coups"]


func _ready() -> void:
	name = "QuatreCoups"
	_combat = get_parent().get_parent()
	_donnees = get_node("/root/Joueur")
	_portes = _arme_et_tenue()


## Combien de coups il faut.
func requis() -> int:
	return int(reglages()["coups"])


## Change à chaque allumage, extinction ou remise à zéro : un coup le note en partant.
func serie() -> int:
	return _serie


## Un coup de la touche 1 vient de toucher.
func compter(capacite: Dictionary, serie_au_depart: int) -> void:
	if serie_au_depart != _serie or not _allumees.is_empty() or not Styles.est_un_coup_de_base(capacite["id"]):
		return
	faits += int(reglages()["compte_instantanee"] if capacite.get("instantanee", false) else capacite.get("compte", 1))
	if faits >= requis():
		if _sorts().is_empty():
			faits = requis() - 1  # rien à allumer : le dernier point attend
		else:
			faits -= requis()
			allumer()
	points_change.emit(faits, requis())


## Allume les touches 2 et 4 pour [param reste_s] secondes, -1 : la durée entière.
func allumer(reste_s := -1.0) -> void:
	_total = float(reglages()["duree_s"])
	_reste = _total if reste_s < 0.0 else minf(reste_s, _total)
	_allumees = _sorts()
	_serie += 1
	allumage_change.emit(allumees())


func eteindre() -> void:
	if _allumees.is_empty():
		return
	_allumees = []
	_reste = 0.0
	_serie += 1
	allumage_change.emit([])


## La mort, une autre arme ou une autre tenue : plus un seul point.
func remettre_a_zero() -> void:
	eteindre()
	_serie += 1
	faits = 0
	points_change.emit(faits, requis())


## Ce qu'il porte a changé. Un casque, un bouclier ou un anneau gardent les points.
func suivre_l_equipement() -> void:
	var portes := _arme_et_tenue()
	if portes != _portes:
		_portes = portes
		remettre_a_zero()


func est_allumee(id: String) -> bool:
	return id in _allumees


func allumees() -> Array:
	return _allumees.duplicate()


## Les secondes qui restent, et combien il y en avait.
func temps() -> Vector2:
	return Vector2(_reste, _total)


func _physics_process(delta: float) -> void:
	if _allumees.is_empty():
		return
	_reste = maxf(_reste - delta, 0.0)
	if _reste <= 0.0:
		eteindre()


# Les sorts des touches que la règle allume, sans les cases vides.
func _sorts() -> Array:
	var barre: Array = _donnees.personnage.sorts.obtenir_barre()
	return reglages()["cases"].filter(func(case: float) -> bool: return int(case) < barre.size() and barre[int(case)] != "").map(
		func(case: float) -> String: return barre[int(case)])


func _arme_et_tenue() -> Array:
	var equipement: Equipement = _donnees.personnage.equipement
	return [equipement.obtenir("arme"), equipement.obtenir("torse")]
