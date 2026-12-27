extends RefCounted
## Coeur de calcul du pipeline : applique les modifications declarees en
## donnees (terrain_modifications.json) a une grille de base (la source de
## verite). Fonction pure, sans effet de bord (aucune lecture/ecriture de
## fichier .res) : c'est ce qui permet de la reutiliser aussi bien dans
## l'outil de generation (outils/generer_terrain.gd, qui ajoute les
## garde-fous et l'ecriture des .res) que dans les scripts de preuve/comparaison
## (qui n'ecrivent jamais de .res).
##
## Types de modification geres (voir README_terrain.md) :
##   zone_plate, bosse, lac_irregulier, riviere

const TerrainLib = preload("res://outils/terrain_lib.gd")
const N := TerrainLib.N

static func _v2(arr) -> Vector2:
	return Vector2(float(arr[0]), float(arr[1]))

static func _couleur(arr, defaut: Color) -> Color:
	if arr == null:
		return defaut
	if arr.size() >= 4:
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
	return Color(float(arr[0]), float(arr[1]), float(arr[2]))

# ---------------------------------------------------------------- lac irregulier
static func _lac_rs(theta: float, cfg: Dictionary) -> float:
	var ax: float = cfg.get("demi_axe_x", 20.0)
	var az: float = cfg.get("demi_axe_z", 20.0)
	var c := cos(theta)
	var s := sin(theta)
	var r_ell := 1.0 / sqrt((c / ax) * (c / ax) + (s / az) * (s / az))
	var k := 1.0
	for harm in cfg.get("harmoniques", []):
		k += float(harm.get("amp", 0.0)) * sin(float(harm.get("freq", 1.0)) * theta + float(harm.get("phase", 0.0)))
	return r_ell * k

static func _lac_hauteur(x: float, z: float, base_h: float, cfg: Dictionary, niveau_eau: float) -> float:
	var centre := _v2(cfg["centre"])
	var dx := x - centre.x
	var dz := z - centre.y
	var r := sqrt(dx * dx + dz * dz)
	var rs := _lac_rs(atan2(dz, dx), cfg)
	var d_in := rs - r
	var fond_y: float = cfg.get("fond_y", -3.0)
	var largeur_int: float = cfg.get("largeur_interieure", 6.5)
	if d_in > 0.0:
		return niveau_eau + (fond_y - niveau_eau) * TerrainLib.rampe(d_in / largeur_int)
	var d_out := -d_in
	var berge_min: float = cfg.get("berge_min", 7.0)
	var berge_facteur: float = cfg.get("berge_facteur", 2.5)
	var w: float = maxf(berge_min, berge_facteur * maxf(base_h - niveau_eau, 0.0))
	if d_out >= w:
		return base_h
	var cible: float = maxf(base_h, niveau_eau + 0.1)
	return lerpf(niveau_eau, cible, TerrainLib.rampe(d_out / w))

