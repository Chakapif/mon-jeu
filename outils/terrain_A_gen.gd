extends SceneTree
## Generateur du terrain — Etape A : terrain 500x500 seul.
## Deplace depuis la racine (_tmp_terrain_A_gen.gd) vers outils/ lors du
## chantier de nettoyage post-terrain : script de dev versionne par megarde,
## garde ici car utile pour l'etape B et comme reference de l'algorithme.
##
## ATTENTION — reproductibilite partielle :
## - Le bruit procedural (_hash01/_vnoise/_fbm) est deterministe (seeds en dur,
##   pas de RandomNumberGenerator) : a entrees egales, le resultat est identique.
## - MAIS ce script depend de res://_tmp_old_heights.json pour recopier a
##   l'identique les anciennes collines (zone diagonale AD). Ce fichier n'a
##   JAMAIS ete commite dans le depot (verifie : aucun historique git) et
##   n'existe plus sur ce poste. Sans lui, OLD_VALID reste a 0 partout : le
##   relancer aujourd'hui NE reproduit PAS scenes/terrain_mesh.res /
##   terrain_collision.res a l'identique, la zone normalement recopiee recoit
##   un relief procedural different (plus plat, cf. masque m_old dans _relief).
## - Donc : la capacite de regeneration bit-a-bit du terrain actuel est deja
##   perdue, independamment de la conservation de ce script. Ce qui reste
##   utile ici, c'est l'algorithme (grille, zones plates, montagnes de bord,
##   capping de pente, couleurs par pente, murs invisibles) pour l'etape B.
##
## - grille 201x201 (pas 2,5 m, -250..+250), maillage + collision complets
## - collines actuelles conservees a l'identique (_tmp_old_heights.json, meme diagonale AD)
## - zones plates a y=0 (spawn, chateau + marge, couloir vers la porte)
## - montagnes ~25 m sur les bords, pente max 35 deg hors montagnes
## - couleurs de sommets selon la pente (herbe -> terre -> roche)
## - murs invisibles a +/-245 (hauteur 120 m, dessus a +100)
## Conserve pour l'etape B (lac / riviere) : il suffira de creuser H puis de relancer
## (en gardant a l'esprit la limite de reproductibilite ci-dessus).
## Utilisation : Godot console --headless --path . --script res://outils/terrain_A_gen.gd

const HALF := 250.0
const STEP := 2.5
const N := 201
const NC := 200
const EDGE_MOUNTAIN := 55.0
const FLAT_SPAWN_R := 32.0
const FLAT_BUF := 4.0
const FLAT_BLEND_W := 12.0
const OLD_PATH := "res://_tmp_old_heights.json"
const OLD_NX := 78
const OLD_NZ := 90
const OLD_IX0 := 53   # (-117.5 + 250) / 2.5
const OLD_IZ0 := 56   # (-110.0 + 250) / 2.5
const MAX_SLOPE := 0.7002075382097097  # tan(35 deg)
const WALL_POS := 245.0
const WALL_BOTTOM := -20.0
const WALL_TOP := 100.0
const TREE_BURY := 0.25  # les arbres de forest_far sont poses a hauteur - 0.25

# Protection des arbres / collines : aucune nouvelle relief ici
const OLD_XMIN := -117.5 - 15.0
const OLD_XMAX := 75.0 + 15.0
const OLD_ZMIN := -110.0 - 15.0
const OLD_ZMAX := 112.5 + 15.0
const TREE_RING_MAX := 85.0

var H := PackedFloat32Array()
var LOCKED := PackedByteArray()
var OLD_H := PackedFloat32Array()
var OLD_VALID := PackedByteArray()
var OLD_IN_FLAT := 0
var NORMALS := PackedVector3Array()

func _init() -> void:
	_load_old_heights()
	_build_heightfield()
	_cap_slopes()
	_build_normals()
	_check_all()
	_write_terrain_resources()
	_write_terrain_scene()
	quit()

# ---------------------------------------------------------------- bruit / maths
func _hash01(ix: int, iz: int, seed: int) -> float:
	var n: int = (ix * 73856093) ^ (iz * 19349663) ^ (seed * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFFFF) / 16777215.0

