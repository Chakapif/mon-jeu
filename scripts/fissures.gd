extends RefCounted
## =============================================================================
## fissures.gd — Des fentes sur les deux faces d'un mur
## =============================================================================
## Pour un mur du château (mur_cassable.gd) et un mur de la maison (maison_attaquee.gd).
## Fines, brisées, ramifiées, d'une largeur jamais égale : la lumière du mur les éclaire
## aussi. Le mur est vu de face : x le long, y en hauteur, son axe en z = 0.

const FISSURE := Color(0.2, 0.18, 0.155)  # le creux d'une fente, jamais noir
const ARETE := Color(0.78, 0.74, 0.68)     # son bord éclaté, plus clair que le mur


## Une fente part de chaque point de [param bord], sauf le premier et le dernier, dans la
## direction [param cap] (bord, rang) et sans sortir de [param bornes]. [param longueurs] : la
## plus courte et la plus longue (m). [param epaisseur] : de l'axe du mur à une face, selon la
## hauteur.
static func tracer(hasard: RandomNumberGenerator, bord: PackedVector2Array, cap: Callable, longueurs: Vector2,
		bornes: Rect2, epaisseur: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, bord.size() - 1):
		_fente(st, hasard, bord[i], float(cap.call(bord, i)) + hasard.randf_range(-0.3, 0.3),
			hasard.randf_range(longueurs.x, longueurs.y), hasard.randf_range(0.03, 0.06), 2, bornes, epaisseur)
	var piece := MeshInstance3D.new()
	piece.name = "Fissures"
	piece.mesh = st.commit()
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.vertex_color_is_srgb = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.roughness = 1.0
	matiere.metallic_specular = 0.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = matiere
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


## En éventail vers le bas, de gauche à droite.
static func eventail(bord: PackedVector2Array, i: int) -> float:
	return lerpf(-PI * 0.95, -PI * 0.05, float(i) / (bord.size() - 1))


# Une fente et ses branches. [param large] : au départ, en mètres ; elle s'affine jusqu'au bout.
static func _fente(st: SurfaceTool, hasard: RandomNumberGenerator, depart: Vector2, angle: float,
		longueur: float, large: float, branches: int, bornes: Rect2, epaisseur: Callable) -> void:
	var points := PackedVector2Array([depart])
	var largeurs := PackedFloat32Array([large])
	var fait := 0.0
	var cap := angle
	while fait < longueur:
		var pas := hasard.randf_range(0.07, 0.24)
		# Elle zigzague autour de sa direction, comme une pierre qui cède grain par grain.
		cap = lerpf(cap, angle, 0.5) + hasard.randf_range(-0.75, 0.75)
		var suite := points[-1] + Vector2(cos(cap), sin(cap)) * pas
		if not bornes.has_point(suite):
			break
		fait += pas
		points.append(suite)
		largeurs.append(maxf(large * (1.0 - fait / longueur) * hasard.randf_range(0.45, 1.3), 0.004))
		if branches > 0 and hasard.randf() < 0.16:
			var cote_branche := 1.0 if hasard.randf() < 0.5 else -1.0
			_fente(st, hasard, suite, cap + cote_branche * hasard.randf_range(0.5, 1.1),
				(longueur - fait) * hasard.randf_range(0.3, 0.7), largeurs[-1] * 0.7, branches - 1, bornes, epaisseur)
	if points.size() < 2:
		return
	# D'abord la pierre abîmée autour, puis l'arête éclatée du dessus, puis le creux.
	var efface := Color(FISSURE, 0.0)
	_ruban(st, points, largeurs, epaisseur, [-1.7, 0.0, 1.7], [efface, Color(FISSURE, 0.45), efface])
	_ruban(st, points, largeurs, epaisseur, [0.4, 1.0], [Color(ARETE, 0.6), Color(ARETE, 0.2)])
	var pente := Color(FISSURE.lightened(0.16), 0.75)  # ses bords descendent vers le fond
	_ruban(st, points, largeurs, epaisseur, [-0.55, 0.0, 0.55], [pente, Color(FISSURE, 0.95), pente])


# Un ruban le long de la fente, sur les deux faces du mur. [param crans] : ses lignes, en
# largeurs de fente, du bas vers le haut du mur ; [param couleurs] : une par ligne.
static func _ruban(st: SurfaceTool, points: PackedVector2Array, largeurs: PackedFloat32Array,
		epaisseur: Callable, crans: Array[float], couleurs: Array[Color]) -> void:
	var vers_le_haut := 1.0 if (points[-1] - points[0]).orthogonal().y >= 0.0 else -1.0
	var lignes: Array[PackedVector3Array] = []
	for k in points.size():
		var travers := (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).orthogonal().normalized()
		var ligne := PackedVector3Array()
		for cran in crans:
			var p := points[k] + travers * vers_le_haut * largeurs[k] * cran * _ebreche(points[k], cran)
			ligne.append(Vector3(p.x, p.y, float(epaisseur.call(p.y)) + 0.02))
		lignes.append(ligne)
	for face: float in [1.0, -1.0]:
		st.set_normal(Vector3(0, 0, face))
		for k in points.size() - 1:
			for b in crans.size() - 1:
				for coin: Vector2i in [Vector2i(0, b), Vector2i(0, b + 1), Vector2i(1, b + 1),
						Vector2i(0, b), Vector2i(1, b + 1), Vector2i(1, b)]:
					st.set_color(couleurs[coin.y])
					st.add_vertex(lignes[k + coin.x][coin.y] * Vector3(1, 1, face))


# Aucun bord n'est droit : chaque point s'écarte plus ou moins, toujours pareil au même endroit.
static func _ebreche(point: Vector2, cran: float) -> float:
	return 0.55 + 0.9 * fposmod(sin(point.x * 91.7 + point.y * 47.3 + signf(cran) * 5.1) * 437.5, 1.0)
