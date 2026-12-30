extends RefCounted
## =============================================================================
## pavage.gd — Un disque de pierre découpé en morceaux irréguliers
## =============================================================================
##   var pavage := Pavage.new(30.0, {"taille_m": 1.5, "graine": 7})
##   pavage.morceaux    # un polygone par morceau, à plat (x, z), autour de l'origine
##   pavage.voisins     # pour chaque morceau, ceux qui le touchent, par un côté ou par un coin
##   pavage.derriere    # pour chaque morceau et chacun de ses côtés, le morceau d'en face, ou -1
##
## Des cellules de Voronoï : chaque graine garde le sol le plus proche d'elle. Godot donne la
## triangulation de Delaunay (Geometry2D) ; les cellules s'en déduisent, puis leurs côtés sont
## tordus. Deux voisins ont exactement les mêmes points sur leur côté commun, et le milieu d'un
## morceau (la moyenne de ses points) voit tous ses coins. Même graine : même pavage.
## Le tour suit les morceaux : ce n'est plus un cercle.
##
## Réglages : « taille_m », l'écart moyen entre deux graines ; « graine » ; « desordre », de 0
## (un nid d'abeille) à 0.5 ; « absents » et « doubles », les parts de graines retirées et
## ajoutées, pour mélanger les tailles ; « tordu », la bosse d'un côté, en part de sa longueur.

const DEFAUTS := {"taille_m": 1.5, "graine": 7, "desordre": 0.42, "absents": 0.2, "doubles": 0.14, "tordu": 0.12}
const COURT := 0.14          # un côté plus court que ça (en part de la taille) disparaît
const PASSES := 8
const CREUX_M := 0.15         # sans_creux() : un creux moins profond est bouché

static var _connus := {}

var morceaux: Array[PackedVector2Array] = []
var voisins: Array[PackedInt32Array] = []
var derriere: Array[PackedInt32Array] = []
var aires := PackedFloat32Array()

var reglages := {}
var _hasard := RandomNumberGenerator.new()
var _graines := PackedVector2Array()
var _sommets := PackedVector2Array()      # un par triangle : le milieu de son cercle
var _garde := PackedInt32Array()          # triangle -> le sommet qui le remplace
var _cotes := {}                          # Vector2i(sommet, sommet), le petit d'abord -> ses points tordus
var _cellules := {}                       # graine -> ses sommets, dans l'ordre


## Le pavage de ce rayon et de ces réglages, calculé une seule fois : les deux dalles ont le même.
static func pour(rayon: float, les_reglages := {}) -> RefCounted:
	var cle := hash([rayon, DEFAUTS.merged(les_reglages, true)])
	if not _connus.has(cle):
		_connus.clear()  # un combat n'en demande qu'un
		_connus[cle] = new(rayon, les_reglages)
	return _connus[cle]


func _init(rayon: float, les_reglages := {}) -> void:
	reglages = DEFAUTS.merged(les_reglages, true)
	_hasard.seed = hash([int(reglages["graine"]), "pavage"])
	_semer(rayon)
	_former_les_cellules(rayon)
	_tordre_les_cotes()
	_rendre()


func _semer(rayon: float) -> void:
	var taille: float = reglages["taille_m"]
	var ecart: float = float(reglages["desordre"]) * taille
	var demi := ceili(rayon / taille) + 3
	for z in range(-demi, demi + 1):
		for x in range(-demi, demi + 1):
			var ici := Vector2(x + 0.5 * posmod(z, 2), z * 0.92) * taille + _au_hasard(ecart)
			if _hasard.randf() < float(reglages["absents"]):
				continue
			_graines.append(ici)
			if _hasard.randf() < float(reglages["doubles"]):
				_graines.append(ici + _au_hasard(ecart))


func _au_hasard(ecart: float) -> Vector2:
	return Vector2(_hasard.randf_range(-ecart, ecart), _hasard.randf_range(-ecart, ecart))


