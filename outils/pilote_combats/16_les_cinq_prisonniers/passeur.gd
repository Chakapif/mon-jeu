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
## l'autre, un saut entre deux bords, un dash en plus s'il allonge le saut. En l'air il se dirige et
## s'arrête au-dessus de sa case. La portée est celle du jeu (OutilsJoueur.plus_long_saut).

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const MARGE_M := 0.7           # sous le plus long saut de ce joueur, d'abord ; au-dessus, en dernier recours
const TRACE_AU_PLUS_S := 1.0   # une route cherchée coûte cher : jamais à chaque image (045902)
const PRES_M := 0.3
const SAUT_SUR_M := 8.5        # celui-là, il le prend plutôt qu'un long détour au bord du vide
const REFAIT_S := 1.5          # les îlots dérivent et s'enfoncent : à pied, la route se refait souvent
const BORD_COUTE := 2.0        # par case au bord d'un trou
const DEMI := 34               # cases, autour du milieu de la dalle


class Route extends AStar2D:
	func _compute_cost(de: int, vers: int) -> float:
		var loin := get_point_position(de).distance_to(get_point_position(vers))
		return loin if loin < 1.5 else loin * 1.3 + 4.0

	func _estimate_cost(de: int, vers: int) -> float:
		return get_point_position(de).distance_to(get_point_position(vers))


var sauts := 0
var _trace_a := -INF
var _dit_a := -INF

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
	var a_pied := _rang == 0 or _rang < _route.size() and _route[_rang].distance_to(_route[_rang - 1]) < 1.5
	if _route.is_empty() or _but.distance_to(but) > 1.0 or _temps - _bloque_a > 2.0 or a_pied and _temps - _trace_a > REFAIT_S:
		if _temps - _trace_a < TRACE_AU_PLUS_S:
			_mains.arreter()
			return false
		_trace_a = _temps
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
		# Le pas d'après porte-t-il encore ? L'îlot a pu bouger depuis (047503 : tombé en marchant).
		var pas := ici.move_toward(suivante, 0.7)
		if not _porte(pas) and ici.distance_to(suivante) > 0.4:
			_mains.arreter()
			_route.clear()
			return false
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
	var gain := OutilsJoueur.elan_du_dash(joueur, INF)
	_dash = gain > 0.0 and ici.distance_to(suivante) > OutilsJoueur.plus_long_saut(joueur) - gain - MARGE_M
	if _dash and float(_mains.combat().recharge_restante("dash")) > 0.0:
		return false
	if _mains.sauter():
		sauts += 1
		_vole = true
		_vole_a = _temps
		_la = suivante
		_mains.arreter()  # il ne court qu'une fois en l'air (_en_l_air)
	return false


func _en_l_air(joueur: CharacterBody3D, ici: Vector2) -> void:
	# Un îlot qui s'enfonce perd ses pieds une image : le saut ne partait pas, et sa course le menait dans
	# le trou (047133). Tant qu'il touche le sol, il ne bouge pas ; pas parti, il recommence.
	if _temps - _vole_a <= 0.25 and joueur.is_on_floor():
		_mains.arreter()
		return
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


# [param minces] : en dernier recours, le moindre éclat de sol sert d'appui, comme pour le jeu
# (arches.gd, chemin_possible) : tant qu'il laisse le chrono courir, il y a un chemin (047333).
func _tracer(ici: Vector2, but: Vector2, minces := false) -> void:
	_route.clear()
	_rang = 0
	var sol := {}
	var milieu := _plan(_terrain.global_position)
	for x in range(-DEMI, DEMI + 1):
		for z in range(-DEMI, DEMI + 1):
			var point := milieu + Vector2(x, z)
			if _porte(point):
				sol[Vector2i(x, z)] = point
			elif minces:
				for i in 4:
					var eclat := point + Vector2(0.35, 0.35).rotated(i * PI / 2.0)
					if _porte(eclat):
						sol[Vector2i(x, z)] = eclat
						break
	var route := Route.new()
	var numeros := {}
	var bords: Array[Vector2i] = []
	for case: Vector2i in sol:
		numeros[case] = numeros.size()
		route.add_point(numeros[case], sol[case])
	for case: Vector2i in sol:
		var plein := true
		if [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].any(func(v: Vector2i) -> bool: return not sol.has(case + v)):
			route.set_point_weight_scale(numeros[case], 1.0 + BORD_COUTE)
		for vers: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			var autre := case + vers
			if sol.has(autre) and (vers.x == 0 or vers.y == 0 or sol.has(case + Vector2i(vers.x, 0)) and sol.has(case + Vector2i(0, vers.y))):
				route.connect_points(numeros[case], numeros[autre])
		for vers: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			plein = plein and sol.has(case + vers)
		if not plein and (minces or _assez_large(sol, case)):
			bords.append(case)
	var depart := _la_plus_proche(sol, ici - milieu)
	var fin := _la_plus_proche(sol, but - milieu)
	if depart == Vector2i.MAX or fin == Vector2i.MAX:
		return
	var saut := OutilsJoueur.plus_long_saut(_mains.joueur())
	var avant := 0.0
	for portee: float in [minf(SAUT_SUR_M, saut - MARGE_M), saut - MARGE_M, saut + MARGE_M]:
		if portee > 0.0:
			for i in bords.size():
				for j in range(i + 1, bords.size()):
					var loin := Vector2(bords[i] - bords[j]).length_squared()
					if loin >= 3.6 and loin <= portee * portee and loin > avant * avant:
						route.connect_points(numeros[bords[i]], numeros[bords[j]])
		avant = portee
		var chemin := route.get_point_path(numeros[depart], numeros[fin])
		if not chemin.is_empty():
			_route.assign(chemin)
			_mains.noter("route vers l'arche : %d cases, %d saut(s) de %.1f m au plus, de %s à %s%s" % [_route.size(), _compter_les_sauts(), portee,
				ici.round(), but.round(), ", par des éclats de sol" if minces else ""])
			return
	if not minces:
		_tracer(ici, but, true)
		return
	if _temps - _dit_a > 10.0:
		_dit_a = _temps
		_mains.noter("aucune route vers l'arche, même d'un saut de %.1f m, de %s à %s" % [saut + MARGE_M, ici.round(), but.round()])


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