func _vnoise(x: float, z: float, seed: int) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash01(ix, iz, seed)
	var b := _hash01(ix + 1, iz, seed)
	var c := _hash01(ix, iz + 1, seed)
	var d := _hash01(ix + 1, iz + 1, seed)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)

func _fbm(x: float, z: float, freq: float, octaves: int, seed: int) -> float:
	var amp := 1.0
	var total := 0.0
	var norm := 0.0
	var f := freq
	for o in range(octaves):
		total += _vnoise(x * f, z * f, seed + o * 17) * amp
		norm += amp
		amp *= 0.5
		f *= 2.03
	return total / norm

func _edge_dist(x: float, z: float) -> float:
	return minf(minf(x + HALF, HALF - x), minf(z + HALF, HALF - z))

func _vpos(i: int) -> Vector3:
	var ix := i % N
	var iz := int(i / N)
	return Vector3(-HALF + float(ix) * STEP, H[i], -HALF + float(iz) * STEP)

# ---------------------------------------------------------------- zones plates
func _flat_outside_dist(x: float, z: float) -> float:
	var d1: float = maxf(0.0, sqrt(x * x + z * z) - FLAT_SPAWN_R)
	var dx: float = maxf(maxf(51.0 - x, 0.0), x - 129.0)
	var dz: float = maxf(maxf(-39.0 - z, 0.0), z - 39.0)
	var d2 := sqrt(dx * dx + dz * dz)
	var abx := 60.0
	var abz := -10.0
	var t := clampf((x * abx + z * abz) / (abx * abx + abz * abz), 0.0, 1.0)
	var qx := abx * t
	var qz := abz * t
	var d3: float = maxf(0.0, sqrt((x - qx) * (x - qx) + (z - qz) * (z - qz)) - 4.0)
	return minf(d1, minf(d2, d3))

func _flat_mask(x: float, z: float) -> float:
	var dF := _flat_outside_dist(x, z)
	if dF <= FLAT_BUF:
		return 0.0
	return smoothstep(0.0, 1.0, (dF - FLAT_BUF) / FLAT_BLEND_W)