# ---------------------------------------------------------------- riviere (trace + sculpte)
static func construire_riviere(cfg: Dictionary) -> Dictionary:
	var ctrl: Array = []
	for p in cfg["points_controle"]:
		ctrl.append(_v2(p))
	var pas: int = cfg.get("pas_courbe", 24)
	var meandre_facteur: float = cfg.get("meandre_facteur", 0.11)
	var meandre_min: float = cfg.get("meandre_min", 4.5)
	var meandre_max: float = cfg.get("meandre_max", 8.0)
	var count := ctrl.size()
	var tangentes: Array = []
	for i in range(count):
		if i == 0:
			tangentes.append(ctrl[1] - ctrl[0])
		elif i == count - 1:
			tangentes.append(ctrl[i] - ctrl[i - 1])
		else:
			tangentes.append((ctrl[i + 1] - ctrl[i - 1]) * 0.5)
	var pts := PackedVector2Array()
	for i in range(count - 1):
		var p0: Vector2 = ctrl[i]
		var p1: Vector2 = ctrl[i + 1]
		var m0: Vector2 = tangentes[i]
		var m1: Vector2 = tangentes[i + 1]
		var longueur: float = p0.distance_to(p1)
		var amplitude: float = clampf(longueur * meandre_facteur, meandre_min, meandre_max)
		var signe: float = 1.0 if i % 2 == 0 else -1.0
		for s in range(pas):
			if i > 0 and s == 0:
				continue
			var u := float(s) / float(pas)
			var p := TerrainLib.hermite(p0, p1, m0, m1, u)
			var pu := TerrainLib.hermite(p0, p1, m0, m1, minf(u + 0.001, 1.0)) - TerrainLib.hermite(p0, p1, m0, m1, maxf(u - 0.001, 0.0))
			var nrm := Vector2(-pu.y, pu.x).normalized()
			var offset := signe * amplitude * pow(sin(PI * u), 2.0)
			pts.append(p + nrm * offset)
		pts.append(p1)
	var seg_a := PackedVector2Array()
	var seg_b := PackedVector2Array()
	for i in range(pts.size() - 1):
		seg_a.append(pts[i])
		seg_b.append(pts[i + 1])
	return {"a": seg_a, "b": seg_b}

static func dist_riviere(x: float, z: float, riv: Dictionary) -> float:
	var p := Vector2(x, z)
	var best := 1e18
	var a_arr: PackedVector2Array = riv["a"]
	var b_arr: PackedVector2Array = riv["b"]
	for i in range(a_arr.size()):
		var a := a_arr[i]
		var ab := b_arr[i] - a
		var l2 := ab.length_squared()
		var t := 0.0
		if l2 > 1e-12:
			t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * t
		var d2 := p.distance_squared_to(q)
		if d2 < best:
			best = d2
	return sqrt(best)

static func _riviere_largeur_berge(base_h: float, edge_d: float, cfg: Dictionary, niveau_eau: float) -> float:
	var seuil_gorge: float = cfg.get("seuil_gorge_bord", TerrainLib.EDGE_MOUNTAIN)
	if edge_d < seuil_gorge:
		return cfg.get("berge_gorge", 14.0)
	return maxf(cfg.get("berge_min", 6.0), float(cfg.get("berge_facteur", 3.0)) * maxf(base_h - niveau_eau, 0.0))

static func _riviere_hauteur(x: float, z: float, d: float, base_h: float, cfg: Dictionary, niveau_eau: float) -> float:
	var demi_eau: float = cfg.get("demi_largeur_eau", 4.0)
	var demi_fond: float = cfg.get("demi_largeur_fond", 2.0)
	var fond_y: float = cfg.get("fond_y", -1.5)
	if d <= demi_eau:
		if d <= demi_fond:
			return fond_y
		var u := (d - demi_fond) / (demi_eau - demi_fond)
		return fond_y + (niveau_eau - fond_y) * (1.0 - TerrainLib.rampe(1.0 - u))
	var w := _riviere_largeur_berge(base_h, TerrainLib.edge_dist(x, z), cfg, niveau_eau)
	if d >= demi_eau + w:
		return base_h
	var t := (d - demi_eau) / w
	var cible: float = maxf(base_h, niveau_eau + 0.1)
	return lerpf(niveau_eau, cible, TerrainLib.rampe(t))

# ---------------------------------------------------------------- bosse (montagne / colline)
static func _bosse_hauteur(x: float, z: float, base_h: float, cfg: Dictionary) -> float:
	var centre := _v2(cfg["centre"])
	var rayon: float = cfg.get("rayon", 20.0)
	var d := Vector2(x, z).distance_to(centre)
	if d >= rayon:
		return base_h
	var t := 1.0 - d / rayon
	return base_h + float(cfg.get("hauteur_ajoutee", 5.0)) * smoothstep(0.0, 1.0, t)

