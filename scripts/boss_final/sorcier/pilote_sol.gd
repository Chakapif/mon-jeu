extends RefCounted
## =============================================================================
## pilote_sol.gd — Ce que le pilote pense du sol, comme un joueur qui regarde devant lui
## =============================================================================
##   var sol := PiloteSol.new(terrain)
##   sol.mene_a(dalle, devant, ici)       # peut-on aller d'ici à cette arche, à pied et en sautant ?
##   sol.sorties(ici)                     # de quoi s'écarter d'un coup qui tombe sur soi ?
##   sol.a_garder(dalle, depuis, arches)  # ce que vaut chaque case, pour toutes les arches à venir
##   sol.cases_de(bandes, ronds)          # les cases que prendraient ces formes
##
## Une zone tombe là où l'on se tient. Bien placé, on perd du sol qui ne sert plus ; mal
## placé, on coupe le chemin de la prochaine arche. Le prix d'une zone est donc le sol d'où
## l'on ne pourrait plus la rejoindre, bien plus que les mètres carrés qui tombent.
## Il ne lit que ce qui se voit : le sol des deux dalles et les arches, là dès le début.

const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const COUPE := 60.0          # en cases : se retrouver soi-même du mauvais côté
const SORTIE_M := [6.5, 8.0] # hors du coup le plus large, atteint à la course avant qu'il tombe
const TROU_M := 4.5          # ce qu'un saut pressé passe sans risque, plein élan ou presque
const TRES_CHER := 1000000
const SAUT_COUTE := 3        # un chemin à pied vaut mieux qu'un saut de la même longueur
const COULOIR := [6.0, 6.0, 3.0]  # ce que vaut en plus une case du chemin, puis celles à côté
const PIED_D_ARCHE := 4.0    # et une case tout près d'une arche à venir
const PIED_CASES := 5.0      # jusqu'où, en cases
const BIENTOT := [1.0, 0.6, 0.4, 0.3, 0.25]  # l'arche de ce duel d'abord, puis les suivantes

var terrain: Terrain
var _reliees := {}           # dalle -> [ses changements, l'arche, les cases d'où l'on y va]
var _valeurs := {}           # dalle -> [ses changements, combien d'arches à venir, ce que vaut chaque case]


func _init(le_terrain: Terrain) -> void:
	terrain = le_terrain


## Les cases de cette dalle d'où l'on rejoint [param devant] à pied et en sautant, sans dash.
func reliees(dalle: Node3D, devant: Vector3) -> Dictionary:
	if devant == Vector3.INF:
		return terrain.cases_sures(dalle)
	var connu: Array = _reliees.get(dalle, [])
	if connu.is_empty() or connu[0] != dalle.changements or connu[1] != devant:
		connu = [dalle.changements, devant, _d_ou(terrain.cases_sures(dalle).duplicate(), devant)]
		_reliees[dalle] = connu
	return connu[2]


func mene_a(dalle: Node3D, devant: Vector3, ici: Vector3) -> bool:
	var case: Variant = _case_pres_de(terrain.cases_sures(dalle), ici)
	return case != null and reliees(dalle, devant).has(case)


# Celle de ce point, ou la plus proche.
func _case_pres_de(cases: Dictionary, point: Vector3) -> Variant:
	var ici: Vector3 = terrain.monde.to_local(point) / Terrain.PAS_M
	var case := Vector2i(roundi(ici.x - Terrain.DECALE.x), roundi(ici.z - Terrain.DECALE.y))
	return case if cases.has(case) else terrain._la_plus_proche(cases, point)


func _d_ou(cases: Dictionary, devant: Vector3) -> Dictionary:
	var pied: Variant = terrain._la_plus_proche(cases, devant)
	var trouvees := {}
	# Son sol ne casse jamais : s'il n'y a rien tout près, c'est qu'on la cherche mal.
	if pied == null or Terrain._a_plat(terrain._au_pas(pied), devant) > 3.0:
		return trouvees
	for case: Vector2i in terrain._groupe_de(cases, pied):
		trouvees[case] = true
	return trouvees


