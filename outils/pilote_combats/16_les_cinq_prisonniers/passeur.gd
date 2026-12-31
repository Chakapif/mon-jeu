extends RefCounted
## =============================================================================
## passeur.gd — Quête 16, l'arche ouverte : y aller d'îlot en îlot, quand la dalle est en morceaux
## =============================================================================
## Pour sorcier.gd, étape BARRIERE (plus rien n'attaque, mais trois minutes passées coûtent un
## élément). Il prend le relais quand la façon ordinaire piétine (045772 : trois fois trois minutes
## immobile, la partie perdue).
##   var passeur := Passeur.new(mains, terrain)
##   passeur.aller(but)        à chaque image ; vrai une fois au but
## Le sol est lu mètre par mètre (terrain.porte, ce qu'un joueur voit). La route : à pied d'une case à
## l'autre, un saut entre deux bords, un dash en plus si le trou l'exige. En l'air il se dirige et
## s'arrête au-dessus de sa case : un saut porte à dix mètres, il n'en demande que huit et demi.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const SAUT_M := 8.5
const SAUT_ET_DASH_M := 13.0
const PRES_M := 0.3
const DEMI := 34               # cases, autour du milieu de la dalle


class Route extends AStar2D:
	func _compute_cost(de: int, vers: int) -> float:
		var loin := get_point_position(de).distance_to(get_point_position(vers))
		return loin if loin < 1.5 else loin * 1.3 + 4.0 + (8.0 if loin > SAUT_M else 0.0)

	func _estimate_cost(de: int, vers: int) -> float:
		return get_point_position(de).distance_to(get_point_position(vers))


var sauts := 0

var _mains: Mains
var _terrain: Node3D
var _route: Array[Vector2] = []
var _rang := 0
var _but := Vector3.INF
var _vole := false
var _vole_a := 0.0
var _dash := false
var _temps := 0.0
var _la := Vector2.INF
var _bloque_a := 0.0
var _repere := Vector3.INF


func _init(mains: Mains, terrain: Node3D) -> void:
	_mains = mains
	_terrain = terrain


func aller(but: Vector3) -> bool:
	var joueur := _mains.joueur()
	_temps += joueur.get_physics_process_delta_time()
	var ici := _plan(joueur.global_position)
	if _vole:
		_en_l_air(joueur, ici)
		return false
	if not joueur.is_on_floor():
		_mains.arreter()
		return false
	if ici.distance_to(_plan(but)) < 1.0:
		_mains.arreter()
		return true
	if _repere == Vector3.INF or joueur.global_position.distance_to(_repere) > 0.8:
		_repere = joueur.global_position
		_bloque_a = _temps
	if _route.is_empty() or _but.distance_to(but) > 1.0 or _temps - _bloque_a > 2.0:
		_but = but
		_bloque_a = _temps
		_tracer(ici, _plan(but))
		if _route.is_empty():
			_mains.arreter()
			return false
	# Les cases à pied déjà rejointes ; jamais par-dessus un saut.
	while _rang < _route.size() and ici.distance_to(_route[_rang]) <= PRES_M:
		_rang += 1
	if _rang >= _route.size():
		_route.clear()
		return ici.distance_to(_plan(but)) < 2.5
	var suivante := _route[_rang]
	var avant := _route[_rang - 1] if _rang > 0 else ici
	if avant.distance_to(suivante) < 1.5 or _rang == 0:
		_courir_vers(suivante)
		return false
	# Un trou : au bord, tourné vers l'autre, il saute.
	if ici.distance_to(avant) > PRES_M * 2.0:
		_courir_vers(avant)
		return false
	_mains.arreter()
	_mains.tourner_vers(_monde(suivante))
	var devant: Vector3 = joueur.devant()
	if absf(Vector2(devant.x, devant.z).angle_to(suivante - ici)) > 0.12:
		return false
	_dash = ici.distance_to(suivante) > SAUT_M
	if _dash and float(_mains.combat().recharge_restante("dash")) > 0.0:
		return false
	if _mains.sauter():
		sauts += 1
		_vole = true
		_vole_a = _temps
		_la = suivante
		_courir_vers(suivante)
	return false


