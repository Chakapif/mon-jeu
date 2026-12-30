extends "res://scripts/marche_foule.gd"
## =============================================================================
## manches_marche.gd — La route d'un gobelin, jusque sur le tombeau
## =============================================================================
## Comme sur Jeanzantest jusqu'à la porte. Passé la porte, le tombeau l'attire plus que le
## héros : il ne le voit plus que de tout près, ou quand on le frappe. Il prend sa place dans
## l'entassement et tape. Un archer ou un troll, eux, cherchent toujours le héros. Un chasseur
## (le grand troll) garde la route qu'on lui a donnée : elle finit avant la porte, il y attend.

const Places := preload("res://scripts/mines/manches_places.gd")
const COLLE_M := 0.5

var _places: Places
var _tetu_dehors := false
var _a_sa_place := false  # elle est choisie en entrant, pas avant


func _init(ennemi: CharacterBody3D, points_: PackedVector3Array, porte: int, tetu_: bool, decalage_: float, places: Places) -> void:
	super(ennemi, points_.duplicate(), porte, tetu_, decalage_)
	_places = places
	_tetu_dehors = tetu_
	_viser_le_tombeau()


func doit_marcher(heros: Node3D, delta: float) -> bool:
	tetu = _tetu_dehors or _ennemi.attaque.is_empty() and _ennemi.coup_leve == null and Assaut.dans_la_cour(_ennemi.global_position)
	return super(heros, delta)


func reprendre_au_plus_pres() -> void:
	super()
	_a_sa_place = false
	_viser_le_tombeau()


func but() -> Vector3:
	if dedans() and not _a_sa_place:
		_a_sa_place = true
		points[-1] = _places.prendre(_ennemi)
	return super()


func arrive() -> bool:
	if chasseur:
		return super()
	return dedans() and _a_sa_place and _a_plat(_ennemi.global_position, points[-1]) <= COLLE_M


func regard() -> Vector3:
	var vers := _places.centre - _ennemi.global_position
	vers.y = 0.0
	return vers if vers.length() > 0.1 else Vector3.FORWARD


func _viser_le_tombeau() -> void:
	if _porte < points.size():
		points[-1] = _places.centre