## Combien de côtés, sur douze, où courir, ou sauter un trou de [param trou] m au plus, si un
## coup tombe ici.
func sorties(ici: Vector3, trou := TROU_M) -> int:
	var total := 0
	for i in 12:
		var sens := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.0)
		if SORTIE_M.any(func(loin: float) -> bool:
				return _debout(ici + sens * loin) and droit(ici, ici + sens * loin, trou)):
			total += 1
	return total


## Vrai si l'on y va tout droit, en sautant les trous du chemin, de [param trou_max] m au plus.
func droit(depart: Vector3, fin: Vector3, trou_max := TROU_M) -> bool:
	var pas := ceili(Terrain._a_plat(depart, fin) / 0.5)
	var trou := 0.0
	for i in range(1, pas + 1):
		if terrain.porte(depart.lerp(fin, float(i) / pas)):
			trou = 0.0
		else:
			trou += Terrain._a_plat(depart, fin) / pas
			if trou > trou_max:
				return false
	return trou == 0.0


func _debout(point: Vector3) -> bool:
	return Terrain.entoure(terrain.bas, terrain.bas.to_local(point))


# --- Garder un chemin pour toutes les arches à venir ------------------------------------------

## case -> ce que coûterait sa chute : 1, bien plus sur le chemin qui mène de [param depuis] (le
## milieu) à chacune de ces [param arches], dans l'ordre où elles viennent.
## Le sol des arches déjà passées ne sert plus : c'est là qu'il faut attirer les zones.
func a_garder(dalle: Node3D, depuis: Vector3, arches: Array) -> Dictionary:
	var connu: Array = _valeurs.get(dalle, [])
	if not connu.is_empty() and connu[0] == dalle.changements and connu[1] == arches.size():
		return connu[2]
	var cases := terrain.cases_sures(dalle)
	var valeurs := {}
	for case: Vector2i in cases:
		valeurs[case] = 1.0
	if not arches.is_empty() and not cases.is_empty():
		var venues := _chemins_depuis(cases, terrain._la_plus_proche(cases, depuis))
		for i in arches.size():
			var poids: float = BIENTOT[mini(i, BIENTOT.size() - 1)]
			var pied: Vector2i = terrain._la_plus_proche(cases, arches[i])
			_ajouter_autour(valeurs, {pied: true}, PIED_CASES, func(_loin: float) -> float: return PIED_D_ARCHE * poids)
			var chemin := {}
			var case: Variant = pied if venues.has(pied) else null
			while case != null:
				chemin[case] = true
				case = venues[case]
			_ajouter_autour(valeurs, chemin, COULOIR.size() - 1.0, func(loin: float) -> float: return COULOIR[floori(loin)] * poids)
	_valeurs[dalle] = [dalle.changements, arches.size(), valeurs]
	return valeurs


func _ajouter_autour(valeurs: Dictionary, cases: Dictionary, rayon: float, combien: Callable) -> void:
	var pres := {}
	var loin := ceili(rayon)
	for case: Vector2i in cases:
		for x in range(-loin, loin + 1):
			for z in range(-loin, loin + 1):
				var ecart := Vector2(x, z).length()
				var la := case + Vector2i(x, z)
				if ecart <= rayon and valeurs.has(la):
					pres[la] = minf(pres.get(la, INF), ecart)
	for case: Vector2i in pres:
		valeurs[case] += combien.call(pres[case])


