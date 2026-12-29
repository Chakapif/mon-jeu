extends SceneTree
## =============================================================================
## test_pavage.gd — Le découpage d'une dalle en morceaux irréguliers
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pavage.gd

const Pavage := preload("res://scripts/gestes/pavage.gd")
const RAYON := 30.0

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	for taille: float in [1.0, 1.5, 4.0]:
		_tester(taille)
	_tester_la_graine()
	_tester_les_groupes()
	_tester_les_appuis()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester(taille: float) -> void:
	print("\n=== Morceaux de %.2f m ===" % taille)
	var debut := Time.get_ticks_usec()
	var pavage := Pavage.new(RAYON, {"taille_m": taille})
	var duree := (Time.get_ticks_usec() - debut) / 1000.0
	var total := 0.0
	var aires := []
	var loin := 0.0
	var coins := 0
	for morceau in pavage.morceaux:
		aires.append(Pavage.aire(morceau))
		total += aires[-1]
		coins += morceau.size()
		for point in morceau:
			loin = maxf(loin, point.length())
	aires.sort()
	print("  %d morceaux, %.1f m² en moyenne (de %.1f à %.1f), %.1f points chacun, fait en %.0f ms" % [pavage.morceaux.size(),
		total / aires.size(), aires[aires.size() / 20], aires[aires.size() * 19 / 20], float(coins) / aires.size(), duree])
	_verifier(absf(total / (PI * RAYON * RAYON) - 1.0) < 0.12 and loin < RAYON + taille * 1.5, "il couvre la dalle, sans trop dépasser (%.0f m², jusqu'à %.1f m)" % [total, loin])
	_verifier(aires[aires.size() * 19 / 20] > 2.0 * aires[aires.size() / 20], "des tailles mélangées")
	_verifier(pavage.morceaux.all(Pavage._se_voit_en_entier), "le milieu de chacun voit tous ses coins")
	# Chaque bout de côté sert une fois (le tour) ou deux (en sens inverse) : ni jour, ni doublon.
	var bouts := {}
	for morceau in pavage.morceaux:
		for i in morceau.size():
			bouts[[morceau[i], morceau[(i + 1) % morceau.size()]]] = bouts.get([morceau[i], morceau[(i + 1) % morceau.size()]], 0) + 1
	_verifier(bouts.values().max() == 1, "aucun côté en double")
	# Les côtés qui ne servent qu'une fois forment le tour. Un jour entre deux morceaux ferait une boucle de plus.
	var suite := {}
	for bout: Array in bouts:
		if not bouts.has([bout[1], bout[0]]):
			suite.get_or_add(bout[0], []).append(bout[1])
	var boucles := 0
	while not suite.is_empty():
		boucles += 1
		var ici: Vector2 = suite.keys()[0]
		while suite.has(ici):
			var apres: Vector2 = suite[ici].pop_back()
			if suite[ici].is_empty():
				suite.erase(ici)
			ici = apres
	_verifier(boucles == 1, "aucun jour entre eux : un seul bord, celui du tour (%d)" % boucles)
	_verifier(pavage.groupes(func(_i: int) -> bool: return true).size() == 1, "d'un seul tenant")
	# « derriere » : le même bout de côté, vu de l'autre morceau, est bien dans l'autre sens.
	var faux := 0
	for i in pavage.morceaux.size():
		var tour := pavage.morceaux[i]
		if pavage.derriere[i].size() != tour.size():
			faux += 1
			continue
		for j in tour.size():
			var lui := pavage.derriere[i][j]
			var la_bas := pavage.morceaux[lui].find(tour[j]) if lui >= 0 else -1
			if lui >= 0 and (la_bas < 0 or pavage.morceaux[lui][posmod(la_bas - 1, pavage.morceaux[lui].size())] != tour[(j + 1) % tour.size()]):
				faux += 1
			if (lui >= 0) != bouts.has([tour[(j + 1) % tour.size()], tour[j]]):
				faux += 1
	_verifier(faux == 0, "chaque côté connaît le morceau d'en face (%d faux)" % faux)


func _tester_la_graine() -> void:
	print("\n=== La graine ===")
	var un := Pavage.new(12.0, {"graine": 3})
	_verifier(un.morceaux == Pavage.new(12.0, {"graine": 3}).morceaux, "la même graine rend le même sol")
	_verifier(un.morceaux != Pavage.new(12.0, {"graine": 4}).morceaux, "une autre en rend un autre")


# Ce qui porte vraiment : peu de formes, aucun trou, et presque rien au-dessus du vide.
func _tester_les_appuis() -> void:
	print("\n=== Ce qui porte ===")
	var pavage := Pavage.new(RAYON)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 2
	var formes := 0
	var sans_appui := 0
	var deborde := 0.0
	for morceau in pavage.morceaux:
		var parts := Pavage.sans_creux(morceau)
		formes += parts.size()
		for k in 20:
			var ici := Pavage.milieu_de(morceau) + Vector2.RIGHT.rotated(hasard.randf() * TAU) * hasard.randf() * 1.8
			var dedans := Geometry2D.is_point_in_polygon(ici, morceau)
			var porte := parts.any(func(part: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(ici, part))
			if dedans and not porte:
				sans_appui += 1
			elif porte and not dedans:
				var pres := INF
				for i in morceau.size():
					pres = minf(pres, ici.distance_to(Geometry2D.get_closest_point_to_segment(ici, morceau[i], morceau[(i + 1) % morceau.size()])))
				deborde = maxf(deborde, pres)
	_verifier(sans_appui == 0, "aucun morceau n'a de trou sous les pieds (%d)" % sans_appui)
	_verifier(deborde < 0.2, "l'appui dépasse de %.2f m au plus" % deborde)
	_verifier(formes < pavage.morceaux.size() * 2, "%d formes pour %d morceaux" % [formes, pavage.morceaux.size()])


func _tester_les_groupes() -> void:
	print("\n=== Ce qui se détache ===")
	var pavage := Pavage.new(RAYON)
	# Une bande tombe en travers, à x = 12 : il reste deux parts, la grande d'abord.
	var debout := {}
	for i in pavage.morceaux.size():
		var xs := Array(pavage.morceaux[i]).map(func(point: Vector2) -> float: return point.x)
		if xs.max() < 11.0 or xs.min() > 13.0:
			debout[i] = true
	var groupes := pavage.groupes(func(i: int) -> bool: return debout.has(i))
	_verifier(groupes.size() == 2 and groupes[0].size() > groupes[1].size(), "une bande tombée fait deux parts (%s)" % [groupes.map(func(g: PackedInt32Array) -> int: return g.size())])
	_verifier(groupes[0].size() + groupes[1].size() == debout.size(), "sans oublier un morceau")
	_verifier(Array(groupes[1]).all(func(i: int) -> bool: return Pavage.milieu_de(pavage.morceaux[i]).x > 12.0), "la petite est bien de l'autre côté")
