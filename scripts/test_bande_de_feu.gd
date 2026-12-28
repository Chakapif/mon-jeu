extends SceneTree
## La zone qui brûle ne dépasse jamais le ruban dessiné.
##   godot --headless --path . -s res://scripts/test_bande_de_feu.gd

const Arc := preload("res://scripts/arc_de_feu.gd")
const MARGE := 0.4
const DELAI := 0.3

var _echecs := 0
var _nb := 0


## Sans carte graphique, Godot ne rend pas les places des flammes : gardées au passage.
class ArcLu extends Arc:
	var nuees := []

	func _nuee(instances: Array, taille: Vector2, _bas: Color, _haut: Color, _opacite: float) -> void:
		nuees.append([instances, taille])


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	# Un arc de 250° de 10 m de rayon et 4 m de large, coupé en son milieu.
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	var coupures := {}
	var angle := 0.0
	var i := 0
	while angle <= 250.0:
		if angle < 110.0 or angle > 140.0:
			if angle > 140.0 and coupures.is_empty():
				coupures[i] = true
			var sens := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(angle))
			points.append(sens * 10.0)
			bords.append(sens * 8.0)
			bords.append(sens * 12.0)
			heures.append(1.0 + angle / 250.0)
			fumee.append(0)
			i += 1
		angle += 11.0
	var arc := Arc.new()
	root.add_child(arc)
	arc.poser(points, bords, heures, coupures, fumee)

	var dessin: Array[PackedVector2Array] = []
	for k in range(1, points.size()):
		if not coupures.has(k):
			var q := PackedVector2Array()
			for j: int in [(k - 1) * 2, (k - 1) * 2 + 1, k * 2 + 1, k * 2]:
				q.append(Vector2(bords[j].x, bords[j].z))
			dessin.append(q)

	var dehors := 0
	var morts := 0
	var dessines := 0
	var x := -15.0
	while x <= 15.0:
		var z := -15.0
		while z <= 15.0:
			var p := Vector3(x, 0.0, z)
			var vu := dessin.any(func(q: PackedVector2Array) -> bool:
				return Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), q))
			if vu:
				dessines += 1
			if arc.touche(p, p, 5.0, MARGE, DELAI, 2.0):
				morts += 1
				if not vu:
					dehors += 1
			z += 0.1
		x += 0.1
	_verifier(dehors == 0, "%d mort(s) hors du ruban dessiné, sur %d points qui brûlent" % [dehors, morts])
	_verifier(morts > dessines * 6 / 10, "la zone mortelle couvre %d %% du dessin" % [morts * 100 / dessines])

	var milieu := points[2]
	_verifier(not arc.touche(milieu, milieu, heures[2] + DELAI - 0.05, MARGE, DELAI, 2.0),
			"rien ne brûle avant que les flammes soient sorties")
	_verifier(arc.touche(milieu, milieu, heures[2] + DELAI + 0.05, MARGE, DELAI, 2.0),
			"puis le milieu brûle")

	# Traverser d'une image à l'autre : tous les bouts de 1 m à 8 m qui coupent la
	# bande, hors des bouts et de la coupure.
	var essais := 0
	var passes := 0
	for k in range(1, points.size()):
		if coupures.has(k):
			continue
		var ici := points[k - 1].lerp(points[k], 0.5)
		if k == 1 or k == points.size() - 1 or coupures.has(k - 1) or coupures.has(k + 1):
			continue
		for incline: float in [-45.0, -20.0, 0.0, 20.0, 45.0]:
			var sens := ici.normalized().rotated(Vector3.UP, deg_to_rad(incline))
			for demi: float in [3.0, 4.0, 8.0]:
				essais += 1
				if not arc.touche(ici - sens * demi, ici + sens * demi, 5.0, MARGE, DELAI, 2.0):
					passes += 1
	_verifier(passes == 0, "%d traversée(s) sans brûlure sur %d, en une image" % [passes, essais])

	# Arrêté par la barrière (boîte de 1 m, joueur de 0,4 m de rayon) : il brûle.
	var contre := points[2].lerp(points[3], 0.5)
	contre -= contre.normalized() * 0.95
	_verifier(arc.touche(contre, contre, 5.0, MARGE, DELAI, 2.0), "collé à la barrière, il brûle")

	_cas_de_la_partie()
	_mur_bas()
	_mur_en_pente()

	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


