extends RefCounted
## =============================================================================
## place_de_maison.gd — La maison enregistrée tient-elle encore sur la carte ?
## =============================================================================
## Le relief ou le décor peut changer d'une version à l'autre. À l'ouverture,
## construction.gd demande ici, pour chaque bâtiment du joueur (des sols qui se touchent) :
##   - il tient toujours : rien ne change, au millimètre près ;
##   - le sol est monté ou descendu : il est remis à niveau, au même endroit ;
##   - eau, pente, mur ou endroit à laisser libre dessous : il est déplacé d'un bloc au
##     plus près, sur un sol libre ;
##   - pas de place, ou pas de terrain pour en juger : il reste tel quel.
## Jamais une pièce perdue : elles changent de case, pas de nombre ni de sens.

const Plan := preload("res://scripts/plan_maison.gd")
const Maison := preload("res://scripts/maison.gd")
const Calques := preload("res://scripts/calques.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const HAUT_M := 300.0  # d'où partent les rayons : au-dessus de tout relief
const JEU_M := 0.05
const MARGE_M := 0.3   # un voisin qui frôle le mur ne gêne pas
const TRAVERSES := 24  # corps (îles, toits) qu'un rayon traverse avant le terrain

var _chantier: Node3D  # construction.gd
var _plan: Plan
var _ignores: Array[RID] = []


func _init(chantier: Node3D) -> void:
	_chantier = chantier
	_plan = chantier.maison.plan
	_ignores = chantier.maison.corps_a_ignorer()


## Remet en place ce qui ne tient plus. Une fiche par bâtiment touché : {"cases" (avant),
## "y" (son plancher avant), "ecart" (Vector3, nul s'il n'a pas pu bouger), "raison", "fait"}.
func remettre() -> Array:
	var fiches := []
	for cases: Array in batiments(_plan):
		var raison := pourquoi_pas(cases)
		if raison.is_empty():
			continue
		var y: float = _plan.pieces[Plan.sol(cases[0])]["y"]
		var fiche := {"cases": cases, "y": y, "ecart": Vector3.ZERO, "raison": raison, "fait": false}
		for pas: Vector2i in _pas_du_plus_pres():
			var sols := _sols_a(cases, pas)
			if not sols.is_empty():
				_deplacer(cases, pas, sols)
				fiche["ecart"] = Vector3(pas.x * Plan.CASE, sols[cases[0]]["y"] - y, pas.y * Plan.CASE)
				fiche["fait"] = true
				break
		fiches.append(fiche)
	return fiches


## Les bâtiments : des listes de cases dont les sols se touchent.
static func batiments(plan: Plan) -> Array:
	var restent := {}
	for ou: Vector3i in plan.pieces:
		if ou.z == Plan.SOL:
			restent[Vector2i(ou.x, ou.y)] = true
	var tous := []
	while not restent.is_empty():
		var a_voir: Array = [restent.keys()[0]]
		var cases := []
		while not a_voir.is_empty():
			var case: Vector2i = a_voir.pop_back()
			if restent.erase(case):
				cases.append(case)
				for cote in Plan.VOISINES:
					a_voir.append(case + cote)
		tous.append(cases)
	return tous


## Ce qui empêche ce bâtiment de rester comme il est ; "" s'il tient, ou si l'on ne peut
## pas en juger.
func pourquoi_pas(cases: Array) -> String:
	var raison := ""
	for case: Vector2i in cases:
		var sol: Dictionary = _plan.pieces[Plan.sol(case)]
		var terrain := _terrain(case)
		if terrain.is_empty():
			return ""
		if not raison.is_empty():
			continue
		if terrain["bas"] < PlaceDeCombat.NIVEAU_EAU:
			raison = "dans l'eau"
		elif terrain["haut"] > sol["y"] + JEU_M:
			raison = "le terrain a monté"
		elif terrain["bas"] < sol["bas"] - JEU_M:
			raison = "le terrain a baissé"
		elif _a_laisser_libre(case):
			raison = "un endroit à laisser libre"
		elif _gene(case, sol["y"]):
			raison = "un décor au même endroit"
	return raison


# Les sols du bâtiment décalé de [param pas] cases : {case d'avant: {"y", "bas"}}, ou vide
# s'il ne tiendrait pas là.
func _sols_a(cases: Array, pas: Vector2i) -> Dictionary:
	# Le milieu d'abord : presque tous les mauvais endroits s'arrêtent là.
	var premier: float = _hauteur(Plan.centre(Plan.sol(cases[0] + pas)))
	if is_nan(premier) or premier < PlaceDeCombat.NIVEAU_EAU + 0.1:
		return {}
	var bas := {}
	var haut := -INF
	for case: Vector2i in cases:
		var terrain := _terrain(case + pas)
		if terrain.is_empty() or terrain["bas"] < PlaceDeCombat.NIVEAU_EAU + 0.1:
			return {}
		bas[case] = terrain["bas"]
		haut = maxf(haut, terrain["haut"])
	var y := snappedf(haut + float(_chantier.reglages["marche"]), 0.01)
	var sols := {}
	for case: Vector2i in cases:
		if y - bas[case] > float(_chantier.reglages["denivele_max"]) or _pris(case + pas, cases) or _gene(case + pas, y):
			return {}
		# Au même endroit, il a déjà le droit d'être là, sauf si la carte veut l'endroit libre.
		if _a_laisser_libre(case + pas) if pas == Vector2i.ZERO else not _chantier._refus_du_lieu(Plan.sol(case + pas)).is_empty():
			return {}
		sols[case] = {"y": y, "bas": snappedf(bas[case] - _chantier.SOUS_TERRE, 0.01)}
	return sols


func _deplacer(cases: Array, pas: Vector2i, sols: Dictionary) -> void:
	var siennes := {}
	for ou: Vector3i in _plan.pieces.keys():
		if Plan.cases_de(ou).any(func(c: Vector2i) -> bool: return cases.has(c)):
			siennes[ou] = _plan.pieces[ou]
			_plan.pieces.erase(ou)
	for ou: Vector3i in siennes:
		var piece: Dictionary = siennes[ou].duplicate()
		if ou.z == Plan.SOL:
			piece.merge(sols[Vector2i(ou.x, ou.y)], true)
		_plan.pieces[ou + Vector3i(pas.x, pas.y, 0)] = piece


# Un autre bâtiment du joueur est là, ou juste à côté.
func _pris(case: Vector2i, siennes: Array) -> bool:
	for x in range(-1, 2):
		for z in range(-1, 2):
			var voisine := case + Vector2i(x, z)
			if _plan.a_un_sol(voisine) and not siennes.has(voisine):
				return true
	return false


# Une zone de construction.json marquée "vide" : même une maison déjà bâtie n'y reste pas.
func _a_laisser_libre(case: Vector2i) -> bool:
	var ici := Rect2(Vector2(case) * Plan.CASE, Vector2.ONE * Plan.CASE)
	return _chantier.reglages["zones_interdites"].any(func(zone: Dictionary) -> bool:
		return zone.get("vide", false) and ici.intersects(Rect2(zone["x"][0], zone["z"][0],
			zone["x"][1] - zone["x"][0], zone["z"][1] - zone["z"][0])))


# Du décor solide, autre que le terrain, là où seraient les murs.
func _gene(case: Vector2i, y: float) -> bool:
	var boite := BoxShape3D.new()
	boite.size = Vector3(Plan.CASE - 2.0 * MARGE_M, Maison.HAUT_MUR - MARGE_M, Plan.CASE - 2.0 * MARGE_M)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform.origin = Plan.centre(Plan.sol(case)) + Vector3.UP * (y + MARGE_M + boite.size.y / 2.0)
	demande.collision_mask = Calques.OBSTACLES
	demande.exclude = _chantier.maison.corps_a_ignorer()
	return _espace().intersect_shape(demande).any(func(touche: Dictionary) -> bool:
		return touche["collider"] is StaticBody3D and not _chantier._est_le_terrain(touche["collider"]))


# Le point le plus haut et le plus bas du terrain sous une case ; vide s'il en manque.
func _terrain(case: Vector2i) -> Dictionary:
	var haut := -INF
	var bas := INF
	var mesures: int = _chantier.MESURES
	for i in mesures + 1:
		for j in mesures + 1:
			var y := _hauteur(Vector3(case.x + float(i) / mesures, 0.0, case.y + float(j) / mesures) * Plan.CASE)
			if is_nan(y):
				return {}
			haut = maxf(haut, y)
			bas = minf(bas, y)
	return {"haut": haut, "bas": bas}


# La hauteur du terrain seul, à travers îles, arbres et toits ; NAN s'il n'y en a pas.
func _hauteur(point: Vector3) -> float:
	for i in TRAVERSES:
		var touche := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(point.x, HAUT_M, point.z), Vector3(point.x, -HAUT_M, point.z), Calques.OBSTACLES, _ignores))
		if touche.is_empty():
			return NAN
		if _chantier._est_le_terrain(touche["collider"]):
			return touche["position"].y
		_ignores.append(touche["rid"])
	return NAN


func _espace() -> PhysicsDirectSpaceState3D:
	return _chantier.get_world_3d().direct_space_state


# Les décalages à essayer, en cases, du plus près au plus loin ; sur place d'abord.
func _pas_du_plus_pres() -> Array:
	var loin := int(_chantier.reglages["deplacement_max_cases"])
	var tous := []
	for x in range(-loin, loin + 1):
		for z in range(-loin, loin + 1):
			if x * x + z * z <= loin * loin:
				tous.append(Vector2i(x, z))
	tous.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	return tous
