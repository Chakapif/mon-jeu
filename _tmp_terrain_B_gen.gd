extends SceneTree
## Generateur temporaire — Passe 1 : lac, riviere et eau.
## Base : _tmp_terrain_A_gen.gd (terrain 500x500, collines, montagnes, zones plates, murs).
## Ajouts :
## - lac irregulier 55x45 m au centre (100,-105), fond -3 m, berges douces
## - riviere de 8 m a la ligne d'eau, fond -1.5 m, courbes douces passant par
##   (130,-145), (150,-190) et (190,-250)
## - couleurs de berges : sable -> terre -> herbe
## - surface d'eau a y=-0.6, sans collision, shader leger scripts/eau.gdshader
## Utilisation : Godot console --headless --path . --script res://_tmp_terrain_B_gen.gd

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

# --- Eau (passe 1) ---
const WATER_Y := -0.6
# Lac : 55 x 45 m a la ligne d'eau
const LAKE_C := Vector2(100.0, -105.0)
const LAKE_AX := 27.5
const LAKE_AZ := 22.5
const LAKE_BOTTOM_Y := -3.0
const LAKE_INNER_W := 6.5      # distance horizontale entre la ligne d'eau et le fond plat
const LAKE_BANK_MIN := 7.0     # largeur minimale de la berge hors de l'eau
const LAKE_BANK_FACTOR := 2.5  # largeur de berge proportionnelle au denivele
# Riviere : 8 m de large a la ligne d'eau, fond -1.5 m
const RIVER_WATER_HALF := 4.0
const RIVER_BOTTOM_HALF := 2.0
const RIVER_BOTTOM_Y := -1.5
const RIVER_BANK_MIN := 6.0
const RIVER_BANK_FACTOR := 3.0
const RIVER_GORGE_BANK_W := 14.0
const RIVER_CTRL: Array = [
	Vector2(100.0, -105.0),  # depart dans le lac
	Vector2(130.0, -145.0),  # point impose 1
	Vector2(150.0, -190.0),  # point impose 2
	Vector2(190.0, -250.0),  # point impose 3 (traversee des montagnes)
]
const RIVER_SPAN_STEPS := 24
const RIVER_MEANDER_FACTOR := 0.11
const RIVER_MEANDER_MIN := 4.5
const RIVER_MEANDER_MAX := 8.0
const PLAGE_SABLE_CLAIR := Color(0.67, 0.60, 0.43)
const PLAGE_SABLE_FONCE := Color(0.56, 0.50, 0.36)
const BERGE_TERRE := Color(0.47, 0.35, 0.22)
const BERGE_TERRE_CLAIR := Color(0.56, 0.43, 0.28)
const FOND_SABLE_EAU := Color(0.57, 0.52, 0.38)
const FOND_PROFOND := Color(0.30, 0.37, 0.34)

var H := PackedFloat32Array()
var H_BASE := PackedFloat32Array()
var LOCKED := PackedByteArray()
var OLD_H := PackedFloat32Array()
var OLD_VALID := PackedByteArray()
var OLD_IN_FLAT := 0
var NORMALS := PackedVector3Array()
var RIVER_DIST := PackedFloat32Array()
var RIVER_A := PackedVector2Array()
var RIVER_B := PackedVector2Array()
var RIVER_MIN := Vector2.ZERO
var RIVER_MAX := Vector2.ZERO

func _init() -> void:
	_load_old_heights()
	_build_river_polyline()
	_build_heightfield()
	_cap_slopes()
	_prepare_and_carve_water()
	_build_normals()
	_check_all()
	_write_terrain_resources()
	_write_water_resources()
	_write_terrain_scene()
	_verify_saved_scene()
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

# ---------------------------------------------------------------- lac / riviere
func _lake_rs(theta: float) -> float:
	var c := cos(theta)
	var s := sin(theta)
	var r_ell := 1.0 / sqrt((c / LAKE_AX) * (c / LAKE_AX) + (s / LAKE_AZ) * (s / LAKE_AZ))
	var k := 1.0 + 0.055 * sin(3.0 * theta + 0.7) + 0.032 * sin(5.0 * theta - 0.4) + 0.018 * sin(7.0 * theta + 1.9) + 0.012 * sin(2.0 * theta + 0.2)
	return r_ell * k

