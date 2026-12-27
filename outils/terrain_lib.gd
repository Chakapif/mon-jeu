extends RefCounted
## Chargement : `const TerrainLib = preload("res://outils/terrain_lib.gd")`
## (pas de class_name : ce projet n'a pas de cache de classes globales en
## mode --script headless, le preload explicite est plus fiable).
## Bibliotheque partagee du pipeline de terrain (outils/).
##
## Toutes les fonctions de bruit, de couleur et de construction de maillage
## sont recopiees A L'IDENTIQUE de _tmp_terrain_A_gen.gd / _tmp_terrain_B_gen.gd
## (memes formules, meme ordre d'operations) : c'est ce qui garantit une
## reproduction bit-a-bit du terrain existant. Ne change rien ici sans relancer
## la preuve de non-regression (voir README_terrain.md).

const HALF := 250.0
const STEP := 2.5
const N := 201
const NC := 200
const EDGE_MOUNTAIN := 55.0
const WALL_POS := 245.0
const WALL_BOTTOM := -20.0
const WALL_TOP := 100.0
const MAX_SLOPE_DEG := 45.0  # seuil de franchissement du joueur -- jamais atteint ni depasse

# ---------------------------------------------------------------- bruit / maths (copie exacte)
static func hash01(ix: int, iz: int, seed: int) -> float:
	var n: int = (ix * 73856093) ^ (iz * 19349663) ^ (seed * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFFFF) / 16777215.0

static func vnoise(x: float, z: float, seed: int) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := hash01(ix, iz, seed)
	var b := hash01(ix + 1, iz, seed)
	var c := hash01(ix, iz + 1, seed)
	var d := hash01(ix + 1, iz + 1, seed)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)

static func fbm(x: float, z: float, freq: float, octaves: int, seed: int) -> float:
	var amp := 1.0
	var total := 0.0
	var norm := 0.0
	var f := freq
	for o in range(octaves):
		total += vnoise(x * f, z * f, seed + o * 17) * amp
		norm += amp
		amp *= 0.5
		f *= 2.03
	return total / norm

static func edge_dist(x: float, z: float) -> float:
	return minf(minf(x + HALF, HALF - x), minf(z + HALF, HALF - z))

static func vpos(ix: int, iz: int, h: float) -> Vector3:
	return Vector3(-HALF + float(ix) * STEP, h, -HALF + float(iz) * STEP)

