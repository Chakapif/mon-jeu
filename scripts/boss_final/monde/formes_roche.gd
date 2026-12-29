extends RefCounted
## =============================================================================
## formes_roche.gd — Des dalles de roche au bord cassé, calculées au lancement
## =============================================================================
## Pour ce que les règles d'un combat font naître à une taille donnée (pierres, dalles
## et îles du lac de lave). Le contour suit la règle à quelques centimètres près : on
## marche sur ce que l'on voit. Les grandes formes fixes viennent de fichiers .glb.
## Couleur des sommets : rouge = ombre des creux (roche.gdshader) ; le vert reste à 1, la
## chaleur de chaque exemplaire le multiplie.


## Une dalle ronde de [param rayon], dessus à y = 0, qui descend à -[param epaisseur].
## [param ecart] : de combien le bord s'écarte du cercle, en part du rayon.
static func dalle(rayon: float, epaisseur: float, graine: int, cotes := 40, ecart := 0.06, bosses := 0.05) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = graine
	bruit.frequency = 1.0
	# [part du rayon, descente en part de l'épaisseur, ombre]
	var tours := [[0.0, 0.0, 1.0], [0.35, 0.0, 1.0], [0.66, 0.0, 1.0], [0.88, 0.0, 1.0], [0.97, 0.03, 0.95],
		[1.0, 0.16, 0.8], [1.03, 0.45, 0.6], [1.0, 1.0, 0.45]]
	var points := PackedVector3Array()
	var ombres := PackedColorArray()
	var indices := PackedInt32Array()
	for t in tours.size():
		for k in cotes:
			var angle := TAU * k / cotes
			var sens := Vector2.from_angle(angle)
			var r: float = rayon * tours[t][0]
			# De grandes cassures, puis des petites.
			var bord := bruit.get_noise_2d(sens.x * 1.6, sens.y * 1.6) + 0.5 * bruit.get_noise_2d(sens.x * 5.0, sens.y * 5.0)
			r *= 1.0 + ecart * bord * smoothstep(0.5, 1.0, tours[t][0]) * 1.4
			var y: float = -epaisseur * tours[t][1]
			if t < 5:
				y += bosses * (bruit.get_noise_2d(sens.x * r * 0.9 + 40.0, sens.y * r * 0.9) - 0.15)
			points.append(Vector3(sens.x * r, y, sens.y * r))
			ombres.append(Color(tours[t][2], 1.0, 1.0))
			if t > 0:
				var a := (t - 1) * cotes + k
				var b := (t - 1) * cotes + (k + 1) % cotes
				var c := t * cotes + k
				var d := t * cotes + (k + 1) % cotes
				indices.append_array([a, c, b, b, c, d])
	return _maillage(points, ombres, indices)


## Une île au contour exact de [param polygone] (x, z), dessus vers y = [param haut].
static func ile(polygone: PackedVector2Array, haut: float, epaisseur: float, graine: int) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = graine
	bruit.frequency = 0.5
	var boite := Rect2(polygone[0], Vector2.ZERO)
	for p in polygone:
		boite = boite.expand(p)
	var plats := PackedVector2Array(polygone)
	var dedans := Geometry2D.offset_polygon(polygone, -0.55, Geometry2D.JOIN_ROUND)
	var x := boite.position.x
	while x < boite.end.x:
		var z := boite.position.y
		while z < boite.end.y:
			var p := Vector2(x, z) + Vector2(bruit.get_noise_2d(x * 7.0, z), bruit.get_noise_2d(z, x * 7.0)) * 0.5
			if dedans.any(func(q: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, q)):
				plats.append(p)
			z += 1.0
		x += 1.0
	var points := PackedVector3Array()
	var ombres := PackedColorArray()
	var n := polygone.size()
	for i in plats.size():
		points.append(Vector3(plats[i].x, haut + (-0.05 if i < n else 0.07 * bruit.get_noise_2d(plats[i].x, plats[i].y)), plats[i].y))
		ombres.append(Color(0.7 if i < n else 1.0, 1.0, 1.0))
	var indices := PackedInt32Array()
	var triangles := Geometry2D.triangulate_delaunay(plats)
	for i in range(0, triangles.size(), 3):
		var a := plats[triangles[i]]
		var b := plats[triangles[i + 1]]
		var c := plats[triangles[i + 2]]
		# Delaunay remplit aussi les creux du contour : ils ne sont pas dans l'île.
		if not Geometry2D.is_point_in_polygon((a + b + c) / 3.0, polygone):
			continue
		if (b - a).cross(c - a) > 0.0:
			indices.append_array([triangles[i], triangles[i + 1], triangles[i + 2]])
		else:
			indices.append_array([triangles[i], triangles[i + 2], triangles[i + 1]])
	# Le flanc, jusque sous la lave.
	var sens := 1 if not Geometry2D.is_polygon_clockwise(polygone) else -1
	var base := points.size()
	for p in polygone:
		points.append(Vector3(p.x, haut - 0.05, p.y))
		points.append(Vector3(p.x, haut - epaisseur, p.y))
		ombres.append(Color(0.7, 1.0, 1.0))
		ombres.append(Color(0.4, 1.0, 1.0))
	for i in n:
		var a := base + i * 2
		var b := base + (i + 1) % n * 2
		if sens > 0:
			indices.append_array([a, a + 1, b, b, a + 1, b + 1])
		else:
			indices.append_array([a, b, a + 1, b, b + 1, a + 1])
	return _maillage(points, ombres, indices)


static func _maillage(points: PackedVector3Array, ombres: PackedColorArray, indices: PackedInt32Array) -> ArrayMesh:
	var maillage := ArrayMesh.new()
	if indices.is_empty():
		return maillage
	var tableau := []
	tableau.resize(Mesh.ARRAY_MAX)
	tableau[Mesh.ARRAY_VERTEX] = points
	tableau[Mesh.ARRAY_COLOR] = ombres
	tableau[Mesh.ARRAY_INDEX] = indices
	var outil := SurfaceTool.new()
	outil.create_from_arrays(tableau)
	outil.generate_normals()
	return outil.commit(maillage)
