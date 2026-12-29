extends RefCounted
## =============================================================================
## pilote_sol.gd — Ce que le pilote pense du sol, comme un joueur qui regarde devant lui
## =============================================================================
##   var sol := PiloteSol.new(terrain)
##   sol.mene_a(dalle, devant, ici)       # peut-on aller d'ici à cette arche, à pied et en sautant ?
##   sol.prix(plan, devant, ici)          # ce que coûterait la chute de cette zone
##   sol.sortie(ici)                      # de quoi s'écarter d'un coup qui tombe sur soi ?
##
## Une zone tombe là où l'on se tient. Bien placé, on perd du sol qui ne sert plus ; mal
## placé, on coupe le chemin de la prochaine arche. Le prix d'une zone est donc le sol d'où
## l'on ne pourrait plus la rejoindre, bien plus que les mètres carrés qui tombent.
## Il ne lit que ce qui se voit : le sol des deux dalles et les arches, là dès le début.

const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const Dalle := preload("res://scripts/gestes/dalle.gd")
const VERS_L_ARCHE := 3.0    # une case d'où l'on rejoint l'arche, par rapport à une case perdue
const COUPE := 60.0          # en cases : se retrouver soi-même du mauvais côté
const SORTIE_M := [6.5, 8.0] # hors du coup le plus large, atteint à la course avant qu'il tombe
const TROU_M := 4.5          # ce qu'un saut pressé passe sans risque, plein élan ou presque

var terrain: Terrain
var _reliees := {}           # dalle -> [ses changements, l'arche, les cases d'où l'on y va]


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


## En cases. [param ici] : où l'on se tiendra quand elle tombera, à quelques pas près.
func prix(plan: Terrain.Effondrement, devant: Vector3, ici: Vector3) -> float:
	var sures := terrain.cases_sures(terrain.bas)
	var avant := reliees(terrain.bas, devant)
	var tombent := {}
	var utiles := false
	for case: Vector2i in sures:
		if plan.touche(terrain._au_pas(case)):
			tombent[case] = true
			utiles = utiles or avant.has(case)
	if tombent.is_empty():
		return 0.0
	if not utiles:
		return tombent.size()
	var restent := sures.duplicate()
	for case: Vector2i in tombent:
		restent.erase(case)
	var apres := _d_ou(restent.duplicate(), devant) if devant != Vector3.INF else restent
	var refuge: Variant = _case_pres_de(restent, ici)
	return tombent.size() + VERS_L_ARCHE * (avant.size() - apres.size()) \
		+ (COUPE if refuge == null or not apres.has(refuge) else 0.0)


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
