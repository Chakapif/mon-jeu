extends RefCounted
## =============================================================================
## roche.gd — Des pics et des blocs de roche brisée, tous différents
## =============================================================================
## Un pic : une lame à facettes, tordue, haute de 1, avec des éclats à son pied. Chaque
## face sait où est son milieu (CUSTOM0.xyz) et a son tirage (CUSTOM0.w) : le shader peut
## la détacher. La matière est à part : les mêmes formes servent à toute autre roche.

const FORMES := 4  # assez pour ne pas voir qu'elles se répètent
const SOUS_LE_SOL := -0.35  # la roche vient de plus bas que le sol
static var _formes := {}
static var _bouts := {}


## [param eclats] : combien de petites lames autour de la grande.
static func pic(graine: int, eclats := 3) -> ArrayMesh:
	var cle := Vector2i(graine, eclats)
	if _formes.has(cle):
		return _formes[cle]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine * 7919 + 11
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	outil.set_smooth_group(-1)  # des facettes nettes
	_lame(outil, hasard, Transform3D.IDENTITY, 1.0, 0.125)
	var tour := hasard.randf() * TAU
	for i in eclats:
		var angle := tour + TAU * i / eclats + hasard.randf_range(-0.5, 0.5)
		var dehors := Vector3(cos(angle), 0.0, sin(angle))
		var penche := Basis(Vector3.UP.cross(dehors).normalized(), hasard.randf_range(0.25, 0.6))
		_lame(outil, hasard, Transform3D(penche, dehors * 0.1), hasard.randf_range(0.28, 0.62), hasard.randf_range(0.055, 0.085))
	outil.generate_normals()
	_formes[cle] = outil.commit()
	return _formes[cle]


## Les points de ce pic qui vont le plus loin de côté, au-dessus du sol, et sa pointe : de quoi
## vérifier vite qu'il tient dans une zone, même penché.
static func bouts(graine: int, eclats := 3) -> PackedVector3Array:
	var cle := Vector2i(graine, eclats)
	if not _bouts.has(cle):
		var trouves := PackedVector3Array()
		var sommets: PackedVector3Array = pic(graine, eclats).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in 12:
			var sens := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.0)
			var mieux := Vector3.ZERO
			for sommet in sommets:
				if sommet.y >= 0.0 and sommet.dot(sens) > mieux.dot(sens):
					mieux = sommet
			trouves.append(mieux)
		# Sa pointe : au repos elle ne va nulle part, mais c'est elle qui sort quand il penche.
		var pointe := Vector3.ZERO
		for sommet in sommets:
			if sommet.y > pointe.y:
				pointe = sommet
		trouves.append(pointe)
		_bouts[cle] = trouves
	return _bouts[cle]


## Un bloc trapu à facettes, large de 1 environ, centré : une pierre arrachée à la dalle.
static func bloc(graine: int) -> ArrayMesh:
	var cle := Vector2i(graine, -1)
	if _formes.has(cle):
		return _formes[cle]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine * 5449 + 3
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	outil.set_smooth_group(-1)
	var cotes := hasard.randi_range(5, 7)
	var tourne := hasard.randf() * TAU
	var anneaux := []
	# Plus large en haut : le dessus vient de la dalle, le dessous a cassé.
	for etage: Vector2 in [Vector2(0.24, 0.5), Vector2(0.02, 0.52), Vector2(-0.26, 0.3)]:
		var anneau := []
		for i in cotes:
			var angle := tourne + TAU * (i + hasard.randf_range(-0.25, 0.25)) / cotes
			var r := etage.y * hasard.randf_range(0.75, 1.15)
			anneau.append(Vector3(cos(angle) * r, etage.x + hasard.randf_range(-0.05, 0.05), sin(angle) * r))
		anneaux.append(anneau)
	var dessus := Vector3(0.0, 0.27, 0.0)
	var dessous := Vector3(hasard.randf_range(-0.12, 0.12), -0.42, hasard.randf_range(-0.12, 0.12))
	for i in cotes:
		var j := (i + 1) % cotes
		_face(outil, hasard, [dessus, anneaux[0][i], anneaux[0][j]])
		for e in 2:
			_face(outil, hasard, [anneaux[e][i], anneaux[e + 1][i], anneaux[e][j]])
			_face(outil, hasard, [anneaux[e][j], anneaux[e + 1][i], anneaux[e + 1][j]])
		_face(outil, hasard, [anneaux[2][i], dessous, anneaux[2][j]])
	outil.generate_normals()
	_formes[cle] = outil.commit()
	return _formes[cle]


## Un bout de dalle épais, large de 1 environ, déjà cassé en trois ou quatre morceaux qui se
## touchent : son dessus est à 0, le dessous a cassé de travers. CUSTOM0.xyz : le milieu de son
## morceau. UV.x : distance à l'arête du dessus.
static func dalle(graine: int) -> ArrayMesh:
	var cle := Vector2i(graine, -2)
	if _formes.has(cle):
		return _formes[cle]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine * 6133 + 7
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	outil.set_smooth_group(-1)
	var tour := PackedVector2Array()
	var cotes := hasard.randi_range(5, 7)
	for i in cotes:
		tour.append(Vector2.from_angle(TAU * (i + hasard.randf_range(-0.3, 0.3)) / cotes) * hasard.randf_range(0.38, 0.5))
	var angle := hasard.randf() * PI
	for moitie in _fendre(tour, hasard, angle):
		for morceau in _fendre(moitie, hasard, angle + hasard.randf_range(1.1, 2.0)):
			_un_morceau(outil, hasard, morceau, tour)
	outil.generate_normals()
	_formes[cle] = outil.commit()
	return _formes[cle]


