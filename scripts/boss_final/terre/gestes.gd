extends Node
## =============================================================================
## gestes.gd — Ce que font les héros, vu par le Ver : bruit, esquive, garde
## =============================================================================
## Lit les héros sans rien changer chez eux. Réglages : terre.json, « gestes ».

const CoupDore := preload("res://scripts/coup_dore.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")

var _reglages: Dictionary = ReglagesBossFinal.lire("terre")["gestes"]
var _dash := {}       # héros -> secondes pendant lesquelles il est encore à l'abri ; négatif ensuite
var _immobile := {}   # héros -> secondes sans bouger


func suivre(joueurs: Array) -> void:
	lacher()
	for joueur: Node3D in joueurs:
		_immobile[joueur] = 0.0
		joueur.get_node("CombatJoueur").capacite_appliquee.connect(_sur_capacite.bind(joueur))


func lacher() -> void:
	for joueur in _immobile:
		if is_instance_valid(joueur):
			joueur.get_node("CombatJoueur").capacite_appliquee.disconnect(_sur_capacite)
	_immobile.clear()
	_dash.clear()


func _sur_capacite(capacite: Dictionary, joueur: Node3D) -> void:
	if capacite.get("effet", "") in CombatsDynamiques.ESQUIVES:
		_dash[joueur] = float(capacite["duree"]) + float(_reglages["esquive_marge_s"])


func _physics_process(delta: float) -> void:
	for joueur in _immobile:
		if not is_instance_valid(joueur):
			continue
		_dash[joueur] = _dash.get(joueur, -INF) - delta
		_immobile[joueur] = 0.0 if bruyant(joueur) else _immobile[joueur] + delta


## Le rouge : il est en plein dash, l'attaque passe à travers.
func esquive(joueur: Node3D) -> bool:
	return _dash.get(joueur, -INF) > 0.0


## Vrai s'il est en plein dash, ou s'il en sort depuis moins de [param secondes].
func sort_d_un_dash(joueur: Node3D, secondes: float) -> bool:
	return _dash.get(joueur, -INF) > -secondes


## Le jaune : bouclier levé (étincelle et choc compris).
static func pare(joueur: Node3D) -> bool:
	var arrete: bool = joueur.get_node("CombatJoueur").bloque_le_coup()
	if not arrete:
		CoupDore.toucher(joueur, "coup doré", "Ver", false)
	return arrete


## Il court, marche, saute ou dashe. Incanter et frapper ne s'entendent pas.
func bruyant(joueur: Node3D) -> bool:
	return bruit_de(joueur, float(_reglages["bruit_allure"]))


static func bruit_de(joueur: Node3D, allure: float) -> bool:
	return Vector2(joueur.velocity.x, joueur.velocity.z).length() > allure or joueur.velocity.y > allure


## Secondes depuis son dernier mouvement.
func immobile_depuis(joueur: Node3D) -> float:
	return _immobile.get(joueur, 0.0)


func remettre_a_zero(joueur: Node3D) -> void:
	_immobile[joueur] = 0.0


static func vivant(joueur: Node3D) -> bool:
	return is_instance_valid(joueur) and joueur.get_node("CombatJoueur").est_vivant()


static func etourdi(joueur: Node3D) -> bool:
	return Etourdissement.est_etourdi(joueur)