func _former_les_cellules(rayon: float) -> void:
	var triangles := Geometry2D.triangulate_delaunay(_graines)
	var autour := {}                      # graine -> ses triangles
	var par_cote := {}                    # deux graines voisines -> les deux triangles
	for i in triangles.size() / 3:
		var coins := [triangles[i * 3], triangles[i * 3 + 1], triangles[i * 3 + 2]]
		_sommets.append(_milieu_du_cercle(_graines[coins[0]], _graines[coins[1]], _graines[coins[2]]))
		_garde.append(i)
		for j in 3:
			autour.get_or_add(coins[j], []).append(i)
			par_cote.get_or_add(_paire(coins[j], coins[(j + 1) % 3]), []).append(i)
	_effacer_les_cotes_courts(par_cote.values())
	for graine: int in autour:
		var ici := _graines[graine]
		if ici.length() > rayon + float(reglages["taille_m"]):
			continue                      # le tour de la triangulation n'a pas de vraies cellules
		# Une cellule contient sa graine et elle est convexe : ses sommets se rangent par angle.
		var siens: Array = autour[graine]
		siens.sort_custom(func(a: int, b: int) -> bool: return (_sommets[a] - ici).angle() < (_sommets[b] - ici).angle())
		var tour := PackedInt32Array()
		for triangle: int in siens:
			var sommet := _racine(triangle)
			if tour.is_empty() or (tour[-1] != sommet and tour[0] != sommet):
				tour.append(sommet)
		# Le milieu dans le disque : autant de sol en plus qu'en moins. Mais aucune longue pointe.
		if tour.size() >= 3 and _moyenne(tour).length() < rayon and _plus_loin(tour) < rayon + float(reglages["taille_m"]):
			_cellules[graine] = tour


func _plus_loin(tour: PackedInt32Array) -> float:
	var loin := 0.0
	for sommet in tour:
		loin = maxf(loin, _sommets[sommet].length())
	return loin


# Deux sommets presque au même endroit n'en font plus qu'un, pour toutes les cellules à la fois.
func _effacer_les_cotes_courts(cotes: Array) -> void:
	var court: float = COURT * float(reglages["taille_m"])
	for cote: Array in cotes:
		if cote.size() < 2:
			continue
		var a := _racine(cote[0])
		var b := _racine(cote[1])
		if a != b and _sommets[a].distance_to(_sommets[b]) < court:
			_garde[maxi(a, b)] = mini(a, b)


func _racine(triangle: int) -> int:
	while _garde[triangle] != triangle:
		triangle = _garde[triangle]
	return triangle


func _tordre_les_cotes() -> void:
	var de_qui := {}
	for graine: int in _cellules:
		var tour: PackedInt32Array = _cellules[graine]
		for i in tour.size():
			de_qui.get_or_add(_paire(tour[i], tour[(i + 1) % tour.size()]), []).append(graine)
	for cote: Vector2i in de_qui:
		_cotes[cote] = _tordre(_sommets[cote.x], _sommets[cote.y])
	# Un côté trop tordu cacherait un coin au milieu du morceau : il redevient droit.
	for passe in PASSES:
		var rates := _cellules.keys().filter(func(graine: int) -> bool: return not _se_voit_en_entier(_polygone(_cellules[graine])))
		if rates.is_empty():
			break
		for graine: int in rates:
			var tour: PackedInt32Array = _cellules[graine]
			for i in tour.size():
				var cote := _paire(tour[i], tour[(i + 1) % tour.size()])
				var doux := PackedVector2Array()
				for point: Vector2 in _cotes[cote]:
					doux.append(point.lerp(Geometry2D.get_closest_point_to_segment(point, _sommets[cote.x], _sommets[cote.y]), 0.6))
				_cotes[cote] = doux