func _lake_bank_width(base_h: float) -> float:
	return maxf(LAKE_BANK_MIN, LAKE_BANK_FACTOR * maxf(base_h - WATER_Y, 0.0))

func _river_bank_width(base_h: float, edge_d: float) -> float:
	if edge_d < EDGE_MOUNTAIN:
		return RIVER_GORGE_BANK_W
	return maxf(RIVER_BANK_MIN, RIVER_BANK_FACTOR * maxf(base_h - WATER_Y, 0.0))

## Courbe douce de 0 a 1 : pente 0.6 au depart (evite un replat a la ligne
## d'eau), pente nulle a l'arrivee. Utile pour des berges qui remontent vraiment.
func _rampe(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * (0.6 + x * (1.8 - 1.4 * x))

func _hermite(p0: Vector2, p1: Vector2, m0: Vector2, m1: Vector2, u: float) -> Vector2:
	var u2 := u * u
	var u3 := u2 * u
	return p0 * (2.0 * u3 - 3.0 * u2 + 1.0) + m0 * (u3 - 2.0 * u2 + u) + p1 * (-2.0 * u3 + 3.0 * u2) + m1 * (u3 - u2)

## Trace une courbe douce passant exactement par les 4 points de RIVER_CTRL.
## Entre deux points, un arc sin^2 (pente nulle aux extremites) fait serpenter
## la riviere, en alternant le cote d'un troncon a l'autre.
func _build_river_polyline() -> void:
	var count := RIVER_CTRL.size()
	var tangents: Array = []
	for i in range(count):
		if i == 0:
			tangents.append(RIVER_CTRL[1] - RIVER_CTRL[0])
		elif i == count - 1:
			tangents.append(RIVER_CTRL[i] - RIVER_CTRL[i - 1])
		else:
			tangents.append((RIVER_CTRL[i + 1] - RIVER_CTRL[i - 1]) * 0.5)
	var pts := PackedVector2Array()
	for i in range(count - 1):
		var p0: Vector2 = RIVER_CTRL[i]
		var p1: Vector2 = RIVER_CTRL[i + 1]
		var m0: Vector2 = tangents[i]
		var m1: Vector2 = tangents[i + 1]
		var longueur: float = p0.distance_to(p1)
		var amplitude: float = clampf(longueur * RIVER_MEANDER_FACTOR, RIVER_MEANDER_MIN, RIVER_MEANDER_MAX)
		var signe: float = 1.0 if i % 2 == 0 else -1.0
		for s in range(RIVER_SPAN_STEPS):
			if i > 0 and s == 0:
				continue
			var u := float(s) / float(RIVER_SPAN_STEPS)
			var p := _hermite(p0, p1, m0, m1, u)
			var pu := _hermite(p0, p1, m0, m1, minf(u + 0.001, 1.0)) - _hermite(p0, p1, m0, m1, maxf(u - 0.001, 0.0))
			var nrm := Vector2(-pu.y, pu.x).normalized()
			var offset := signe * amplitude * pow(sin(PI * u), 2.0)
			pts.append(p + nrm * offset)
		pts.append(p1)
	for i in range(pts.size() - 1):
		RIVER_A.append(pts[i])
		RIVER_B.append(pts[i + 1])
	RIVER_MIN = Vector2(1e9, 1e9)
	RIVER_MAX = Vector2(-1e9, -1e9)
	for p in pts:
		RIVER_MIN = Vector2(minf(RIVER_MIN.x, p.x), minf(RIVER_MIN.y, p.y))
		RIVER_MAX = Vector2(maxf(RIVER_MAX.x, p.x), maxf(RIVER_MAX.y, p.y))
	print("riviere: ", pts.size(), " points, ", RIVER_A.size(), " segments, controle traverses exactement: ", RIVER_CTRL)

func _dist_river(x: float, z: float) -> float:
	if x < RIVER_MIN.x - 60.0 or x > RIVER_MAX.x + 60.0 or z < RIVER_MIN.y - 60.0 or z > RIVER_MAX.y + 60.0:
		return 500.0
	var p := Vector2(x, z)
	var best := 1e18
	for i in range(RIVER_A.size()):
		var a := RIVER_A[i]
		var ab := RIVER_B[i] - a
		var l2 := ab.length_squared()
		var t := 0.0
		if l2 > 1e-12:
			t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * t
		var d2 := p.distance_squared_to(q)
		if d2 < best:
			best = d2
	return sqrt(best)

## Hauteur du relief final du lac (base_h hors de son influence).
## La ligne d'eau est a r = rs(theta) : y = WATER_Y. Vers l'interieur, le fond
## descend doucement jusqu'a -3 m ; vers l'exterieur, la berge remonte vers base_h.
func _lake_carved_height(x: float, z: float, base_h: float) -> float:
	var dx := x - LAKE_C.x
	var dz := z - LAKE_C.y
	var r := sqrt(dx * dx + dz * dz)
	var rs := _lake_rs(atan2(dz, dx))
	var d_in := rs - r
	if d_in > 0.0:
		return WATER_Y + (LAKE_BOTTOM_Y - WATER_Y) * _rampe(d_in / LAKE_INNER_W)
	var d_out := -d_in
	var w := _lake_bank_width(base_h)
	if d_out >= w:
		return base_h
	var cible := maxf(base_h, WATER_Y + 0.1)
	return lerpf(WATER_Y, cible, _rampe(d_out / w))

## Hauteur du relief final de la riviere. La ligne d'eau (y = WATER_Y) est a
## d = RIVER_WATER_HALF (4 m), le fond plat a -1.5 m au centre.
func _river_carved_height(x: float, z: float, d: float, base_h: float) -> float:
	if d <= RIVER_WATER_HALF:
		if d <= RIVER_BOTTOM_HALF:
			return RIVER_BOTTOM_Y
		var u := (d - RIVER_BOTTOM_HALF) / (RIVER_WATER_HALF - RIVER_BOTTOM_HALF)
		return RIVER_BOTTOM_Y + (WATER_Y - RIVER_BOTTOM_Y) * (1.0 - _rampe(1.0 - u))
	var w := _river_bank_width(base_h, _edge_dist(x, z))
	if d >= RIVER_WATER_HALF + w:
		return base_h
	var t := (d - RIVER_WATER_HALF) / w
	var cible := maxf(base_h, WATER_Y + 0.1)
	return lerpf(WATER_Y, cible, _rampe(t))

func _prepare_and_carve_water() -> void:
	H_BASE = H.duplicate()
	RIVER_DIST.resize(N * N)
	for iz in range(N):
		for ix in range(N):
			var idx := iz * N + ix
			var x := -HALF + float(ix) * STEP
			var z := -HALF + float(iz) * STEP
			RIVER_DIST[idx] = _dist_river(x, z)
	for iz in range(N):
		for ix in range(N):
			var idx := iz * N + ix
			var x := -HALF + float(ix) * STEP
			var z := -HALF + float(iz) * STEP
			var base_h := H_BASE[idx]
			var hl := _lake_carved_height(x, z, base_h)
			var hr := _river_carved_height(x, z, RIVER_DIST[idx], base_h)
			H[idx] = minf(base_h, minf(hl, hr))

## Retourne (pres_de_l_eau, t) :
## pres = 1 dans l'eau ou sur la berge creusee, 0 ailleurs.
## t = 0 a la ligne d'eau, 1 au bord exterieur de la berge (couleur naturelle).
func _shore_mask(x: float, z: float, base_h: float, rdist: float) -> Vector2:
	var dx := x - LAKE_C.x
	var dz := z - LAKE_C.y
	var r := sqrt(dx * dx + dz * dz)
	var rs := _lake_rs(atan2(dz, dx))
	if r <= rs:
		return Vector2(1.0, 0.0)
	var pres := false
	var t_out := 0.0
	var d_out := r - rs
	var wl := _lake_bank_width(base_h)
	if d_out < wl:
		pres = true
		t_out = d_out / wl
	if rdist <= RIVER_WATER_HALF:
		return Vector2(1.0, 0.0)
	var wr := _river_bank_width(base_h, _edge_dist(x, z))
	var dr_out := rdist - RIVER_WATER_HALF
	if dr_out < wr:
		pres = true
		t_out = maxf(t_out, dr_out / wr)
	return Vector2(1.0 if pres else 0.0, t_out)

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
func _vertex_color(x: float, z: float, y: float, normal: Vector3, near_water: bool, shore_t: float) -> Color:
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
	if near_water:
		var sable := PLAGE_SABLE_CLAIR.lerp(PLAGE_SABLE_FONCE, n2)
		if y <= WATER_Y:
			var profondeur := WATER_Y - y
			var lit := FOND_SABLE_EAU.lerp(sable, 0.35)
			c = lit.lerp(FOND_PROFOND, smoothstep(0.0, 2.2, profondeur))
		else:
			var terre := BERGE_TERRE.lerp(BERGE_TERRE_CLAIR, n2)
			var hauteur := y - WATER_Y
			var couleur_berge := sable.lerp(terre, smoothstep(0.20, 0.55, hauteur))
			var fondu := smoothstep(0.55, 1.0, shore_t)
			c = couleur_berge.lerp(c, fondu)
	return c.srgb_to_linear()

# ---------------------------------------------------------------- verification
func _check_all() -> void:
	print("=== STATS TERRAIN PASSE 1 (LAC + RIVIERE) ===")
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
	if nan > 0:
		push_error("Hauteurs NaN/Inf")

	# collines existantes : preservees hors des zones creusees pour le lac / la riviere
	var old_total := 0
	var old_exact_err := 0.0
	var old_modifs := 0
	for oz in range(OLD_NZ):
		for ox in range(OLD_NX):
			var oi := oz * OLD_NX + ox
			if OLD_VALID[oi] == 0:
				continue
			old_total += 1
			var ix := OLD_IX0 + ox
			var iz := OLD_IZ0 + oz
			var idx := iz * N + ix
			var oxw := -HALF + float(ix) * STEP
			var ozw := -HALF + float(iz) * STEP
			if LOCKED[idx] == 1 and _flat_outside_dist(oxw, ozw) > FLAT_BUF:
				var ecart := absf(H[idx] - OLD_H[oi])
				if ecart > 1e-4:
					old_modifs += 1
					var sm := _shore_mask(oxw, ozw, OLD_H[oi], RIVER_DIST[idx])
					if sm.x <= 0.5:
						old_exact_err = maxf(old_exact_err, ecart)
	print("collines existantes: sommets=", old_total, " modifies par l'eau=", old_modifs, " ecart max HORS zone d'eau=", old_exact_err, " (sommets dans zones plates forcees a 0: ", OLD_IN_FLAT, ")")
	if old_exact_err > 1e-4:
		push_error("Collines modifiees hors zone d'eau")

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
	if flat_err > 1e-4 or zone_err > 1e-4:
		push_error("Zones plates modifiees")

	# lac
	var lx := _lake_rs(0.0) + _lake_rs(PI)
	var lz := _lake_rs(PI * 0.5) + _lake_rs(-PI * 0.5)
	var lake_in_max := -1e9
	var lake_out_min := 1e9
	var lake_skip := 0
	for k in range(0, 360, 2):
		var th := TAU * float(k) / 360.0
		var rs := _lake_rs(th)
		var hin := _height_at_ad(LAKE_C.x + (rs - 1.0) * cos(th), LAKE_C.y + (rs - 1.0) * sin(th))
		lake_in_max = maxf(lake_in_max, hin)
		var ox := LAKE_C.x + (rs + 1.0) * cos(th)
		var oz := LAKE_C.y + (rs + 1.0) * sin(th)
		if _dist_river(ox, oz) <= RIVER_WATER_HALF + 1.5:
			lake_skip += 1  # c'est la sortie de la riviere, l'eau y est normale
			continue
		lake_out_min = minf(lake_out_min, _height_at_ad(ox, oz))
	print("lac: centre h=", _height_at_ad(LAKE_C.x, LAKE_C.y), " (attendu -3) ; largeur ligne d'eau x=", lx, " z=", lz)
	print("lac: a 1 m dans l'eau h max=", lake_in_max, " (< -0.6 attendu) ; a 1 m sur la berge hors sortie riviere h min=", lake_out_min, " (> -0.6 attendu), ", lake_skip, " directions ignorees (riviere)")

	# riviere
	var centre_min := 1e9
	var centre_max := -1e9
	for p in RIVER_A:
		var hc := _height_at_ad(p.x, p.y)
		centre_min = minf(centre_min, hc)
		centre_max = maxf(centre_max, hc)
	print("riviere: h sur l'axe min/max=", centre_min, " / ", centre_max, " (fond nominal -1.5, ecart de maillage tolere)")
	if centre_max > -1.4:
		push_error("Riviere trop haute sur l'axe : " + str(centre_max))
	for p in [Vector2(130.0, -145.0), Vector2(150.0, -190.0), Vector2(190.0, -250.0)]:
		var hp := _height_at_ad(p.x, p.y)
		var dp := _dist_river(p.x, p.y)
		print("riviere: point impose ", p, " dist axe=", dp, " h=", hp)
		if dp > 0.01 or absf(hp - RIVER_BOTTOM_Y) > 0.02:
			push_error("Point impose de la riviere non respecte : " + str(p))
	# Largeur reellement rendue (contour du maillage ou H = WATER_Y), au pas de 0.25 m.
	var w_in_max := -1e9
	var eff_min := 1e9
	var eff_max := -1e9
	var eff_sum := 0.0
	var eff_n := 0
	var w_samples := 0
	for i in range(RIVER_A.size()):
		var a := RIVER_A[i]
		var b := RIVER_B[i]
		var mid := (a + b) * 0.5
		if mid.distance_to(LAKE_C) < _lake_rs((mid - LAKE_C).angle()) + 3.0:
			continue
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		for sgn in [-1.0, 1.0]:
			var pin: Vector2 = mid + nrm * (float(sgn) * 3.2)
			w_in_max = maxf(w_in_max, _height_at_ad(pin.x, pin.y))
			var last := 0.0
			for k in range(1, 49):
				var dd := 0.25 * float(k)
				var pt: Vector2 = mid + nrm * (float(sgn) * dd)
				if _height_at_ad(pt.x, pt.y) <= WATER_Y:
					last = dd
			eff_min = minf(eff_min, last)
			eff_max = maxf(eff_max, last)
			eff_sum += last
			eff_n += 1
		w_samples += 1
	var eff_moy := eff_sum / float(eff_n)
	print("riviere: largeur: ", w_samples, " coupes ; a 3.2 m de l'axe h max=", w_in_max, " (< -0.6 attendu)")
	print("riviere: demi-largeur d'eau reelle (maillage) min/moy/max=", eff_min, " / ", eff_moy, " / ", eff_max, " -> largeur moyenne=", 2.0 * eff_moy, " m (cible ~8 m)")
	if w_in_max > WATER_Y:
		push_error("La riviere n'est pas assez large a 3.2 m de l'axe")
	if 2.0 * eff_moy < 7.0 or 2.0 * eff_moy > 9.0:
		push_error("Largeur moyenne de la riviere hors cible : " + str(2.0 * eff_moy))
	# Grands rayons du lac (contour effectif)
	var eff_x := 0.0
	var eff_z := 0.0
	for ray in [["est", 0.0], ["ouest", PI], ["nord", -PI * 0.5], ["sud", PI * 0.5]]:
		var th: float = ray[1]
		var last_r := 0.0
		for k in range(0, 451):
			var rr := 0.1 * float(k)
			if _height_at_ad(LAKE_C.x + rr * cos(th), LAKE_C.y + rr * sin(th)) <= WATER_Y:
				last_r = rr
		print("lac rayon ", ray[0], " (contour effectif)=", last_r, " m")
		if ray[0] == "est" or ray[0] == "ouest":
			eff_x += last_r
		else:
			eff_z += last_r
	print("lac: largeur effective du contour x=", eff_x, " m ; z=", eff_z, " m (cible ~55 x 45 m)")
	if _height_at_ad(LAKE_C.x, LAKE_C.y) > LAKE_BOTTOM_Y + 0.01:
		push_error("Fond du lac pas a -3 m")
	if lake_in_max > WATER_Y or lake_out_min < WATER_Y:
		push_error("Ligne d'eau du lac incoherente")
	if eff_x < 52.0 or eff_x > 60.0 or eff_z < 42.0 or eff_z > 49.0:
		push_error("Dimensions effectives du lac hors tolerance : " + str(eff_x) + " x " + str(eff_z))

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
	if over_out > 0:
		push_error("Pente > 35 deg hors montagnes")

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
		var sm := _shore_mask(p.x, p.z, H_BASE[i], RIVER_DIST[i])
		cols[i] = _vertex_color(p.x, p.z, p.y, NORMALS[i], sm.x > 0.5, sm.y)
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

func _make_water_mesh() -> ArrayMesh:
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
				if minf(H[tri[0]], minf(H[tri[1]], H[tri[2]])) < WATER_Y:
					var base := verts.size()
					for vi in range(3):
						var p := _vpos(tri[vi])
						verts.append(Vector3(p.x, WATER_Y, p.z))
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
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	print("eau: triangles=", idx.size() / 3, " sommets=", verts.size(), " y=", WATER_Y)
	return mesh

func _write_water_resources() -> void:
	var mesh := _make_water_mesh()
	var err := ResourceSaver.save(mesh, "res://scenes/terrain_eau.res")
	print("save terrain_eau.res err=", err)

func _make_water_material() -> ShaderMaterial:
	var sh: Shader = load("res://scripts/eau.gdshader")
	if sh == null:
		push_error("Shader scripts/eau.gdshader introuvable")
	var mat := ShaderMaterial.new()
	mat.resource_name = "Materiau_Eau"
	mat.shader = sh
	mat.set_shader_parameter("eau_claire", Color(0.20, 0.56, 0.58, 0.62))
	mat.set_shader_parameter("eau_profonde", Color(0.07, 0.32, 0.45, 0.78))
	mat.set_shader_parameter("amplitude_vague", 0.04)
	mat.set_shader_parameter("vitesse_vague", 0.55)
	return mat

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

	# Surface d'eau : uniquement visuelle, aucun StaticBody3D / collision.
	var eau := MeshInstance3D.new()
	eau.name = "Eau"
	eau.mesh = load("res://scenes/terrain_eau.res")
	eau.material_override = _make_water_material()
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(eau)
	eau.owner = root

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

func _verify_saved_scene() -> void:
	var ps: PackedScene = load("res://scenes/terrain.tscn")
	if ps == null:
		push_error("terrain.tscn illisible apres sauvegarde")
		return
	var root := ps.instantiate()
	var collision := root.get_node_or_null("Sol/Collision")
	var eau := root.get_node_or_null("Eau") as MeshInstance3D
	if collision == null:
		push_error("Collision du terrain manquante")
	if eau == null or eau.mesh == null:
		push_error("Noeud Eau manquant ou sans mesh")
	else:
		var verts: PackedVector3Array = eau.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var dy := 0.0
		for v in verts:
			dy = maxf(dy, absf(v.y - WATER_Y))
		var mat := eau.material_override as ShaderMaterial
		var shader_path := "aucun"
		if mat != null and mat.shader != null:
			shader_path = mat.shader.resource_path
		print("verif scene: Eau=", eau.get_class(), " enfants=", eau.get_child_count(), " triangles=", verts.size() / 3, " ecart max y vs -0.6=", dy, " ombre=", eau.cast_shadow, " shader=", shader_path)
		if eau.get_child_count() != 0:
			push_error("Le noeud Eau ne doit porter aucune collision")
		if dy > 1e-5:
			push_error("La surface d'eau n'est pas plate a y=-0.6")
		if mat == null or shader_path == "":
			push_error("Materiau ou shader d'eau manquant")
	print("verif scene: Sol/Collision present=", collision != null)
	root.free()