## Cas réel : arc de 15 m de rayon (bande de 6 m, irrégularité 1,5 m), joueur
## tué à 10 m du centre quand le balayage arrivait sur lui. Ici, il survit.
func _cas_de_la_partie() -> void:
	var morts := 0
	var avant := 0   # avec l'ancienne règle : un disque autour de chaque point
	var essais := 0
	for graine in 40:
		var points := PackedVector3Array()
		var bords := PackedVector3Array()
		var heures := PackedFloat32Array()
		var fumee := PackedByteArray()
		var nombre := int(ceil(15.0 * deg_to_rad(200.0) / 2.0))
		for i in nombre + 1:
			var part := float(i) / nombre
			var sens := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(80.0 + 200.0 * part))
			var rayon := 15.0 + 1.5 * sin(part * 17.0 + graine * 0.7) * sin(part * 7.0 + graine * 1.4)
			var large := 3.0 + 0.6 * sin(part * 29.0 + graine * 2.1)
			points.append(sens * rayon)
			bords.append(sens * (rayon - large))
			bords.append(sens * (rayon + large))
			heures.append(part)
			fumee.append(0)
		var arc := Arc.new()
		root.add_child(arc)
		arc.poser(points, bords, heures, {}, fumee)
		for degre in range(80, 281, 4):
			var joueur := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(degre)) * 10.0
			essais += 1
			if arc.touche(joueur, joueur, 10.0, MARGE, DELAI, 2.0):
				morts += 1
			for k in points.size():
				if joueur.distance_to(points[k]) <= arc.demis[k] + 0.4:
					avant += 1
					break
		arc.queue_free()
	_verifier(morts == 0, "à 10 m du centre : %d mort(s) sur %d essais (%d avec l'ancienne règle)"
			% [morts, essais, avant])


## Un mur bas ("hauteur") : ses flammes montent là où il cesse de brûler, et sa
## barrière reste dessous, même en pente. Sans hauteur, le grand feu d'avant.
func _mur_bas() -> void:
	for hauteur: float in [0.0, 2.0]:
		var points := PackedVector3Array()
		var bords := PackedVector3Array()
		var heures := PackedFloat32Array()
		var fumee := PackedByteArray()
		for i in 30:
			points.append(Vector3(i * 2.0, i * 0.5, 0.0))
			bords.append(points[i] + Vector3(0.0, 0.0, -2.0))
			bords.append(points[i] + Vector3(0.0, 0.0, 2.0))
			heures.append(0.0)
			fumee.append(1)
		var arc := ArcLu.new()
		root.add_child(arc)
		arc.bloquant = true
		arc.hauteur = hauteur
		arc.poser(points, bords, heures, {}, fumee)
		var barriere := []
		for i in arc._formes.size():
			var forme: CollisionShape3D = arc._formes[i]
			barriere.append(forme.position.y + forme.shape.size.y / 2.0 - minf(points[i].y, points[i + 1].y))
		var sommets := []
		for rang in 2:
			for i in arc.nuees[rang][0].size():
				var place: Transform3D = arc.nuees[rang][0][i][0]
				var sol: float = points[i / 2 if rang == 0 else i * 3].y
				var demi: float = arc.nuees[rang][1].y / 2.0 * place.basis.y.length()
				# Le dessin les étire de 0,25 à 1,25 fois (FLAMME) : au repos, au plus haut, au plus bas.
				sommets.append([place.origin.y - sol + demi * 0.75, place.origin.y - sol + demi * 1.25, place.origin.y - sol - demi * 1.25])
		var flammes := sommets.slice(0, 60)
		var hautes: float = flammes.map(func(s: Array) -> float: return s[1]).max()
		var moyenne: float = flammes.reduce(func(a: float, s: Array) -> float: return a + s[0], 0.0) / 60.0
		var bas_de_fumee: float = sommets.slice(60).map(func(s: Array) -> float: return s[2]).min()
		print("  hauteur %.0f : barrière %.2f à %.2f m, flammes %.1f m en moyenne et %.1f au plus, fumée dès %.1f m" % [hauteur,
			barriere.min(), barriere.max(), moyenne, hautes, bas_de_fumee])
		if hauteur == 0.0:
			_verifier(is_equal_approx(barriere.min(), 8.5) and hautes > 8.0, "sans hauteur : le grand mur d'avant")
		else:
			_verifier(barriere.max() < hauteur and barriere.min() > 1.6, "la barrière s'arrête juste sous ce qui brûle")
			_verifier(moyenne > 1.5 and moyenne < 2.0 and hautes < 2.5, "les flammes montent à deux mètres")
			_verifier(bas_de_fumee > 1.9, "la fumée reste au-dessus des flammes")
		arc.queue_free()