func _tordre(a: Vector2, b: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var long := a.distance_to(b)
	var combien := clampi(roundi(long / 0.45), 1, 5)
	var travers := (b - a).orthogonal().normalized() * long * float(reglages["tordu"])
	for i in combien:
		var part := (i + 1.0 + _hasard.randf_range(-0.3, 0.3)) / (combien + 1.0)
		points.append(a.lerp(b, part) + travers * _hasard.randf_range(-1.0, 1.0))
	return points


func _polygone(tour: PackedInt32Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in tour.size():
		var a := tour[i]
		var b := tour[(i + 1) % tour.size()]
		var milieu: PackedVector2Array = _cotes[_paire(a, b)].duplicate()
		if a > b:
			milieu.reverse()
		points.append(_sommets[a])
		points.append_array(milieu)
	return points


## Vrai si, de la moyenne de ses points, on voit tous les coins de ce polygone.
static func _se_voit_en_entier(points: PackedVector2Array) -> bool:
	var milieu := milieu_de(points)
	for i in points.size():
		if (points[i] - milieu).cross(points[(i + 1) % points.size()] - milieu) <= 0.0001:
			return false
	return true


## Des formes sans creux qui couvrent ce morceau, pour la physique : une, ou deux ou trois.
## Bouché d'un bloc, un creux porterait jusqu'à 50 cm au-dessus du vide : au-delà de CREUX_M,
## on coupe là, jusqu'au milieu, qui voit tous les coins.
static func sans_creux(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var coque := Geometry2D.convex_hull(points)
	var n := points.size()
	var coins := range(n).filter(func(i: int) -> bool: return points[i] in coque)
	var coupes := PackedInt32Array()      # le point le plus profond de chaque creux
	for c in coins.size():
		var fin: int = coins[(c + 1) % coins.size()]
		var a := points[coins[c]]
		var bord := points[fin] - a
		var fond := -1
		var profond := CREUX_M
		var i: int = (coins[c] + 1) % n
		while i != fin:
			var creux := absf(bord.cross(points[i] - a)) / maxf(bord.length(), 0.001)
			if creux > profond:
				profond = creux
				fond = i
			i = (i + 1) % n
		if fond >= 0:
			coupes.append(fond)
	if coupes.is_empty():
		return [coque]
	var milieu := milieu_de(points)
	if coupes.size() == 1:                # de part en part
		var vers := (points[coupes[0]] - milieu).normalized()
		var en_face := coupes[0]
		for i in n:
			if (points[i] - milieu).normalized().dot(vers) < (points[en_face] - milieu).normalized().dot(vers):
				en_face = i
		coupes.append(en_face)
	var parts: Array[PackedVector2Array] = []
	for c in coupes.size():
		var fin := coupes[(c + 1) % coupes.size()]
		var part := PackedVector2Array([milieu, points[fin]])
		var i := coupes[c]
		while i != fin:
			part.append(points[i])
			i = (i + 1) % n
		parts.append(Geometry2D.convex_hull(part))
	return parts


static func milieu_de(points: PackedVector2Array) -> Vector2:
	var somme := Vector2.ZERO
	for point in points:
		somme += point
	return somme / maxi(points.size(), 1)


func _rendre() -> void:
	var tours: Array[PackedInt32Array] = []
	var par_cote := {}
	var par_coin := {}
	for graine: int in _cellules:
		var tour: PackedInt32Array = _cellules[graine]
		for i in tour.size():
			par_cote.get_or_add(_paire(tour[i], tour[(i + 1) % tour.size()]), []).append(tours.size())
			par_coin.get_or_add(tour[i], []).append(tours.size())
		morceaux.append(_polygone(tour))
		aires.append(aire(morceaux[-1]))
		tours.append(tour)
	for moi in tours.size():
		var autour := {}
		var en_face := PackedInt32Array()
		var tour := tours[moi]
		for i in tour.size():
			for autre: int in par_coin[tour[i]]:
				if autre != moi:
					autour[autre] = true
			var cote := _paire(tour[i], tour[(i + 1) % tour.size()])
			var deux: Array = par_cote[cote]
			var lui: int = -1 if deux.size() < 2 else (deux[1] if deux[0] == moi else deux[0])
			for bout in (_cotes[cote] as PackedVector2Array).size() + 1:
				en_face.append(lui)
		voisins.append(PackedInt32Array(autour.keys()))
		derriere.append(en_face)


## Les groupes de morceaux qui se touchent encore, le plus grand (en surface) d'abord.
## [param debout] : morceau -> vrai s'il n'est pas tombé.
func groupes(debout: Callable) -> Array[PackedInt32Array]:
	var vus := {}
	var trouves := []                     # [surface, groupe]
	for depart in morceaux.size():
		if vus.has(depart) or not debout.call(depart):
			continue
		vus[depart] = true
		var groupe := PackedInt32Array([depart])
		var surface := 0.0
		var fait := 0
		while fait < groupe.size():
			for voisin in voisins[groupe[fait]]:
				if not vus.has(voisin) and debout.call(voisin):
					vus[voisin] = true
					groupe.append(voisin)
			surface += aires[groupe[fait]]
			fait += 1
		trouves.append([surface, groupe])
	trouves.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var tous: Array[PackedInt32Array] = []
	for trouve: Array in trouves:
		tous.append(trouve[1])
	return tous


static func aire(points: PackedVector2Array) -> float:
	var double := 0.0
	for i in points.size():
		double += points[i].cross(points[(i + 1) % points.size()])
	return absf(double) / 2.0


static func _paire(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func _moyenne(tour: PackedInt32Array) -> Vector2:
	var somme := Vector2.ZERO
	for sommet in tour:
		somme += _sommets[sommet]
	return somme / tour.size()


static func _milieu_du_cercle(a: Vector2, b: Vector2, c: Vector2) -> Vector2:
	var ab := b - a
	var ac := c - a
	var d := 2.0 * ab.cross(ac)
	if absf(d) < 0.000001:
		return (a + b + c) / 3.0
	return a + Vector2(ac.y * ab.length_squared() - ab.y * ac.length_squared(), ab.x * ac.length_squared() - ac.x * ab.length_squared()) / d
