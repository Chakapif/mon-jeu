extends RefCounted
## =============================================================================
## sol_brise.gd — Découpe un sol en morceaux, comme une vitre cassée
## =============================================================================
## Reçoit des polygones convexes à plat (ceux de la dalle de Sauron, ou un rond) et rend
## deux maillages : la nappe, à peindre pendant l'annonce, et les blocs, qui s'envolent.
## Ce sont les mêmes morceaux : on voit d'avance où le sol va se fendre.
##
## Les morceaux sont des cellules de Voronoï. Pas d'extension : celles qui existent
## (VoronoiShatter, Smash the Mesh) découpent un objet en volume et font un corps
## physique par morceau ; ici, c'est un sol plat et un seul dessin.
## Rien ne touche à la scène avant maillage() : tout le reste peut tourner dans un fil.

const AIRE_MIN := 0.002  # m² : en dessous, un éclat est oublié
# Les cases autour d'une autre, les plus proches d'abord : elles donnent presque toute sa forme.
const VOISINES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2),
	Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(-1, 2), Vector2i(1, -2), Vector2i(-1, -2),
	Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]
const LOIN_M := 2.0  # au-delà, être plus loin du bord ne change plus rien à l'image


## Un morceau : [polygone, centre de sa cellule, tirage de 0 à 1, distances au bord].
## [param pas] : leur taille, en mètres. [param utile] : si ce morceau, d'après le milieu de sa
## cellule, vaut la peine d'être découpé ; pour une zone étroite en biais, loin de remplir son cadre.
static func decouper(sols: Array, pas: float, utile := Callable()) -> Array:
	var pieces := []
	for sol: PackedVector2Array in _sans_doublons(sols):
		var cadre := _cadre(sol)
		var de := Vector2i((cadre.position / pas).floor()) - Vector2i.ONE
		var a := Vector2i((cadre.end / pas).floor()) + Vector2i.ONE
		for x in range(de.x, a.x + 1):
			for y in range(de.y, a.y + 1):
				if utile.is_valid() and not utile.call(_germe(Vector2i(x, y), pas)):
					continue
				var cellule := _cellule(Vector2i(x, y), pas)
				if not cadre.intersects(_cadre(cellule)):
					continue
				for morceau: PackedVector2Array in Geometry2D.intersect_polygons(cellule, sol):
					if absf(_aire(morceau)) > AIRE_MIN:
						if _aire(morceau) < 0.0:
							morceau.reverse()
						pieces.append([morceau, _germe(Vector2i(x, y), pas), _tirage(Vector2i(x, y), 3),
							_distances(morceau, cellule)])
	return pieces


## Un sol déjà en morceaux (gestes/dalle.gd, morceaux_frappes()) : chacun reste entier. Des
## polygones simples, dont le milieu voit tous les coins ; deux voisins ont les mêmes points.
static func tels_quels(morceaux: Array) -> Array:
	var pieces := []
	for morceau: PackedVector2Array in morceaux:
		var points := morceau.duplicate()
		if _aire(points) < 0.0:
			points.reverse()
		var milieu := _milieu(points)
		pieces.append([points, milieu, fposmod(sin(milieu.dot(Vector2(127.1, 311.7))) * 43758.5453, 1.0), _distances(points, points)])
	return pieces


## Le contour de tous ces morceaux réunis : des boucles, trous compris. Un côté commun à deux
## voisins n'en fait pas partie.
static func contours(pieces: Array) -> Array[PackedVector2Array]:
	var cotes := {}
	for piece: Array in pieces:
		var points: PackedVector2Array = piece[0]
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			if not cotes.erase([b, a]):
				cotes[[a, b]] = true
	var suites := {}  # d'un point aux suivants
	for cote: Array in cotes:
		if not suites.has(cote[0]):
			suites[cote[0]] = []
		suites[cote[0]].append(cote[1])
	var boucles: Array[PackedVector2Array] = []
	while not suites.is_empty():
		var boucle := PackedVector2Array()
		var ici: Vector2 = suites.keys()[0]
		while suites.has(ici):
			boucle.append(ici)
			var suivant: Vector2 = suites[ici].pop_back()
			if suites[ici].is_empty():
				suites.erase(ici)
			ici = suivant
		if boucle.size() > 2:
			boucles.append(boucle)
	return boucles