## Un mur en pente, en montée puis en descente (50 cm tous les 2 m). Bas : il brûle
## partout jusqu'à 2 m du sol au moins, et qui tient debout sur sa barrière brûle.
## Le grand feu et les flaques se comptent toujours depuis le second point du tronçon.
func _mur_en_pente() -> void:
	for hauteur: float in [2.0, 0.0]:
		var points := PackedVector3Array()
		var bords := PackedVector3Array()
		var heures := PackedFloat32Array()
		var fumee := PackedByteArray()
		for i in 21:
			points.append(Vector3(i * 2.0, 0.5 * (i if i <= 10 else 20 - i), 0.0))
			bords.append(points[i] + Vector3(0.0, 0.0, -2.0))
			bords.append(points[i] + Vector3(0.0, 0.0, 2.0))
			heures.append(0.0)
			fumee.append(0)
		var arc := Arc.new()
		root.add_child(arc)
		arc.bloquant = true
		arc.hauteur = hauteur
		arc.poser(points, bords, heures, {}, fumee)
		var tue := func(ou: Vector3) -> bool: return arc.touche(ou, ou, 5.0, MARGE, DELAI, hauteur if hauteur > 0.0 else 8.0)
		if hauteur > 0.0:
			var trop_bas := INF
			for k in range(10, 391):
				var x := k * 0.1
				var sol := points[int(x / 2.0)].lerp(points[int(x / 2.0) + 1], fmod(x, 2.0) / 2.0)
				var haut := 0.0
				while haut < 4.0 and tue.call(sol + Vector3.UP * haut):
					haut += 0.05
				trop_bas = minf(trop_bas, haut)
			_verifier(trop_bas > hauteur - 0.01, "en pente, il brûle partout jusqu'à %.2f m du sol au moins" % trop_bas)
			var debout := 0
			var essais := 0
			for forme in arc._formes:
				for k in range(-14, 15):
					var ou := Vector3(forme.position.x + k * 0.1, forme.position.y + forme.shape.size.y / 2.0, 0.0)
					if ou.x > 0.5 and ou.x < 39.5:
						essais += 1
						debout += int(not tue.call(ou))
			var pied := Vector3(2.0, 0.0, 0.0)
			arc.poser(PackedVector3Array([Vector3(0.0, 5.0, 0.0), pied]), PackedVector3Array([Vector3(0.0, 5.0, -2.0),
					Vector3(0.0, 5.0, 2.0), pied + Vector3(0.0, 0.0, -2.0), pied + Vector3(0.0, 0.0, 2.0)]),
					PackedFloat32Array([0.0, 0.0]), {}, PackedByteArray([0, 0]))
			_verifier(tue.call(Vector3(1.5, 0.0, 0.0)), "au pied d'une chute de 5 m, il brûle toujours")
			_verifier(debout == 0, "debout sur sa barrière, on brûle (%d endroit(s) sûrs sur %d)" % [debout, essais])
		else:
			var fautes := 0
			for i in range(2, 20):
				var ou := Vector3(points[i - 1].x + 0.1, 0.0, 0.0)
				fautes += int(not tue.call(ou + Vector3.UP * (points[i].y + 7.9))) + int(tue.call(ou + Vector3.UP * (points[i].y + 8.1)))
			_verifier(fautes == 0, "le grand feu en pente : 8 m au-dessus du second point, comme avant (%d écart(s))" % fautes)
		arc.queue_free()


func _verifier(vrai: bool, quoi: String) -> void:
	_nb += 1
	if not vrai:
		_echecs += 1
	print(("OK    " if vrai else "ECHEC ") + quoi)
