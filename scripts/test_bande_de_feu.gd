extends SceneTree
## La zone qui brûle ne dépasse jamais le ruban dessiné.
##   godot --headless --path . -s res://scripts/test_bande_de_feu.gd

const Arc := preload("res://scripts/arc_de_feu.gd")
const MARGE := 0.4
const DELAI := 0.3

var _echecs := 0
var _nb := 0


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


func _verifier(vrai: bool, quoi: String) -> void:
	_nb += 1
	if not vrai:
		_echecs += 1
	print(("OK    " if vrai else "ECHEC ") + quoi)