## Mètres jusqu'à ce contour, au plus [constant LOIN_M], pour chaque point ; et la place, le
## long, du plus proche. Rend une fonction : point -> Vector2(mètres, place).
static func mesure_du_contour(boucles: Array[PackedVector2Array]) -> Callable:
	var cases := {}  # case de LOIN_M -> [[début, fin, place], ...]
	for boucle in boucles:
		var long := 0.0
		for i in boucle.size():
			var a := boucle[i]
			var b := boucle[(i + 1) % boucle.size()]
			var de := Vector2i(((a.min(b) - Vector2.ONE * LOIN_M) / LOIN_M).floor())
			var jusqu_a := Vector2i(((a.max(b) + Vector2.ONE * LOIN_M) / LOIN_M).floor())
			for x in range(de.x, jusqu_a.x + 1):
				for y in range(de.y, jusqu_a.y + 1):
					if not cases.has(Vector2i(x, y)):
						cases[Vector2i(x, y)] = []
					cases[Vector2i(x, y)].append([a, b, long])
			long += a.distance_to(b)
	return func(point: Vector2) -> Vector2:
		var mieux := Vector2(LOIN_M, 0.0)
		for cote: Array in cases.get(Vector2i((point / LOIN_M).floor()), []):
			var la := Geometry2D.get_closest_point_to_segment(point, cote[0], cote[1])
			if la.distance_to(point) < mieux.x:
				mieux = Vector2(la.distance_to(point), cote[2] + la.distance_to(cote[0]))
		return mieux


## Le maillage à plat de morceaux gardés entiers. UV comme nappe() ; UV2 : mètres jusqu'au
## contour, et place le long. [param dedans] : faux pour le sol qui reste, autour du trou.
static func nappe_entiere(pieces: Array, hauteur: float, boucles: Array[PackedVector2Array], dedans := true) -> Array:
	var au_contour := {}  # [début, fin] -> place le long
	for boucle in boucles:
		var long := 0.0
		for i in boucle.size():
			var suivant := boucle[(i + 1) % boucle.size()]
			au_contour[[boucle[i], suivant] if dedans else [suivant, boucle[i]]] = long
			long += boucle[i].distance_to(suivant)
	var mesure := mesure_du_contour(boucles)
	var sommets := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var signe := Vector2(1.0 if dedans else -1.0, 1.0)
	for piece: Array in pieces:
		var points: PackedVector2Array = piece[0]
		var bords: PackedFloat32Array = piece[3]
		var milieu := _milieu(points)
		var du_milieu: Vector2 = mesure.call(milieu)
		for i in points.size():
			var j := (i + 1) % points.size()
			var a := points[i]
			var b := points[j]
			var bouts := [[a, bords[i], mesure.call(a)], [b, bords[j], mesure.call(b)]]
			var centre := du_milieu
			if au_contour.has([a, b]):
				# Ce côté est le bord : la mesure est exacte d'un bout à l'autre.
				var long: float = au_contour[[a, b]]
				var large := a.distance_to(b)
				centre = Vector2(absf((b - a).normalized().cross(milieu - a)), long + large * 0.5)
				bouts[0][2] = Vector2(0.0, long)
				bouts[1][2] = Vector2(0.0, long + large)
			elif bouts[0][2].x < 0.001 and bouts[1][2].x < 0.001:
				# Les deux bouts touchent le bord, pas ce qui est entre eux.
				var entre := (a + b) * 0.5
				bouts.insert(1, [entre, 0.0, mesure.call(entre)])
			for n in bouts.size() - 1:
				for coin: Array in [[milieu, bords[points.size()], centre], bouts[n], bouts[n + 1]]:
					sommets.append(Vector3(coin[0].x, hauteur, coin[0].y))
					uv.append(Vector2(coin[1], piece[2]))
					uv2.append(coin[2] * signe)
	var tableaux := _tableaux(sommets, uv)
	tableaux[Mesh.ARRAY_TEX_UV2] = uv2
	return tableaux