# Ce polygone cassé en deux par une ligne brisée qui passe près de son milieu.
static func _fendre(polygone: PackedVector2Array, hasard: RandomNumberGenerator, angle: float) -> Array[PackedVector2Array]:
	var milieu := Vector2.ZERO
	for point in polygone:
		milieu += point / polygone.size()
	var sens := Vector2.from_angle(angle)
	var travers := sens.orthogonal()
	var lame := PackedVector2Array([milieu + sens * 2.0 + travers * 2.0, milieu - sens * 2.0 + travers * 2.0, milieu - sens * 2.0])
	for place: float in [-0.16, 0.02, 0.18]:
		lame.append(milieu + sens * (place + hasard.randf_range(-0.05, 0.05)) + travers * hasard.randf_range(-0.06, 0.06))
	lame.append(milieu + sens * 2.0)
	var deux := Geometry2D.intersect_polygons(polygone, lame)
	deux.append_array(Geometry2D.clip_polygons(polygone, lame))
	return deux


static func _un_morceau(outil: SurfaceTool, hasard: RandomNumberGenerator, contour: PackedVector2Array, tour: PackedVector2Array) -> void:
	var milieu := Vector2.ZERO
	var aire := 0.0
	for i in contour.size():
		milieu += contour[i] / contour.size()
		aire += contour[i].cross(contour[(i + 1) % contour.size()])
	if aire < 0.0:  # toutes dans le même sens, sinon ses faces regarderaient dedans
		contour.reverse()
	var dessous := PackedVector3Array()
	for point in contour:
		var bas := point.lerp(milieu, hasard.randf_range(0.0, 0.3))
		dessous.append(Vector3(bas.x, -hasard.randf_range(0.14, 0.26), bas.y))
	var fond := Vector3(milieu.x, -0.2, milieu.y)
	var noyau := Vector3(milieu.x, -0.1, milieu.y)
	for i in contour.size():
		var j := (i + 1) % contour.size()
		var a := Vector3(contour[i].x, 0.0, contour[i].y)
		var b := Vector3(contour[j].x, 0.0, contour[j].y)
		var bord_a := _jusqu_au_tour(contour[i], tour)
		var bord_b := _jusqu_au_tour(contour[j], tour)
		for face: Array in [
				[[Vector3(milieu.x, 0.0, milieu.y), _jusqu_au_tour(milieu, tour)], [a, bord_a], [b, bord_b]],
				[[a, bord_a], [dessous[i], bord_a - dessous[i].y], [b, bord_b]],
				[[b, bord_b], [dessous[i], bord_a - dessous[i].y], [dessous[j], bord_b - dessous[j].y]],
				[[dessous[i], 1.0], [fond, 1.0], [dessous[j], 1.0]]]:
			var tirage := Color(noyau.x, noyau.y, noyau.z, hasard.randf())
			for coin: Array in face:
				outil.set_custom(0, tirage)
				outil.set_uv(Vector2(coin[1], 0.0))
				outil.add_vertex(coin[0])


static func _jusqu_au_tour(point: Vector2, tour: PackedVector2Array) -> float:
	var pres := INF
	for i in tour.size():
		pres = minf(pres, point.distance_to(Geometry2D.get_closest_point_to_segment(point, tour[i], tour[(i + 1) % tour.size()])))
	return pres


static func _lame(outil: SurfaceTool, hasard: RandomNumberGenerator, ou: Transform3D, haut: float, large: float) -> void:
	var cotes := hasard.randi_range(4, 6)
	var rayons := []
	for i in cotes:
		rayons.append(hasard.randf_range(0.55, 1.25))
	var anneaux := []
	var glisse := Vector3.ZERO
	var tourne := hasard.randf() * TAU
	for etage: Vector2 in [Vector2(SOUS_LE_SOL, 1.5), Vector2(0.0, 1.0), Vector2(0.3, 0.8), Vector2(0.58, 0.52), Vector2(0.82, 0.24)]:
		if etage.x > 0.0:  # elle dévie d'un étage à l'autre
			glisse += Vector3(hasard.randf_range(-1, 1), 0.0, hasard.randf_range(-1, 1)) * large * 0.4
		var anneau := []
		for i in cotes:
			var angle := tourne + TAU * i / cotes
			var r: float = large * etage.y * rayons[i] * hasard.randf_range(0.8, 1.2)
			var h := (etage.x + (hasard.randf_range(-0.05, 0.05) if etage.x > 0.0 else 0.0)) * haut
			anneau.append(ou * (Vector3(cos(angle) * r, h, sin(angle) * r) + glisse))
		anneaux.append(anneau)
	# La pointe : décalée, comme une pierre qui a cassé net.
	var pointe := ou * (glisse + Vector3(hasard.randf_range(-1, 1), 0.0, hasard.randf_range(-1, 1)) * large * 0.3 + Vector3.UP * haut)
	for e in anneaux.size():
		for i in cotes:
			var j := (i + 1) % cotes
			if e == anneaux.size() - 1:
				_face(outil, hasard, [anneaux[e][i], pointe, anneaux[e][j]])
			else:
				_face(outil, hasard, [anneaux[e][i], anneaux[e + 1][i], anneaux[e][j]])
				_face(outil, hasard, [anneaux[e][j], anneaux[e + 1][i], anneaux[e + 1][j]])


static func _face(outil: SurfaceTool, hasard: RandomNumberGenerator, points: Array) -> void:
	var milieu: Vector3 = (points[0] + points[1] + points[2]) / 3.0
	var tirage := Color(milieu.x, milieu.y, milieu.z, hasard.randf())
	for point: Vector3 in points:
		outil.set_custom(0, tirage)
		outil.set_uv(Vector2(point.x + point.z, point.y))
		outil.add_vertex(point)
