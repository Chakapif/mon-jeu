extends RefCounted
## =============================================================================
## marche_de_vague.gd — Un ennemi d'une vague venue seule : il va au château
## =============================================================================
## Posé sur « marche » (ennemi.gd) par vague_seule.gd. Il va au but, voit le héros de près
## ou quand il est frappé, le poursuit, et reprend sa route quand il le perd. Quand la
## troupe s'en va, il ne se retourne que si le héros le talonne.
## Réglages : horloge_du_monde.json, « vague », clé « marche ».

const ATTEINT_M := 2.0

## Sa vitesse, celle de sa fiche.
var course: float
var ecart := Vector3.ZERO
## La troupe s'en va : il rentre d'où il vient.
var repart := false
## Arrivé, il frappe le château. Un chasseur (marche_foule.gd), lui, attend le héros.
var chasseur := false

var _ennemi: CharacterBody3D
var _reglages: Dictionary
var _but: Vector3
var _regarde: Vector3
var _place: Vector3      # la sienne autour du but, pour ne pas s'empiler
var _poursuit := false
var _rancune := 0.0


func _init(ennemi: CharacterBody3D, reglages: Dictionary, place: Vector3) -> void:
	_ennemi = ennemi
	_reglages = reglages
	_place = place
	course = ennemi.vitesse


## [param regarde] : ce qu'il frappe une fois arrivé.
func aller(ou: Vector3, regarde: Vector3) -> void:
	_but = ou
	_regarde = regarde


func doit_marcher(heros: Node3D, delta: float) -> bool:
	_rancune = maxf(_rancune - delta, 0.0)
	var distance := INF if heros == null else _a_plat(_ennemi.global_position, heros.global_position)
	if repart:
		_poursuit = distance <= float(_reglages["talonne_m"])
	elif distance <= float(_reglages["repere_m"]):
		_poursuit = true
	elif heros == null or _rancune <= 0.0 and distance > float(_reglages["lache_m"]):
		_poursuit = false
	return not _poursuit


## Un coup reçu : il se retourne contre le héros, même de loin.
func frappe() -> void:
	_poursuit = true
	_rancune = float(_reglages["rancune_s"])


func oublier() -> void:
	_poursuit = false
	_rancune = 0.0


func but() -> Vector3:
	return _but + _place


func arrive() -> bool:
	return not _poursuit and _a_plat(_ennemi.global_position, but()) <= ATTEINT_M


func regard() -> Vector3:
	var vers := (_regarde - _ennemi.global_position) * Vector3(1.0, 0.0, 1.0)
	return vers if vers.length() > 0.1 else Vector3.FORWARD


func allure() -> float:
	return course


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