# ---------------------------------------------------------------- relief nouveau
func _relief(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	# collines douces uniquement loin des arbres / des collines existantes / des zones plates
	var m_forest := smoothstep(TREE_RING_MAX, TREE_RING_MAX + 25.0, r)
	var dx: float = maxf(maxf(OLD_XMIN - x, 0.0), x - OLD_XMAX)
	var dz: float = maxf(maxf(OLD_ZMIN - z, 0.0), z - OLD_ZMAX)
	var d_old := sqrt(dx * dx + dz * dz)
	var m_old := smoothstep(0.0, 25.0, d_old)
	var e := _edge_dist(x, z)
	var m_edge := smoothstep(EDGE_MOUNTAIN + 10.0, EDGE_MOUNTAIN + 35.0, e)
	var hills := ((_fbm(x, z, 0.02, 3, 606) - 0.5) * 5.0) * m_forest * m_old * m_edge * _flat_mask(x, z)
	# montagnes ~25 m sur les bords
	var mountain := 0.0
	if e < EDGE_MOUNTAIN:
		var m := 1.0 - smoothstep(0.0, EDGE_MOUNTAIN, e)
		var crest := 25.0 + (_fbm(x, z, 0.012, 2, 404) - 0.5) * 6.0
		var rough := (_fbm(x, z, 0.06, 2, 505) - 0.5) * 2.4
		mountain = m * (crest + rough)
	return hills + mountain

# ---------------------------------------------------------------- chargement anciennes hauteurs
func _load_old_heights() -> void:
	OLD_H.resize(OLD_NX * OLD_NZ)
	OLD_H.fill(0.0)
	OLD_VALID.resize(OLD_NX * OLD_NZ)
	OLD_VALID.fill(0)
	var f := FileAccess.open(OLD_PATH, FileAccess.READ)
	if f == null:
		push_error("Impossible de lire " + OLD_PATH)
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	var arr: Array = data["h"]
	for i in range(arr.size()):
		if arr[i] != null:
			OLD_H[i] = float(arr[i])
			OLD_VALID[i] = 1

func _old_index(ix: int, iz: int) -> int:
	var ox := ix - OLD_IX0
	var oz := iz - OLD_IZ0
	if ox < 0 or ox >= OLD_NX or oz < 0 or oz >= OLD_NZ:
		return -1
	return oz * OLD_NX + ox

# ---------------------------------------------------------------- construction
func _build_heightfield() -> void:
	H.resize(N * N)
	LOCKED.resize(N * N)
	LOCKED.fill(0)
	for iz in range(N):
		for ix in range(N):
			var idx := iz * N + ix
			var x := -HALF + float(ix) * STEP
			var z := -HALF + float(iz) * STEP
			var dF := _flat_outside_dist(x, z)
			if dF <= FLAT_BUF:
				H[idx] = 0.0
				LOCKED[idx] = 1
				var oi_flat := _old_index(ix, iz)
				if oi_flat >= 0 and OLD_VALID[oi_flat] == 1:
					OLD_IN_FLAT += 1
				continue
			var oi := _old_index(ix, iz)
			if oi >= 0 and OLD_VALID[oi] == 1:
				H[idx] = OLD_H[oi]
				LOCKED[idx] = 1
				continue
			H[idx] = _relief(x, z)

func _slope_of_tri(i0: int, i1: int, i2: int) -> float:
	var p0 := _vpos(i0)
	var p1 := _vpos(i1)
	var p2 := _vpos(i2)
	var n := (p2 - p0).cross(p1 - p0)
	return sqrt(n.x * n.x + n.z * n.z) / maxf(absf(n.y), 1e-9)

func _cell_is_mountain(ix: int, iz: int) -> bool:
	var cx := -HALF + (float(ix) + 0.5) * STEP
	var cz := -HALF + (float(iz) + 0.5) * STEP
	return _edge_dist(cx, cz) < EDGE_MOUNTAIN

## Lissage de pente hors montagnes. Les sommets verrouilles
## (collines existantes + zones plates) ne sont JAMAIS modifies.
func _cap_slopes() -> void:
	var converged := false
	var iters := 0
	for it in range(800):
		iters = it + 1
		var changed := 0
		for iz in range(NC):
			for ix in range(NC):
				if _cell_is_mountain(ix, iz):
					continue
				var a := iz * N + ix
				var b := a + 1
				var c := a + N
				var d := c + 1
				var tris := [[a, b, d], [a, d, c]]
				for tri in tris:
					if _slope_of_tri(tri[0], tri[1], tri[2]) > MAX_SLOPE:
						changed += 1
						var mean: float = (H[tri[0]] + H[tri[1]] + H[tri[2]]) / 3.0
						for vi in tri:
							if LOCKED[vi] == 0:
								H[vi] = lerpf(H[vi], mean, 0.5)
		if changed == 0:
			converged = true
			break
	print("Lissage pente : ", "convergence" if converged else "PAS CONVERGE", " en ", iters, " iteration(s)")

func _build_normals() -> void:
	NORMALS.resize(N * N)
	NORMALS.fill(Vector3.ZERO)
	for iz in range(NC):
		for ix in range(NC):
			var a := iz * N + ix
			var b := a + 1
			var c := a + N
			var d := c + 1
			for tri in [[a, b, d], [a, d, c]]:
				var pa := _vpos(tri[0])
				var pb := _vpos(tri[1])
				var pc := _vpos(tri[2])
				var fn := (pc - pa).cross(pb - pa).normalized()
				NORMALS[tri[0]] += fn
				NORMALS[tri[1]] += fn
				NORMALS[tri[2]] += fn
	for i in range(NORMALS.size()):
		NORMALS[i] = NORMALS[i].normalized()

## Hauteur interpolee sur la diagonale AD (comme l'ancien maillage des collines).
func _height_at_ad(x: float, z: float) -> float:
	var gx := (x + HALF) / STEP
	var gz := (z + HALF) / STEP
	var ix := clampi(floori(gx), 0, NC - 1)
	var iz := clampi(floori(gz), 0, NC - 1)
	var u := clampf(gx - float(ix), 0.0, 1.0)
	var v := clampf(gz - float(iz), 0.0, 1.0)
	var a := iz * N + ix
	var b := a + 1
	var c := a + N
	var d := c + 1
	if u >= v:
		return H[a] + u * (H[b] - H[a]) + v * (H[d] - H[b])
	return H[a] + v * (H[c] - H[a]) + u * (H[d] - H[c])

# ---------------------------------------------------------------- couleurs par pente
func _vertex_color(x: float, z: float, y: float, normal: Vector3) -> Color:
	var slope: float = sqrt(normal.x * normal.x + normal.z * normal.z) / maxf(normal.y, 0.001)
	var n1 := _fbm(x, z, 0.018, 3, 606)
	var n2 := _fbm(x, z, 0.11, 2, 707)
	var grass := Color(0.33, 0.58, 0.25).lerp(Color(0.47, 0.70, 0.30), smoothstep(0.30, 0.75, n1))
	grass = grass.lerp(Color(0.58, 0.65, 0.30), smoothstep(0.55, 0.90, n2) * 0.35)
	var earth := Color(0.47, 0.34, 0.21).lerp(Color(0.56, 0.42, 0.27), n2)
	var rock := Color(0.44, 0.44, 0.42).lerp(Color(0.61, 0.60, 0.56), smoothstep(0.35, 0.80, n1))
	var c := grass
	var t_earth := smoothstep(0.16, 0.34, slope)  # ~9 deg .. 19 deg
	c = c.lerp(earth, t_earth * 0.85)
	var t_rock_slope := smoothstep(0.45, 0.68, slope)  # ~24 deg .. 34 deg
	c = c.lerp(rock, t_rock_slope)
	var t_rock_h := smoothstep(12.0, 20.0, y)
	var rock_top := rock.lerp(Color(0.70, 0.70, 0.68), smoothstep(21.0, 27.0, y) * 0.6)
	c = c.lerp(rock_top, t_rock_h)
	return c.srgb_to_linear()

# ---------------------------------------------------------------- verification
func _check_all() -> void:
	print("=== STATS TERRAIN A ===")
	var ymin := 1e9
	var ymax := -1e9
	var nan := 0
	for h in H:
		if is_nan(h) or is_inf(h):
			nan += 1
		ymin = minf(ymin, h)
		ymax = maxf(ymax, h)
	print("grille ", N, "x", N, " sommets (", NC, "x", NC, " cellules), triangles=", NC * NC * 2, ", NaN/Inf=", nan)
	print("hauteur min/max=", ymin, " / ", ymax)

	# collines existantes preservees
	var old_total := 0
	var old_exact_err := 0.0
	for oz in range(OLD_NZ):
		for ox in range(OLD_NX):
			var oi := oz * OLD_NX + ox
			if OLD_VALID[oi] == 0:
				continue
			old_total += 1
			var ix := OLD_IX0 + ox
			var iz := OLD_IZ0 + oz
			var idx := iz * N + ix
			if LOCKED[idx] == 1 and _flat_outside_dist(-HALF + float(ix) * STEP, -HALF + float(iz) * STEP) > FLAT_BUF:
				old_exact_err = maxf(old_exact_err, absf(H[idx] - OLD_H[oi]))
	print("collines existantes: sommets=", old_total, " ecart max hauteurs=", old_exact_err, " (sommets dans zones plates forcees a 0: ", OLD_IN_FLAT, ")")

	# zones plates
	var flat_err := 0.0
	for iz in range(N):
		for ix in range(N):
			var x := -HALF + float(ix) * STEP
			var z := -HALF + float(iz) * STEP
			if _flat_outside_dist(x, z) <= FLAT_BUF:
				flat_err = maxf(flat_err, absf(H[iz * N + ix]))
	var zone_err := 0.0
	var zone_min := 1e9
	var zone_max := -1e9
	for iz in range(NC):
		for ix in range(NC):
			var cx := -HALF + (float(ix) + 0.5) * STEP
			var cz := -HALF + (float(iz) + 0.5) * STEP
			for k in range(4):
				var px := cx + (float(k % 2) - 0.5) * STEP * 0.5
				var pz := cz + (float(int(k / 2)) - 0.5) * STEP * 0.5
				var in_spawn := sqrt(px * px + pz * pz) <= FLAT_SPAWN_R
				var in_chateau := px >= 51.0 and px <= 129.0 and pz >= -39.0 and pz <= 39.0
				var t := clampf((px * 60.0 + pz * -10.0) / 3700.0, 0.0, 1.0)
				var dc := sqrt((px - 60.0 * t) * (px - 60.0 * t) + (pz + 10.0 * t) * (pz + 10.0 * t))
				if in_spawn or in_chateau or dc <= 4.0:
					var hv := _height_at_ad(px, pz)
					zone_err = maxf(zone_err, absf(hv))
					zone_min = minf(zone_min, hv)
					zone_max = maxf(zone_max, hv)
	print("zones plates: erreur max sommets=", flat_err, " ; echantillons zones demandees min/max=", zone_min, " / ", zone_max, " (err=", zone_err, ")")

	# pentes
	var max_slope_out := 0.0
	var over_out := 0
	var max_slope_mtn := 0.0
	var over_mtn := 0
	var out_tris := 0
	var worst := []
	for iz in range(NC):
		for ix in range(NC):
			var a := iz * N + ix
			var b := a + 1
			var c := a + N
			var d := c + 1
			var mtn := _cell_is_mountain(ix, iz)
			var cx := -HALF + (float(ix) + 0.5) * STEP
			var cz := -HALF + (float(iz) + 0.5) * STEP
			for tri in [[a, b, d], [a, d, c]]:
				var s := _slope_of_tri(tri[0], tri[1], tri[2])
				var deg := rad_to_deg(atan(s))
				if mtn:
					max_slope_mtn = maxf(max_slope_mtn, deg)
					if deg > 35.0001:
						over_mtn += 1
				else:
					out_tris += 1
					max_slope_out = maxf(max_slope_out, deg)
					if deg > 35.0001:
						over_out += 1
						if worst.size() < 8:
							worst.append([cx, cz, deg])
	print("pente hors montagnes: max=", max_slope_out, " deg, triangles>35=", over_out, " / ", out_tris, " ", worst)
	print("pente dans montagnes (info): max=", max_slope_mtn, " deg, triangles>35=", over_mtn)

	# bords (montagnes ~25 m)
	var border_sum := 0.0
	var border_min := 1e9
	var border_max := -1e9
	var border_n := 0
	for i in range(N):
		for p in [[-HALF + float(i) * STEP, -HALF], [-HALF + float(i) * STEP, HALF], [-HALF, -HALF + float(i) * STEP], [HALF, -HALF + float(i) * STEP]]:
			var hb := _height_at_ad(p[0], p[1])
			border_sum += hb
			border_min = minf(border_min, hb)
			border_max = maxf(border_max, hb)
			border_n += 1
	print("bord (e=0): moyenne=", border_sum / float(border_n), " min=", border_min, " max=", border_max)

	# arbres de forest_far : verifier qu'ils restent poses comme avant
	_check_trees()

func _check_trees() -> void:
	if not ResourceLoader.exists("res://scenes/forest_far.tscn"):
		print("forest_far.tscn absent : verification arbres sautee")
		return
	var ps: PackedScene = load("res://scenes/forest_far.tscn")
	if ps == null:
		print("forest_far.tscn non charge : verification arbres sautee")
		return
	var root := ps.instantiate()
	var count := 0
	var max_err := 0.0
	var worst = null
	var outside_old := 0
	for ch in root.get_children():
		if ch is MultiMeshInstance3D:
			var mm: MultiMesh = ch.multimesh
			if mm == null:
				continue
			var buf: PackedFloat32Array = mm.buffer
			var use_buf := buf.size() >= mm.instance_count * 12
			for i in range(mm.instance_count):
				var origin: Vector3
				if use_buf:
					var o := i * 12
					origin = Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
				else:
					origin = mm.get_instance_transform(i).origin
				var h := _height_at_ad(origin.x, origin.z)
				var expect := maxf(0.0, h - TREE_BURY)
				var err := absf(origin.y - expect)
				if err > max_err:
					max_err = err
					worst = [origin.x, origin.y, origin.z, h]
				if origin.y <= 0.0001:
					outside_old += 1
				count += 1
	print("arbres forest_far: ", count, " verifies, erreur max y=", max_err, " (worst=", worst, ", arbres a y=0: ", outside_old, ")")
	root.free()

# ---------------------------------------------------------------- ressources .res
func _make_terrain_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	verts.resize(N * N)
	for i in range(N * N):
		verts[i] = _vpos(i)
	var cols := PackedColorArray()
	cols.resize(N * N)
	for i in range(N * N):
		var p := verts[i]
		cols[i] = _vertex_color(p.x, p.z, p.y, NORMALS[i])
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
	arrays[Mesh.ARRAY_NORMAL] = NORMALS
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

func _make_collision() -> ConcavePolygonShape3D:
	var faces := PackedVector3Array()
	faces.resize(NC * NC * 6)
	var k := 0
	for iz in range(NC):
		for ix in range(NC):
			var a := _vpos(iz * N + ix)
			var b := _vpos(iz * N + ix + 1)
			var c := _vpos((iz + 1) * N + ix)
			var d := _vpos((iz + 1) * N + ix + 1)
			# memes triangles que le maillage (diagonale AD)
			faces[k] = a; faces[k + 1] = b; faces[k + 2] = d
			faces[k + 3] = a; faces[k + 4] = d; faces[k + 5] = c
			k += 6
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape

func _write_terrain_resources() -> void:
	var mesh := _make_terrain_mesh()
	var err := ResourceSaver.save(mesh, "res://scenes/terrain_mesh.res")
	print("save terrain_mesh.res err=", err)
	var shape := _make_collision()
	err = ResourceSaver.save(shape, "res://scenes/terrain_collision.res")
	print("save terrain_collision.res err=", err)

func _write_terrain_scene() -> void:
	var root := Node3D.new()
	root.name = "Terrain"
	var body := StaticBody3D.new()
	body.name = "Sol"
	root.add_child(body)
	body.owner = root
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = load("res://scenes/terrain_mesh.res")
	body.add_child(mi)
	mi.owner = root
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = load("res://scenes/terrain_collision.res")
	body.add_child(col)
	col.owner = root

	# murs invisibles a +/-245 : du bas -20 m au haut +100 m (hauteur 120 m)
	var walls := StaticBody3D.new()
	walls.name = "MursInvisibles"
	root.add_child(walls)
	walls.owner = root
	var wall_h := WALL_TOP - WALL_BOTTOM
	var wall_y := (WALL_TOP + WALL_BOTTOM) * 0.5
	var wall_defs := [
		["Mur_Nord", Vector3(0.0, wall_y, -WALL_POS), Vector3(500.0, wall_h, 2.0)],
		["Mur_Sud", Vector3(0.0, wall_y, WALL_POS), Vector3(500.0, wall_h, 2.0)],
		["Mur_Ouest", Vector3(-WALL_POS, wall_y, 0.0), Vector3(2.0, wall_h, 500.0)],
		["Mur_Est", Vector3(WALL_POS, wall_y, 0.0), Vector3(2.0, wall_h, 500.0)],
	]
	for wd in wall_defs:
		var cs := CollisionShape3D.new()
		cs.name = wd[0]
		var bs := BoxShape3D.new()
		bs.size = wd[2]
		cs.shape = bs
		cs.position = wd[1]
		walls.add_child(cs)
		cs.owner = root
	print("murs invisibles: +/-", WALL_POS, " hauteur=", wall_h, " (y ", WALL_BOTTOM, " -> ", WALL_TOP, ")")

	var packed := PackedScene.new()
	var perr := packed.pack(root)
	var serr := ResourceSaver.save(packed, "res://scenes/terrain.tscn")
	print("pack terrain.tscn err=", perr, " save err=", serr)
	root.free()