## Le maillage à plat, à [param hauteur]. UV.x : distance au bord du morceau.
static func nappe(pieces: Array, hauteur: float) -> Array:
	var sommets := PackedVector3Array()
	var uv := PackedVector2Array()
	for piece: Array in pieces:
		var points: PackedVector2Array = piece[0]
		var bords: PackedFloat32Array = piece[3]
		var milieu := _milieu(points)
		for i in points.size():
			var j := (i + 1) % points.size()
			sommets.append(Vector3(milieu.x, hauteur, milieu.y))
			sommets.append(Vector3(points[i].x, hauteur, points[i].y))
			sommets.append(Vector3(points[j].x, hauteur, points[j].y))
			uv.append_array([Vector2(bords[points.size()], piece[2]), Vector2(bords[i], piece[2]), Vector2(bords[j], piece[2])])
	return _tableaux(sommets, uv)


## Les morceaux en volume. [param teinte] : Color, ou Callable(point) -> Color.
static func blocs(pieces: Array, epaisseur: float, teinte: Variant) -> Array:
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var couleurs := PackedColorArray()
	var centres := PackedFloat32Array()
	for piece: Array in pieces:
		var points: PackedVector2Array = piece[0]
		var bords: PackedFloat32Array = piece[3]
		var milieu := _milieu(points)
		var bas := -epaisseur * lerpf(0.35, 0.8, piece[2])
		var avant := sommets.size()
		for i in points.size():
			var j := (i + 1) % points.size()
			var p := Vector3(points[i].x, 0.0, points[i].y)
			var q := Vector3(points[j].x, 0.0, points[j].y)
			var sous := Vector3(0.0, bas, 0.0)
			# Le dessous rétrécit : un bloc arraché, pas une part de gâteau.
			var p_bas := p.lerp(Vector3(milieu.x, 0.0, milieu.y), 0.25) + sous
			var q_bas := q.lerp(Vector3(milieu.x, 0.0, milieu.y), 0.25) + sous
			sommets.append_array([Vector3(milieu.x, 0.0, milieu.y), p, q,
				p, p_bas, q, q, p_bas, q_bas,
				Vector3(milieu.x, bas, milieu.y), q_bas, p_bas])
			var cote := (q_bas - p).cross(p_bas - p).normalized()
			for n in 3:
				normales.append(Vector3.UP)
			for n in 6:
				normales.append(cote)
			for n in 3:
				normales.append(Vector3.DOWN)
			uv.append_array([Vector2(bords[points.size()], 0.0), Vector2(bords[i], 0.0), Vector2(bords[j], 0.0),
				Vector2(0.0, 1.0), Vector2(0.4, 1.0), Vector2(0.0, 1.0), Vector2(0.0, 1.0), Vector2(0.4, 1.0), Vector2(0.4, 1.0),
				Vector2(0.5, 1.0), Vector2(0.4, 1.0), Vector2(0.4, 1.0)])
		var couleur: Color = teinte.call(Vector3(milieu.x, 0.0, milieu.y)) if teinte is Callable else teinte
		for n in range(avant, sommets.size()):
			couleurs.append(couleur)
			uv2.append(Vector2(sommets[n].x + sommets[n].y, sommets[n].z))
			centres.append_array([piece[1].x, bas * 0.5, piece[1].y, piece[2]])
	var tableaux := _tableaux(sommets, uv)
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV2] = uv2
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	tableaux[Mesh.ARRAY_CUSTOM0] = centres
	return tableaux


## Des carrés debout sur le contour, une boucle après l'autre (UV.x = 1) et, si [param fentes], sur celui de
## chaque morceau (UV.x = 0). UV.y : hauteur, de 0 à 1. UV2.x : place le long du contour.
static func rideaux(pieces: Array, boucles: Array, fentes: bool) -> Array:
	var sommets := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var traits := []  # [début, fin, genre, place le long du contour]
	for tour: PackedVector2Array in boucles:
		var long := 0.0
		for i in tour.size():
			var suivant := tour[(i + 1) % tour.size()]
			traits.append([tour[i], suivant, 1.0, long])
			long += tour[i].distance_to(suivant)
	if fentes:
		for piece: Array in pieces:
			var points: PackedVector2Array = piece[0]
			for i in points.size():
				var j := (i + 1) % points.size()
				# Seulement là où deux morceaux se séparent, et une fois pour les deux.
				if piece[3][i] < 0.01 and piece[3][j] < 0.01 and points[i] < points[j]:
					traits.append([points[i], points[j], 0.0, 0.0])
	for t: Array in traits:
		for coin: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var point: Vector2 = t[0].lerp(t[1], coin.x)
			sommets.append(Vector3(point.x, 0.05, point.y))
			uv.append(Vector2(t[2], coin.y))
			uv2.append(Vector2(t[3] + t[0].distance_to(t[1]) * coin.x, 0.0))
	var tableaux := _tableaux(sommets, uv)
	tableaux[Mesh.ARRAY_TEX_UV2] = uv2
	return tableaux