# ---------------------------------------------------------------- zone plate
static func _plate_dist(x: float, z: float, cfg: Dictionary) -> float:
	var forme: String = cfg.get("forme", "cercle")
	if forme == "cercle":
		var centre := _v2(cfg["centre"])
		return maxf(0.0, Vector2(x, z).distance_to(centre) - float(cfg.get("rayon", 10.0)))
	elif forme == "rectangle":
		var pmin := _v2(cfg["min"])
		var pmax := _v2(cfg["max"])
		var dx: float = maxf(maxf(pmin.x - x, 0.0), x - pmax.x)
		var dz: float = maxf(maxf(pmin.y - z, 0.0), z - pmax.y)
		return sqrt(dx * dx + dz * dz)
	elif forme == "couloir":
		var a := _v2(cfg["a"])
		var b := _v2(cfg["b"])
		var ab := b - a
		var l2 := ab.length_squared()
		var t := 0.0
		if l2 > 1e-9:
			t = clampf((Vector2(x, z) - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * t
		return maxf(0.0, Vector2(x, z).distance_to(q) - float(cfg.get("rayon", 4.0)))
	return 1e9

static func _plate_hauteur(x: float, z: float, base_h: float, cfg: Dictionary) -> float:
	var d := _plate_dist(x, z, cfg)
	var marge: float = cfg.get("marge_transition", 8.0)
	var cible: float = cfg.get("hauteur", 0.0)
	if d <= 0.0:
		return cible
	if d < marge:
		return lerpf(cible, base_h, smoothstep(0.0, 1.0, d / marge))
	return base_h

## Repartit les entrees de data["modifications"] par type. Les rivieres recoivent
## en plus leur trace precalculee (cle "_trace").
static func classer_modifications(mods: Array) -> Dictionary:
	var plates: Array = []
	var bosses: Array = []
	var lacs: Array = []
	var rivieres: Array = []
	var inconnues: Array = []
	for m in mods:
		var t: String = m.get("type", "")
		if t == "zone_plate":
			plates.append(m)
		elif t == "bosse":
			bosses.append(m)
		elif t == "lac_irregulier":
			lacs.append(m)
		elif t == "riviere":
			var riv: Dictionary = m.duplicate()
			riv["_trace"] = construire_riviere(m)
			rivieres.append(riv)
		else:
			inconnues.append(t)
	return {"plates": plates, "bosses": bosses, "lacs": lacs, "rivieres": rivieres, "inconnues": inconnues}

## Applique toutes les modifications a (h_base, col_base) et renvoie :
##   h, couleurs, normales, touche (hauteur modifiee), a_recalculer (halo couleur),
##   base_pour_eau (relief sec, avant toute eau -- sert aussi au rapport de zone)
static func appliquer(h_base: PackedFloat32Array, col_base: PackedColorArray, data: Dictionary) -> Dictionary:
	var eau_cfg: Dictionary = data.get("eau", {})
	var niveau_eau: float = eau_cfg.get("niveau", -0.6)
	var mods: Array = data.get("modifications", [])
	var classees := classer_modifications(mods)
	var mods_plates: Array = classees["plates"]
	var mods_bosses: Array = classees["bosses"]
	var mods_lacs: Array = classees["lacs"]
	var mods_rivieres: Array = classees["rivieres"]

	var h := h_base.duplicate()
	var touche := PackedByteArray()
	touche.resize(N * N)
	touche.fill(0)

	for iz in range(N):
		for ix in range(N):
			var idx := iz * N + ix
			var x := -TerrainLib.HALF + float(ix) * TerrainLib.STEP
			var z := -TerrainLib.HALF + float(iz) * TerrainLib.STEP
			var val: float = h[idx]
			for cfg in mods_plates:
				val = _plate_hauteur(x, z, val, cfg)
			for cfg in mods_bosses:
				val = _bosse_hauteur(x, z, val, cfg)
			if absf(val - h[idx]) > 1e-6:
				touche[idx] = 1
			h[idx] = val

	var base_pour_eau := h.duplicate()
	if mods_lacs.size() > 0 or mods_rivieres.size() > 0:
		for iz in range(N):
			for ix in range(N):
				var idx := iz * N + ix
				var x := -TerrainLib.HALF + float(ix) * TerrainLib.STEP
				var z := -TerrainLib.HALF + float(iz) * TerrainLib.STEP
				var base_h: float = base_pour_eau[idx]
				var meilleur := base_h
				for cfg in mods_lacs:
					meilleur = minf(meilleur, _lac_hauteur(x, z, base_h, cfg, niveau_eau))
				for riv in mods_rivieres:
					var d := dist_riviere(x, z, riv["_trace"])
					meilleur = minf(meilleur, _riviere_hauteur(x, z, d, base_h, riv, niveau_eau))
				if absf(meilleur - base_h) > 1e-6:
					touche[idx] = 1
				h[idx] = meilleur

	var normales := TerrainLib.build_normals(h)

	var a_recalculer := PackedByteArray()
	a_recalculer.resize(N * N)
	a_recalculer.fill(0)
	for iz in range(N):
		for ix in range(N):
			if touche[iz * N + ix] == 1:
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var jx := ix + dx
						var jz := iz + dz
						if jx >= 0 and jx < N and jz >= 0 and jz < N:
							a_recalculer[jz * N + jx] = 1

	var palette := {"niveau_eau": niveau_eau}
	var palette_cfg: Dictionary = eau_cfg.get("palette_berges", {})
	for cle in palette_cfg:
		palette[cle] = _couleur(palette_cfg[cle], Color.WHITE)

	var couleurs := col_base.duplicate()
	var n_recalcules := 0
	for iz in range(N):
		for ix in range(N):
			var idx := iz * N + ix
			if a_recalculer[idx] == 0:
				continue
			n_recalcules += 1
			var x := -TerrainLib.HALF + float(ix) * TerrainLib.STEP
			var z := -TerrainLib.HALF + float(iz) * TerrainLib.STEP
			var base_h: float = base_pour_eau[idx]
			var pres := false
			var t_out := 0.0
			for cfg in mods_lacs:
				var centre := _v2(cfg["centre"])
				var dxl := x - centre.x
				var dzl := z - centre.y
				var r := sqrt(dxl * dxl + dzl * dzl)
				var rs := _lac_rs(atan2(dzl, dxl), cfg)
				if r <= rs:
					pres = true
					t_out = 0.0
				else:
					var d_out := r - rs
					var w: float = maxf(cfg.get("berge_min", 7.0), float(cfg.get("berge_facteur", 2.5)) * maxf(base_h - niveau_eau, 0.0))
					if d_out < w:
						pres = true
						t_out = maxf(t_out, d_out / w)
			for riv in mods_rivieres:
				var d := dist_riviere(x, z, riv["_trace"])
				var demi_eau: float = riv.get("demi_largeur_eau", 4.0)
				if d <= demi_eau:
					pres = true
					t_out = 0.0
				else:
					var w2 := _riviere_largeur_berge(base_h, TerrainLib.edge_dist(x, z), riv, niveau_eau)
					var d_out2 := d - demi_eau
					if d_out2 < w2:
						pres = true
						t_out = maxf(t_out, d_out2 / w2)
			couleurs[idx] = TerrainLib.vertex_color(x, z, h[idx], normales[idx], pres, t_out, palette)

	var a_de_leau := false
	for v in h:
		if v < niveau_eau:
			a_de_leau = true
			break

	return {
		"h": h,
		"couleurs": couleurs,
		"normales": normales,
		"touche": touche,
		"a_recalculer": a_recalculer,
		"n_touches": _compter(touche),
		"n_recalcules": n_recalcules,
		"base_pour_eau": base_pour_eau,
		"niveau_eau": niveau_eau,
		"a_de_leau": a_de_leau,
		"eau_cfg": eau_cfg,
		"mods_lacs": mods_lacs,
		"mods_rivieres": mods_rivieres,
		"mods_plates": mods_plates,
		"mods_bosses": mods_bosses,
		"inconnues": classees["inconnues"],
	}

static func _compter(octets: PackedByteArray) -> int:
	var n := 0
	for o in octets:
		if o == 1:
			n += 1
	return n
