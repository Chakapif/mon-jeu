extends RefCounted
## =============================================================================
## a_l_oeil.gd — Quête 12 : traverser le labyrinthe sans connaître son plan
## =============================================================================
## Répond à une question du jeu : un joueur trouve-t-il la sortie seul ? Le pilote ne lit ni le
## plan ni les chemins (murs.gd, trajet et voisines). Il a ce qu'un joueur a :
##   - ses yeux : un rayon à hauteur d'œil vers chaque passage à moins de VUE_M ; rien devant, il est
##     ouvert ; un mur en travers, il est fermé ; caché par un autre mur, il ne sait pas ;
##   - la taille des cases, et où est le parvis (Talos dépasse des murs) ;
##   - sa mémoire des passages vus, et le mugissement, qu'on entend : les murs ont pu bouger, ce qu'il
##     se rappelle ne vaut plus qu'à moitié.
## Il va au plus court en supposant ouvert ce qu'il n'a pas vu, et change d'avis en voyant.
##   var oeil := ALOeil.new(murs, monde, heros)
##   var case := oeil.prochaine(ici, sortie)     la case voisine où aller, ou -1

const VUE_M := 40.0
const OEIL_M := 1.6
const REGARDE_S := 0.2

var vus := {}             # passage « a-b » -> [ouvert, mugissement où il l'a vu]
var cases := {}           # case -> combien de fois il y est entré

var _murs: Node
var _monde: Node3D
var _heros: CharacterBody3D
var _temps := 0.0
var _regarde_a := -10.0
var _case := -1


func _init(murs: Node, monde: Node3D, heros: CharacterBody3D) -> void:
	_murs = murs
	_monde = monde
	_heros = heros


func bilan() -> String:
	var demi_tours := 0
	for c: int in cases:
		demi_tours += int(cases[c]) - 1
	return "%d cases différentes, %d fois une case déjà faite, %d passages vus" % [cases.size(), demi_tours, vus.size()]


func prochaine(ici: Vector2, sortie: int, delta: float) -> int:
	_temps += delta
	var case: int = _murs.case_de(ici.x, ici.y)
	if case != _case:
		_case = case
		cases[case] = int(cases.get(case, 0)) + 1
		_regarde_a = -10.0
	if _temps - _regarde_a >= REGARDE_S:
		_regarde_a = _temps
		_regarder()
	return _au_plus_court(case, sortie)


func _regarder() -> void:
	var ici: Vector3 = _monde.to_local(_heros.global_position)
	for case in int(_murs.large) * int(_murs.long):
		var m: Vector2 = _murs.milieu(case)
		if m.distance_to(Vector2(ici.x, ici.z)) > VUE_M:
			continue
		for autre: int in _a_cote(case):
			if autre > case:
				_voir(ici, case, autre)


# Le milieu du passage, vu ou non : un mur touché dans l'épaisseur du passage le ferme ; touché avant,
# il cache le passage.
func _voir(ici: Vector3, a: int, b: int) -> void:
	var de: Vector2 = _murs.milieu(a)
	var vers: Vector2 = _murs.milieu(b)
	var ou := (de + vers) / 2.0
	var oeil := Vector3(ici.x, ici.y + OEIL_M, ici.z)
	var but := Vector3(ou.x, ici.y + OEIL_M, ou.y)
	if Vector2(ici.x, ici.z).distance_to(ou) > 0.5:
		but += (but - oeil).normalized() * (float(_murs.epais) * 0.5 + 0.2)
	var exclus: Array[RID] = [_heros.get_rid()]
	var touche := {}
	for essai in 12:
		touche = _heros.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(_monde.to_global(oeil), _monde.to_global(but), 0xFFFFFFFF, exclus))
		if touche.is_empty() or not touche["collider"] is CharacterBody3D:
			break
		exclus.append(touche["rid"])
	var ouvert := touche.is_empty()
	if not ouvert:
		var choc: Vector3 = _monde.to_local(touche["position"])
		var axe := (vers - de).normalized()
		var ecart := Vector2(choc.x, choc.z) - ou
		if absf(ecart.dot(axe)) > float(_murs.epais) * 0.5 + 0.35 or absf(ecart.cross(axe)) > float(_murs.pas) * 0.5:
			return  # autre chose le cache
	vus["%d-%d" % [a, b]] = [ouvert, int(_murs.tour)]


func _a_cote(case: int) -> Array[int]:
	var liste: Array[int] = []
	var large: int = _murs.large
	var i := case % large
	@warning_ignore("integer_division")
	var j := case / large
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if i + d.x >= 0 and i + d.x < large and j + d.y >= 0 and j + d.y < int(_murs.long):
			liste.append((j + d.y) * large + i + d.x)
	return liste


# Vu ouvert : une case. Jamais vu : un peu plus. Vu fermé avant le dernier mugissement : cher, il a pu
# s'ouvrir. Vu fermé depuis : non. Une case déjà faite coûte aussi : un joueur n'y retourne pas de lui-même.
func _prix(a: int, b: int) -> float:
	var su: Variant = vus.get("%d-%d" % [mini(a, b), maxi(a, b)])
	var deja := 0.6 * minf(float(cases.get(b, 0)), 5.0)
	if su == null:
		return 1.4 + deja
	var frais: bool = int(su[1]) == int(_murs.tour)
	if su[0]:
		return (1.0 if frais else 1.2) + deja
	return INF if frais else 4.0 + deja


func _au_plus_court(de: int, vers: int) -> int:
	var prix := {de: 0.0}
	var venu := {}
	var reste: Array[int] = [de]
	var faites := {}
	while not reste.is_empty():
		var c := reste[0]
		for r in reste:
			c = r if prix[r] < prix[c] else c
		reste.erase(c)
		if c == vers:
			break
		faites[c] = true
		for autre in _a_cote(c):
			var p: float = prix[c] + _prix(c, autre)
			if not faites.has(autre) and p < float(prix.get(autre, INF)):
				prix[autre] = p
				venu[autre] = c
				if not autre in reste:
					reste.append(autre)
	if not venu.has(vers):
		return -1
	var case := vers
	while venu[case] != de:
		case = venu[case]
	return case