## Une bande à plat juste au-dehors des contours, large de [param large]. UV2 : mètres jusqu'au
## bord, négatifs, et place le long, la même que celle de la nappe.
static func couronne(boucles: Array, large: float, hauteur: float) -> Array:
	var sommets := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for tour: PackedVector2Array in boucles:
		var sens := -1.0 if Geometry2D.is_polygon_clockwise(tour) else 1.0
		var vers := PackedVector2Array()  # le dehors, à chaque coin
		for i in tour.size():
			var avant := (tour[i] - tour[i - 1]).normalized().orthogonal() * sens
			var apres := (tour[(i + 1) % tour.size()] - tour[i]).normalized().orthogonal() * sens
			var milieu := (avant + apres).normalized()
			vers.append(milieu * large / maxf(milieu.dot(apres), 0.5))
		var long := 0.0
		for i in tour.size():
			var j := (i + 1) % tour.size()
			var suite := long + tour[i].distance_to(tour[j])
			var coins := [[tour[i], 0.0, long], [tour[j], 0.0, suite], [tour[i] + vers[i], -large, long], [tour[j] + vers[j], -large, suite]]
			for k: int in [0, 1, 2, 2, 1, 3]:
				sommets.append(Vector3(coins[k][0].x, hauteur, coins[k][0].y))
				uv.append(Vector2.ZERO)
				uv2.append(Vector2(coins[k][1], coins[k][2]))
			long = suite
	var tableaux := _tableaux(sommets, uv)
	tableaux[Mesh.ARRAY_TEX_UV2] = uv2
	return tableaux


## Le contour d'une zone, coin après coin.
static func contour(zone: Array) -> PackedVector2Array:
	var grand := 500.0
	var tour := PackedVector2Array([Vector2(-grand, -grand), Vector2(grand, -grand), Vector2(grand, grand), Vector2(-grand, grand)])
	for bord: Plane in zone:
		var normale := Vector2(bord.normal.x, bord.normal.z)
		tour = _couper(tour, normale * bord.d, normale)
	return tour


static func maillage(tableaux: Array) -> ArrayMesh:
	var forme := ArrayMesh.new()
	if tableaux[Mesh.ARRAY_VERTEX].is_empty():
		return forme
	var genre := 0
	if tableaux[Mesh.ARRAY_CUSTOM0] != null:
		genre = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux, [], {}, genre)
	return forme


static func _tableaux(sommets: PackedVector3Array, uv: PackedVector2Array) -> Array:
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_TEX_UV] = uv
	return tableaux


# --- Les cellules ----------------------------------------------------------------

# La cellule de cette case : les points plus près de son germe que de tout autre.
static func _cellule(case: Vector2i, pas: float) -> PackedVector2Array:
	var germe := _germe(case, pas)
	var grand := pas * 2.0
	var rayon := grand * 2.0
	var contour := PackedVector2Array([germe + Vector2(-grand, -grand), germe + Vector2(grand, -grand),
		germe + Vector2(grand, grand), germe + Vector2(-grand, grand)])
	for voisine in VOISINES:
		var autre := _germe(case + voisine, pas)
		if germe.distance_to(autre) > rayon * 2.0:
			continue  # trop loin pour couper quoi que ce soit
		contour = _couper(contour, (germe + autre) / 2.0, (autre - germe).normalized())
		rayon = 0.0
		for point in contour:
			rayon = maxf(rayon, germe.distance_to(point))
	return contour