func _en_l_air(joueur: CharacterBody3D, ici: Vector2) -> void:
	if _temps - _vole_a > 0.25 and joueur.is_on_floor():
		_vole = false
		_route.clear()  # d'où il est tombé, il refait sa route
		_mains.arreter()
		return
	if _temps - _vole_a > 3.0:
		_vole = false
		return
	if _dash and _temps - _vole_a > 0.12 and _mains.lancer("dash"):
		_dash = false
	if ici.distance_to(_la) < PRES_M:
		_mains.arreter()
	else:
		_courir_vers(_la)


func _courir_vers(point: Vector2) -> void:
	var la := _monde(point)
	_mains.tourner_vers(la)
	_mains.courir((la - _mains.joueur().global_position) * Vector3(1, 0, 1))


func _tracer(ici: Vector2, but: Vector2) -> void:
	_route.clear()
	_rang = 0
	var sol := {}
	var milieu := _plan(_terrain.global_position)
	for x in range(-DEMI, DEMI + 1):
		for z in range(-DEMI, DEMI + 1):
			if _porte(milieu + Vector2(x, z)):
				sol[Vector2i(x, z)] = true
	var route := Route.new()
	var numeros := {}
	var bords: Array[Vector2i] = []
	for case: Vector2i in sol:
		numeros[case] = numeros.size()
		route.add_point(numeros[case], milieu + Vector2(case))
	for case: Vector2i in sol:
		var plein := true
		for vers: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			var autre := case + vers
			if sol.has(autre) and (vers.x == 0 or vers.y == 0 or sol.has(case + Vector2i(vers.x, 0)) and sol.has(case + Vector2i(0, vers.y))):
				route.connect_points(numeros[case], numeros[autre])
		for vers: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			plein = plein and sol.has(case + vers)
		if not plein:
			bords.append(case)
	var depart := _la_plus_proche(sol, ici - milieu)
	var fin := _la_plus_proche(sol, but - milieu)
	if depart == Vector2i.MAX or fin == Vector2i.MAX:
		return
	for portee: float in [0.0, SAUT_M, SAUT_ET_DASH_M]:
		if portee > 0.0:
			for i in bords.size():
				for j in range(i + 1, bords.size()):
					var loin := Vector2(bords[i] - bords[j]).length()
					if loin >= 1.9 and loin <= portee and (portee == SAUT_M or loin > SAUT_M) and _assez_large(sol, bords[i]) and _assez_large(sol, bords[j]):
						route.connect_points(numeros[bords[i]], numeros[bords[j]])
		var chemin := route.get_point_path(numeros[depart], numeros[fin])
		if not chemin.is_empty():
			_route.assign(chemin)
			_mains.noter("route vers l'arche : %d cases, %d saut(s), de %s à %s" % [_route.size(), _compter_les_sauts(), ici.round(), but.round()])
			return
	_mains.noter("aucune route vers l'arche, même d'un saut et d'un dash, de %s à %s" % [ici.round(), but.round()])


# De quoi s'y poser : au moins deux voisines qui se touchent.
func _assez_large(sol: Dictionary, case: Vector2i) -> bool:
	var autour := 0
	for vers: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		autour += 1 if sol.has(case + vers) else 0
	return autour >= 2


func _compter_les_sauts() -> int:
	return range(1, _route.size()).filter(func(i: int) -> bool: return _route[i].distance_to(_route[i - 1]) > 1.5).size()


func _la_plus_proche(sol: Dictionary, point: Vector2) -> Vector2i:
	var choisie := Vector2i.MAX
	var loin := 5.0
	for case: Vector2i in sol:
		var ecart := Vector2(case).distance_to(point)
		if ecart < loin:
			loin = ecart
			choisie = case
	return choisie


func _porte(point: Vector2) -> bool:
	return _terrain.porte(_monde(point))


func _monde(point: Vector2) -> Vector3:
	return Vector3(point.x, _terrain.global_position.y, point.y)


static func _plan(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
