extends RefCounted
## =============================================================================
## arche_chateau.gd — Perce un pan droit du château et pose une arche de pierre
## =============================================================================
## Pour les portes de côté : le trou dans le modèle, la pierre dans l'épaisseur, les
## claveaux et les montants sur les deux faces. Le modèle du château ne change pas :
## le pan reçoit une copie découpée, sur cette carte seulement.
## Les collisions sont à part (mur_cassable.gd les recompose avec les brèches).

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const ROCHE := preload("res://assets/matieres/roche.webp")
const RELIEF := preload("res://assets/matieres/roche_relief.webp")
const DEMI_MUR := 0.94     # m, de l'axe du pan à une face
const SAILLIE := 0.17      # m, dont les pierres de l'arche dépassent du mur
const ANNEAU := 0.52       # m, hauteur d'un claveau
const CLAVEAUX := 9        # impair : une clé au milieu
const ASSISE := 0.46       # m, hauteur visée d'une pierre des montants
const JOINT := 0.014       # m
const BISEAU := 0.035      # m


## Le trou : montants droits, puis un demi-cercle. Dans le plan du pan, de gauche à
## droite, le sol à 0.
static func contour(x: float, ouverture: Vector2, segments := 16) -> PackedVector2Array:
	var rayon := ouverture.x / 2.0
	var naissance := ouverture.y - rayon
	var points := PackedVector2Array([Vector2(x - rayon, 0.0)])
	for i in segments + 1:
		var angle := PI - PI * i / segments
		points.append(Vector2(x + cos(angle) * rayon, naissance + sin(angle) * rayon))
	points.append(Vector2(x + rayon, 0.0))
	return points


## Le volume à retirer du modèle du pan. [param vers] : du repère du pan au sien.
static func volume(x: float, ouverture: Vector2, vers: Transform3D) -> Array:
	var points := PackedVector3Array()
	for point in contour(x, ouverture):
		points.append(Vector3(point.x, point.y if point.y > 0.0 else -0.6, 0.0))
	return Decoupe.prisme(points, Vector3.BACK, -DEMI_MUR - 0.3, DEMI_MUR + 0.3, vers)


## Tout ce qui se pose autour du trou, à ajouter au pan.
static func construire(x: float, ouverture: Vector2) -> Node3D:
	var arche := Node3D.new()
	arche.name = "Arche"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_epaisseur(st, contour(x, ouverture))
	for face: float in [-1.0, 1.0]:
		_claveaux(st, x, ouverture, face)
		_montants(st, x, ouverture, face)
	var pierres := MeshInstance3D.new()
	pierres.name = "Pierres"
	pierres.mesh = st.commit()
	pierres.material_override = _roche()
	arche.add_child(pierres)
	return arche


static func _roche() -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = ROCHE
	matiere.albedo_color = Color(0.92, 1.05, 1.3)
	matiere.normal_enabled = true
	matiere.normal_texture = RELIEF
	matiere.roughness = 0.95
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE / 2.6
	return matiere


# La pierre vue en passant la porte.
static func _epaisseur(st: SurfaceTool, points: PackedVector2Array) -> void:
	var z := DEMI_MUR + SAILLIE - BISEAU
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var normale := Vector3(b.y - a.y, a.x - b.x, 0.0).normalized()
		_quad(st, Vector3(a.x, a.y, -z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(b.x, b.y, -z), normale)


static func _claveaux(st: SurfaceTool, x: float, ouverture: Vector2, face: float) -> void:
	var rayon := ouverture.x / 2.0
	var centre := Vector2(x, ouverture.y - rayon)
	for i in CLAVEAUX:
		var cle := i == CLAVEAUX / 2
		var haut := ANNEAU + (0.16 if cle else 0.05 * float(i % 2))
		var a := PI - PI * i / CLAVEAUX - JOINT / rayon
		var b := PI - PI * (i + 1) / CLAVEAUX + JOINT / rayon
		var u := Vector2(cos(a), sin(a))
		var v := Vector2(cos(b), sin(b))
		_bloc(st, PackedVector2Array([centre + u * rayon, centre + u * (rayon + haut),
			centre + v * (rayon + haut), centre + v * rayon]), face, SAILLIE + (0.06 if cle else 0.0))


static func _montants(st: SurfaceTool, x: float, ouverture: Vector2, face: float) -> void:
	var rayon := ouverture.x / 2.0
	var haut := ouverture.y - rayon
	var nombre := maxi(roundi(haut / ASSISE), 1)
	for cote: float in [-1.0, 1.0]:
		for i in nombre:
			var large := 0.66 if i % 2 == 0 else 0.46
			var bas := -0.4 if i == 0 else haut * i / nombre + JOINT
			var dessus := haut * (i + 1) / nombre - JOINT
			var dedans := x + cote * rayon
			var dehors := x + cote * (rayon + large)
			_bloc(st, PackedVector2Array([Vector2(dedans, bas), Vector2(dedans, dessus),
				Vector2(dehors, dessus), Vector2(dehors, bas)]), face, SAILLIE)


# Une pierre taillée : quatre coins sur la face du mur, le devant biseauté.
static func _bloc(st: SurfaceTool, coins: PackedVector2Array, face: float, saillie: float) -> void:
	var milieu := Vector2.ZERO
	for coin in coins:
		milieu += coin / 4.0
	var fond := face * (DEMI_MUR - 0.05)
	var arete := face * (DEMI_MUR + saillie - BISEAU)
	var devant := face * (DEMI_MUR + saillie)
	var rentres := PackedVector2Array()
	for coin in coins:
		rentres.append(coin + (milieu - coin).limit_length(BISEAU * 1.5))
	for i in 4:
		var a := coins[i]
		var b := coins[(i + 1) % 4]
		var c := rentres[(i + 1) % 4]
		var d := rentres[i]
		var dehors := ((a + b) / 2.0 - milieu).normalized()
		var normale := Vector3(b.y - a.y, a.x - b.x, 0.0).normalized()
		if Vector2(normale.x, normale.y).dot(dehors) < 0.0:
			normale = -normale
		_quad(st, Vector3(a.x, a.y, fond), Vector3(b.x, b.y, fond), Vector3(b.x, b.y, arete), Vector3(a.x, a.y, arete), normale)
		_quad(st, Vector3(a.x, a.y, arete), Vector3(b.x, b.y, arete), Vector3(c.x, c.y, devant), Vector3(d.x, d.y, devant),
			(normale + Vector3(0.0, 0.0, face)).normalized())
	_quad(st, Vector3(rentres[0].x, rentres[0].y, devant), Vector3(rentres[1].x, rentres[1].y, devant),
		Vector3(rentres[2].x, rentres[2].y, devant), Vector3(rentres[3].x, rentres[3].y, devant), Vector3(0.0, 0.0, face))


# Les triangles tournent dans le sens des aiguilles, vus du côté de [param normale].
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normale: Vector3) -> void:
	var points := [a, b, c, a, c, d]
	if (b - a).cross(c - a).dot(normale) > 0.0:
		points = [a, c, b, a, d, c]
	st.set_normal(normale)
	for point: Vector3 in points:
		st.add_vertex(point)