# Toujours la même pour une case : deux zones voisines cassent le long des mêmes traits.
static func _germe(case: Vector2i, pas: float) -> Vector2:
	return (Vector2(case) + Vector2(0.12, 0.12) + Vector2(_tirage(case, 1), _tirage(case, 2)) * 0.76) * pas


# Le décalage de 14 met un morceau entier au centre des zones : sans lui, quatre fentes s'y croisaient.
static func _tirage(case: Vector2i, sorte: int) -> float:
	return fposmod(sin(case.x * 127.1 + (case.y + 14) * 311.7 + sorte * 74.7) * 43758.5453, 1.0)


# Garde le côté du polygone d'où part [param normale].
static func _couper(contour: PackedVector2Array, point: Vector2, normale: Vector2) -> PackedVector2Array:
	var garde := PackedVector2Array()
	for i in contour.size():
		var a := contour[i]
		var b := contour[(i + 1) % contour.size()]
		var da := (a - point).dot(normale)
		var db := (b - point).dot(normale)
		if da <= 0.0:
			garde.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			garde.append(a.lerp(b, da / (da - db)))
	return garde


# Distance de chaque coin au bord de la cellule entière, puis celle du milieu. Un trait
# de coupe entre deux sols n'est pas une fissure.
static func _distances(morceau: PackedVector2Array, cellule: PackedVector2Array) -> PackedFloat32Array:
	var distances := PackedFloat32Array()
	var points := morceau.duplicate()
	points.append(_milieu(morceau))
	for point in points:
		var pres := INF
		for i in cellule.size():
			var bord := Geometry2D.get_closest_point_to_segment(point, cellule[i], cellule[(i + 1) % cellule.size()])
			pres = minf(pres, point.distance_to(bord))
		distances.append(pres)
	return distances


# --- Les polygones ------------------------------------------------------------------

# Là où deux zones se croisent, le sol ne se dessine et ne casse qu'une fois.
static func _sans_doublons(sols: Array) -> Array:
	var gardes := []
	var cadres := []
	for sol: PackedVector3Array in sols:
		var plat := PackedVector2Array()
		for point in sol:
			plat.append(Vector2(point.x, point.z))
		if _aire(plat) < 0.0:
			plat.reverse()
		var restes := [plat]
		var cadre := _cadre(plat)
		for i in range(gardes.size()):
			if not cadre.intersects(cadres[i]):
				continue
			var suite := []
			for reste: PackedVector2Array in restes:
				if _se_touchent(reste, gardes[i]):
					suite.append_array(_enlever(reste, gardes[i]))
				else:
					suite.append(reste)
			restes = suite
		for reste: PackedVector2Array in restes:
			gardes.append(reste)
			cadres.append(_cadre(reste))
	return gardes


static func _se_touchent(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return Geometry2D.intersect_polygons(a, b).any(func(commun: PackedVector2Array) -> bool:
		return absf(_aire(commun)) > AIRE_MIN / 2.0)


# Ce qui dépasse de chaque bord, l'un après l'autre : chaque reste est encore convexe.
static func _enlever(sol: PackedVector2Array, trou: PackedVector2Array) -> Array:
	var restes := []
	for i in trou.size():
		var bord := trou[(i + 1) % trou.size()] - trou[i]
		if bord.length_squared() < 0.000001:
			continue
		var dehors := Vector2(bord.y, -bord.x).normalized()  # trou est dans le sens direct
		var depasse := _couper(sol, trou[i], -dehors)
		if absf(_aire(depasse)) > AIRE_MIN / 2.0:
			restes.append(depasse)
		sol = _couper(sol, trou[i], dehors)
	return restes


static func _aire(points: PackedVector2Array) -> float:
	var somme := 0.0
	for i in points.size():
		somme += points[i].cross(points[(i + 1) % points.size()])
	return somme / 2.0


static func _milieu(points: PackedVector2Array) -> Vector2:
	var somme := Vector2.ZERO
	for point in points:
		somme += point
	return somme / points.size()


static func _cadre(points: PackedVector2Array) -> Rect2:
	var cadre := Rect2(points[0], Vector2.ZERO)
	for point in points:
		cadre = cadre.expand(point)
	return cadre