# case -> celle d'où l'on y vient, par le chemin qui demande le moins de sauts ; null au départ.
func _chemins_depuis(cases: Dictionary, depart: Vector2i) -> Dictionary:
	var portee := (float(terrain.reglages["saut_sur_m"]) + 2.0 * Terrain.PIEDS) / Terrain.PAS_M
	var sauts: Array = []        # [l'écart, son prix]
	for x in range(-floori(portee), floori(portee) + 1):
		for z in range(-floori(portee), floori(portee) + 1):
			var loin := Vector2(x, z).length()
			if loin <= portee and maxi(absi(x), absi(z)) > 1:
				sauts.append([Vector2i(x, z), roundi(loin * 2.0 * SAUT_COUTE)])
	var prix := {depart: 0}
	var venues := {depart: null}
	var files: Array = [[depart]]  # celles à voir, rangées par prix
	var rang := 0
	while rang < files.size():
		for case: Vector2i in files[rang]:
			if prix[case] != rang:
				continue  # rejointe entre-temps par un chemin plus court
			var au_bord := false
			for x in range(-1, 2):
				for z in range(-1, 2):
					var voisine := case + Vector2i(x, z)
					if cases.has(voisine):
						_noter_un_pas(case, voisine, rang + (3 if x != 0 and z != 0 else 2), prix, venues, files)
					else:
						au_bord = true
			if au_bord:
				for saut: Array in sauts:
					if cases.has(case + saut[0]):
						_noter_un_pas(case, case + saut[0], rang + saut[1], prix, venues, files)
		rang += 1
	return venues


func _noter_un_pas(de: Vector2i, vers: Vector2i, total: int, prix: Dictionary, venues: Dictionary, files: Array) -> void:
	if total >= prix.get(vers, TRES_CHER):
		return
	prix[vers] = total
	venues[vers] = de
	while files.size() <= total:
		files.append([])
	files[total].append(vers)


## Les cases que couvriraient ces [param bandes] ([d'où, vers où, largeur], dans le monde) et ces
## [param ronds] ([centre, rayon]) : à vue d'œil, assez pour comparer deux places.
func cases_de(bandes: Array, ronds: Array) -> Dictionary:
	var trouvees := {}
	for bande: Array in bandes:
		var a := _en_cases(bande[0])
		var b := _en_cases(bande[1])
		var sens := (b - a).normalized()
		var demi: float = bande[2] / 2.0 / Terrain.PAS_M
		var de_cote := ceili(demi / 0.9)
		for i in ceili(a.distance_to(b) / 0.9) + 1:
			for j in range(-de_cote, de_cote + 1):
				trouvees[Vector2i((a + sens * minf(i * 0.9, a.distance_to(b)) + sens.orthogonal() * clampf(j * 0.9, -demi, demi)).round())] = true
	for rond: Array in ronds:
		var centre := _en_cases(rond[0])
		var rayon: float = rond[1] / Terrain.PAS_M
		for x in range(floori(centre.x - rayon), ceili(centre.x + rayon) + 1):
			for z in range(floori(centre.y - rayon), ceili(centre.y + rayon) + 1):
				if centre.distance_to(Vector2(x, z)) <= rayon:
					trouvees[Vector2i(x, z)] = true
	return trouvees


func _en_cases(point: Vector3) -> Vector2:
	var ici: Vector3 = terrain.monde.to_local(point) / Terrain.PAS_M
	return Vector2(ici.x, ici.z) - Terrain.DECALE


## Ce que vaut le sol de cette dalle qui tomberait avec ces cases.
func valeur_de(tombent: Dictionary, valeurs: Dictionary) -> float:
	var total := 0.0
	for case: Vector2i in tombent:
		total += valeurs.get(case, 0.0)
	return total


## Vrai si, ces cases tombées, on ne va plus à [param devant] sur cette dalle, d'où l'on sera.
func couperait(tombent: Dictionary, dalle: Node3D, devant: Vector3, ici: Vector3) -> bool:
	if devant == Vector3.INF:
		return false
	var restent := terrain.cases_sures(dalle).duplicate()
	for case: Vector2i in tombent:
		restent.erase(case)
	var refuge: Variant = _case_pres_de(restent, ici)
	return refuge == null or not _d_ou(restent, devant).has(refuge)