## Courbe douce de 0 a 1 utilisee pour les berges (cf. _tmp_terrain_B_gen.gd : _rampe).
static func rampe(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * (0.6 + x * (1.8 - 1.4 * x))

static func hermite(p0: Vector2, p1: Vector2, m0: Vector2, m1: Vector2, u: float) -> Vector2:
	var u2 := u * u
	var u3 := u2 * u
	return p0 * (2.0 * u3 - 3.0 * u2 + 1.0) + m0 * (u3 - 2.0 * u2 + u) + p1 * (-2.0 * u3 + 3.0 * u2) + m1 * (u3 - u2)

# ---------------------------------------------------------------- couleurs par pente (copie exacte de _vertex_color)
static func vertex_color(x: float, z: float, y: float, normal: Vector3, near_water: bool, shore_t: float,
		palette: Dictionary) -> Color:
	var slope: float = sqrt(normal.x * normal.x + normal.z * normal.z) / maxf(normal.y, 0.001)
	var n1 := fbm(x, z, 0.018, 3, 606)
	var n2 := fbm(x, z, 0.11, 2, 707)
	var grass: Color = Color(0.33, 0.58, 0.25).lerp(Color(0.47, 0.70, 0.30), smoothstep(0.30, 0.75, n1))
	grass = grass.lerp(Color(0.58, 0.65, 0.30), smoothstep(0.55, 0.90, n2) * 0.35)
	var earth: Color = Color(0.47, 0.34, 0.21).lerp(Color(0.56, 0.42, 0.27), n2)
	var rock: Color = Color(0.44, 0.44, 0.42).lerp(Color(0.61, 0.60, 0.56), smoothstep(0.35, 0.80, n1))
	var c := grass
	var t_earth := smoothstep(0.16, 0.34, slope)
	c = c.lerp(earth, t_earth * 0.85)
	var t_rock_slope := smoothstep(0.45, 0.68, slope)
	c = c.lerp(rock, t_rock_slope)
	var t_rock_h := smoothstep(12.0, 20.0, y)
	var rock_top: Color = rock.lerp(Color(0.70, 0.70, 0.68), smoothstep(21.0, 27.0, y) * 0.6)
	c = c.lerp(rock_top, t_rock_h)
	if near_water:
		var plage_claire: Color = palette.get("plage_sable_clair", Color(0.67, 0.60, 0.43))
		var plage_foncee: Color = palette.get("plage_sable_fonce", Color(0.56, 0.50, 0.36))
		var berge_terre: Color = palette.get("berge_terre", Color(0.47, 0.35, 0.22))
		var berge_terre_claire: Color = palette.get("berge_terre_clair", Color(0.56, 0.43, 0.28))
		var fond_sable_eau: Color = palette.get("fond_sable_eau", Color(0.57, 0.52, 0.38))
		var fond_profond: Color = palette.get("fond_profond", Color(0.30, 0.37, 0.34))
		var water_y: float = palette.get("niveau_eau", -0.6)
		var sable := plage_claire.lerp(plage_foncee, n2)
		if y <= water_y:
			var profondeur := water_y - y
			var lit := fond_sable_eau.lerp(sable, 0.35)
			c = lit.lerp(fond_profond, smoothstep(0.0, 2.2, profondeur))
		else:
			var terre := berge_terre.lerp(berge_terre_claire, n2)
			var hauteur := y - water_y
			var couleur_berge := sable.lerp(terre, smoothstep(0.20, 0.55, hauteur))
			var fondu := smoothstep(0.55, 1.0, shore_t)
			c = couleur_berge.lerp(c, fondu)
	return c.srgb_to_linear()

# ---------------------------------------------------------------- normales (copie exacte de _build_normals)
static func build_normals(h: PackedFloat32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(N * N)
	normals.fill(Vector3.ZERO)
	for iz in range(NC):
		for ix in range(NC):
			var a := iz * N + ix
			var b := a + 1
			var c := a + N
			var d := c + 1
			for tri in [[a, b, d], [a, d, c]]:
				var pa := vpos(tri[0] % N, int(tri[0] / N), h[tri[0]])
				var pb := vpos(tri[1] % N, int(tri[1] / N), h[tri[1]])
				var pc := vpos(tri[2] % N, int(tri[2] / N), h[tri[2]])
				var fn := (pc - pa).cross(pb - pa).normalized()
				normals[tri[0]] += fn
				normals[tri[1]] += fn
				normals[tri[2]] += fn
	for i in range(normals.size()):
		normals[i] = normals[i].normalized()
	return normals

static func slope_deg_of_tri(h: PackedFloat32Array, i0: int, i1: int, i2: int) -> float:
	var p0 := vpos(i0 % N, int(i0 / N), h[i0])
	var p1 := vpos(i1 % N, int(i1 / N), h[i1])
	var p2 := vpos(i2 % N, int(i2 / N), h[i2])
	var n := (p2 - p0).cross(p1 - p0)
	var s := sqrt(n.x * n.x + n.z * n.z) / maxf(absf(n.y), 1e-9)
	return rad_to_deg(atan(s))

## Pente maximale dans la zone JOUABLE (interieure aux murs invisibles, +/-245 m).
## C'est la zone qui compte pour le garde-fou "45 deg" : au-dela des murs
## (jusqu'au bord du maillage a +/-250 m), le joueur ne peut physiquement pas
## se trouver -- exactement comme _tmp_terrain_A_gen.gd / _tmp_terrain_B_gen.gd
## excluent deja les cellules "montagne" (edge_dist < 55) de leur propre
## verification de pente, pour la meme raison.
static func pente_max_grille(h: PackedFloat32Array) -> float:
	return pente_max_grille_detail(h)["max_deg"]

## Comme pente_max_grille(), mais renvoie aussi la position (x,z) du pire triangle
## -- utile pour diagnostiquer une modification trop raide dans terrain_modifications.json.
## xmin/xmax/zmin/zmax restreignent la recherche a une zone (par defaut : la
## zone jouable interieure aux murs invisibles, pas toute la grille).
static func pente_max_grille_detail(h: PackedFloat32Array,
		xmin: float = -WALL_POS, xmax: float = WALL_POS,
		zmin: float = -WALL_POS, zmax: float = WALL_POS) -> Dictionary:
	var worst := 0.0
	var worst_x := 0.0
	var worst_z := 0.0
	for iz in range(NC):
		for ix in range(NC):
			var cx := -HALF + (float(ix) + 0.5) * STEP
			var cz := -HALF + (float(iz) + 0.5) * STEP
			if cx < xmin or cx > xmax or cz < zmin or cz > zmax:
				continue
			var a := iz * N + ix
			var b := a + 1
			var c := a + N
			var d := c + 1
			for tri in [[a, b, d], [a, d, c]]:
				var deg := slope_deg_of_tri(h, tri[0], tri[1], tri[2])
				if deg > worst:
					worst = deg
					worst_x = cx
					worst_z = cz
	return {"max_deg": worst, "x": worst_x, "z": worst_z}

# ---------------------------------------------------------------- ressources .res (copie exacte de _make_terrain_mesh / _make_collision / _make_water_mesh)
static func make_terrain_mesh(h: PackedFloat32Array, cols: PackedColorArray, normals: PackedVector3Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	verts.resize(N * N)
	for i in range(N * N):
		verts[i] = vpos(i % N, int(i / N), h[i])
	var idx := PackedInt32Array()
	idx.resize(NC * NC * 6)
	var k := 0
	for iz in range(NC):
		for ix in range(NC):
			var a := iz * N + ix
			var b := a + 1
			var c := a + N
			var d := c + 1
			idx[k] = a; idx[k + 1] = b; idx[k + 2] = d
			idx[k + 3] = a; idx[k + 4] = d; idx[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Terrain_Pente"
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.metallic_specular = 0.15
	mesh.surface_set_material(0, mat)
	return mesh

static func make_collision(h: PackedFloat32Array) -> ConcavePolygonShape3D:
	var faces := PackedVector3Array()
	faces.resize(NC * NC * 6)
	var k := 0
	for iz in range(NC):
		for ix in range(NC):
			var a := vpos(ix, iz, h[iz * N + ix])
			var b := vpos(ix + 1, iz, h[iz * N + ix + 1])
			var c := vpos(ix, iz + 1, h[(iz + 1) * N + ix])
			var d := vpos(ix + 1, iz + 1, h[(iz + 1) * N + ix + 1])
			faces[k] = a; faces[k + 1] = b; faces[k + 2] = d
			faces[k + 3] = a; faces[k + 4] = d; faces[k + 5] = c
			k += 6
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape

## Plus grand ecart (m) entre les sommets de la collision et ceux du sol visible
## au meme endroit. Une collision decalee ferait s'enfoncer ou flotter le joueur.
static func ecart_collision_maillage(collision: ConcavePolygonShape3D, mesh: ArrayMesh) -> float:
	var sommets: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if sommets.size() != N * N:
		return INF
	var pire := 0.0
	for p in collision.get_faces():
		var ix := clampi(roundi((p.x + HALF) / STEP), 0, NC)
		var iz := clampi(roundi((p.z + HALF) / STEP), 0, NC)
		pire = maxf(pire, p.distance_to(sommets[iz * N + ix]))
	return pire

static func make_water_mesh(h: PackedFloat32Array, niveau_eau: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for iz in range(NC):
		for ix in range(NC):
			var a := iz * N + ix
			var b := a + 1
			var c := a + N
			var d := c + 1
			for tri in [[a, b, d], [a, d, c]]:
				if minf(h[tri[0]], minf(h[tri[1]], h[tri[2]])) < niveau_eau:
					var base := verts.size()
					for vi in range(3):
						var p := vpos(tri[vi] % N, int(tri[vi] / N), h[tri[vi]])
						verts.append(Vector3(p.x, niveau_eau, p.z))
						norms.append(Vector3.UP)
					idx.append(base)
					idx.append(base + 1)
					idx.append(base + 2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	if verts.size() > 0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ---------------------------------------------------------------- CSV source de verite
static func charger_source(chemin: String) -> Dictionary:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return {"ok": false, "erreur": "introuvable : " + chemin}
	var h := PackedFloat32Array()
	h.resize(N * N)
	var cols := PackedColorArray()
	cols.resize(N * N)
	var vus := PackedByteArray()
	vus.resize(N * N)
	vus.fill(0)
	var ligne_num := 0
	while not f.eof_reached():
		var ligne := f.get_line()
		ligne_num += 1
		if ligne.is_empty() or ligne.begins_with("#") or ligne.begins_with("ix,"):
			continue
		var champs := ligne.split(",")
		if champs.size() != 9:
			continue
		var ix := int(champs[0])
		var iz := int(champs[1])
		if ix < 0 or ix >= N or iz < 0 or iz >= N:
			return {"ok": false, "erreur": "ligne %d : ix/iz hors grille (%d,%d)" % [ligne_num, ix, iz]}
		var idx := iz * N + ix
		h[idx] = float(champs[4])
		cols[idx] = Color(float(champs[5]), float(champs[6]), float(champs[7]), float(champs[8]))
		vus[idx] = 1
	f.close()
	for v in vus:
		if v == 0:
			return {"ok": false, "erreur": "source incomplete : au moins un sommet de la grille 201x201 est absent"}
	return {"ok": true, "hauteurs": h, "couleurs": cols}

static func empreinte(chemin: String) -> String:
	if not FileAccess.file_exists(chemin):
		return ""
	return FileAccess.get_sha256(chemin)
