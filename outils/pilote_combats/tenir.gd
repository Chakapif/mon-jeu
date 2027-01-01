extends RefCounted
## =============================================================================
## tenir.gd — Aller à une place et y rester, en se battant contre qui vient
## =============================================================================
## Pour les étapes qui passent seules quand on reste là, ou quand tous ceux qui viennent sont abattus
## (12_le_visiteur.gd : la brèche, le toit, la nuit). Mains de mains_10_13.gd, combat de defense.gd.
##   var tenir := Tenir.new(mains, vivres, arbre, heros, place, rayon)
##   tenir.jouer()     à chaque image, puis mains.appliquer()
## Entre deux combats il mange, puis revient à sa place. Ceux qui restent loin (éveillés ou non, venus
## pour l'étape, [param noms] : le début de leur nom) : il va les chercher après CHERCHE_APRES_S.

const Defense := preload("res://outils/pilote_combats/defense.gd")
const CHERCHE_APRES_S := 12.0

var defense
var noms := ""
var detour := Callable()       # (joueur, pas) -> pas : à côté des portes ouvertes de la cour

var _mains
var _vivres
var _arbre: SceneTree
var _heros: CharacterBody3D
var _place := Vector3.ZERO
var _rayon := 6.0
var _temps := 0.0
var _calme_a := 0.0


func _init(mains, vivres, arbre: SceneTree, heros: CharacterBody3D, place: Vector3, rayon := 6.0) -> void:
	_mains = mains
	_vivres = vivres
	_arbre = arbre
	_heros = heros
	_place = place
	_rayon = rayon
	defense = Defense.new(mains, vivres, arbre, heros)


func jouer() -> void:
	_temps += 1.0 / 60.0
	if defense.jouer():
		if not defense.adversaires().is_empty():  # s'écarter du dragon qui passe n'est pas un combat
			_calme_a = _temps
		return
	var reste := _qui_reste()
	if reste != null and _temps - _calme_a > CHERCHE_APRES_S:
		var pas: Vector3 = _mains.prochain_pas(reste.global_position)
		if detour.is_valid():
			pas = detour.call(_heros, pas)
		_mains.tourner_vers(pas)
		_mains.aller_vers(pas)
		return
	if Vector2(_place.x - _heros.global_position.x, _place.z - _heros.global_position.z).length() > _rayon:
		var pas: Vector3 = _mains.prochain_pas(_place)
		if detour.is_valid():
			pas = detour.call(_heros, pas)
		_mains.tourner_vers(pas)
		_mains.aller_vers(pas)
		return
	_vivres.manger_si_il_faut(defense.sous_le_dragon(), 0.85)


func _qui_reste() -> Node3D:
	if noms == "":
		return null
	var choisi: Node3D = null
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if e is Node3D and e.is_inside_tree() and e.name.begins_with(noms) and e.est_vivant() \
				and (choisi == null or e.global_position.distance_to(_heros.global_position) < choisi.global_position.distance_to(_heros.global_position)):
			choisi = e
	return choisi
