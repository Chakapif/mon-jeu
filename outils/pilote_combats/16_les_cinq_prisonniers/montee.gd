extends RefCounted
## =============================================================================
## montee.gd — À pied jusqu'au portail noir : la rive, l'escalier, les ponts, le sommet
## =============================================================================
## Quête 16, étape « portail ». Comme un joueur qui suit le chemin qu'il voit : par les
## chemins de la carte jusqu'au pied de l'escalier des îles, l'escalier, puis d'île en île
## par les ponts jusqu'à la plus haute, et il entre dans le portail par devant. Il lit les
## Sur chaque île, un monstre ferme le pont suivant : gardiens.gd. Blessé, il boit.
## îles (iles_volantes.gd : trajets, liaisons) et le portail (combat_final.gd : portail) ;
## il n'écrit rien, tout passe par mains.gd. Coincé une seconde : un pas de côté, un saut.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Gardiens := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/gardiens.gd")
const Chemin := preload("res://outils/pilote_combats/chemin.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const PRES_M := 1.2
const COINCE_S := 1.0
const DEVANT_LE_PORTAIL_M := 3.0

var _mains: Mains
var _points: Array[Vector3] = []   # le chemin, une fois au pied de l'escalier
var _rang := 0
var _au_sol := true                 # encore par les chemins de la carte, avant l'escalier
var _depuis_coince := 0.0
var _la_ou_coince := Vector3.INF
var _deblocages := 0
var _note_faite := false
var _gardiens: Gardiens
var _chemin := Chemin.new()
var _descend := false
var _tombe_s := 0.0
var _vivres


func _init(mains: Mains) -> void:
	_mains = mains
	_gardiens = Gardiens.new(mains)
	_vivres = Vivres.new(mains, mains.joueur().get_tree(), mains.joueur())
	_vivres.noter = mains.noter
	_chemin.noter = mains.noter


func gardiens_battus() -> int:
	return _gardiens.battus


func _joueur() -> CharacterBody3D:
	return _mains.joueur()


static func iles_de(arbre: SceneTree) -> Node3D:
	return arbre.get_first_node_in_group("iles_volantes") as Node3D


static func portail_de(arbre: SceneTree) -> Node3D:
	var combat := arbre.get_first_node_in_group("boss_final")
	if combat == null:
		return null
	var portail = combat.get("portail")
	return portail if portail is Node3D and is_instance_valid(portail) and portail.is_inside_tree() else null


## "" si le chemin est prêt ; sinon pourquoi il n'y en a pas (ce qu'un joueur verrait).
## [param arrivee] : ce point du sommet, au lieu du portail noir (la 14 : le tremplin).
func preparer(arrivee := Vector3.INF) -> String:
	_descend = false
	var arbre := _joueur().get_tree()
	var iles := iles_de(arbre)
	if iles == null or not bool(iles.get("presentes")):
		return "les îles volantes ne sont pas là"
	if arrivee != Vector3.INF:
		var manque := _chemin_des_iles(iles)
		if manque != "":
			return manque
		_points.append(arrivee)
		_rang = 0
		_au_sol = _joueur().global_position.distance_to(_points[0]) > 4.0 and not _sur_les_iles(iles)
		_mains.noter("montée au sommet des îles : %d points, jusqu'en %s" % [_points.size(), _arrondi(arrivee)])
		return ""
	var portail := portail_de(arbre)
	if portail == null:
		return "le portail noir n'est pas ouvert"
	var dit := _chemin_des_iles(iles)
	if dit != "":
		return dit
	# Devant le portail, puis dedans : il se traverse en marchant au milieu.
	_points.append(portail.global_transform * Vector3(0.0, 0.0, -DEVANT_LE_PORTAIL_M))
	_points.append(portail.global_position)
	_rang = 0
	_au_sol = _joueur().global_position.distance_to(_points[0]) > 4.0 and not _sur_les_iles(iles)
	_mains.noter("montée au portail noir : %d points, %s, du pied de l'escalier en %s au portail en %s" % [_points.size(),
		"par les chemins de la carte d'abord" if _au_sol else "déjà sur les îles", _arrondi(_points[1]), _arrondi(portail.global_position)])
	return ""


## Du sommet des îles au pied de l'escalier, par le même chemin à l'envers ; "" si c'est prêt.
## Faux chemin vide : il n'est pas sur les îles.
func preparer_descente() -> String:
	var iles := iles_de(_joueur().get_tree())
	if iles == null or not bool(iles.get("presentes")):
		return "les îles volantes ne sont pas là"
	var dit := _chemin_des_iles(iles)
	if dit != "":
		return dit
	_points.reverse()
	_descend = true
	# Le point d'île le plus proche d'abord : il part de là où il est.
	var ici := _joueur().global_position
	var proche := 0
	for i in _points.size():
		if _points[i].distance_to(ici) < _points[proche].distance_to(ici):
			proche = i
	# Posé au bord d'une île : le point le plus proche peut être en face, au-dessus du vide (048163, chute
	# de 34 m). D'abord le milieu de son île, puis le pont qui en descend.
	var milieu := Vector3.INF
	for i in (iles.get("positions") as Array).size():
		var centre: Vector3 = iles.to_global(iles.centre(i))
		var rayon := float(iles.positions[i].w)
		if absf(centre.y - ici.y) > 5.0 or Vector2(centre.x - ici.x, centre.z - ici.z).length() > rayon + 1.0:
			continue
		for k in _points.size():
			if absf(_points[k].y - centre.y) < 3.0 and Vector2(_points[k].x - centre.x, _points[k].z - centre.z).length() <= rayon + 1.0:
				proche = k  # le dernier : la sortie vers le bas
				milieu = centre
	_points.assign(_points.slice(proche))
	if milieu != Vector3.INF:
		_points.push_front(milieu)
	_rang = 0
	_au_sol = false
	_mains.noter("descente des îles : %d points, de %s au pied de l'escalier en %s" % [_points.size(), _arrondi(ici), _arrondi(_points[-1])])
	return ""


func sur_les_iles() -> bool:
	var iles := iles_de(_joueur().get_tree())
	return iles != null and bool(iles.get("presentes")) and _sur_les_iles(iles)


func _chemin_des_iles(iles: Node3D) -> String:
	var trajets: Array = iles.get("trajets")
	if trajets.is_empty() or int(iles.get("ile_escalier")) < 0:
		return "les îles n'ont pas d'escalier"
	_points.clear()
	var escalier: Array = trajets[0]
	for p: Vector3 in [escalier[0] + (escalier[0] - escalier[2]).normalized() * 3.0, escalier[0], escalier[2], escalier[3]]:
		_points.append(iles.to_global(p))
	# D'île en île, par le plus court chemin de ponts, de celle de l'escalier au sommet.
	var ponts: Array = trajets.slice(1)
	var liaisons: Array = (iles.get("liaisons") as Array).duplicate()  # une copie : rien n'est écrit dans les îles
	var nombre: int = (iles.get("positions") as Array).size()
	if liaisons.is_empty():
		for i in nombre - 1:
			liaisons.append(Vector2i(i, i + 1))
	var depart := int(iles.get("ile_escalier"))
	var sommet := nombre - 1
	var venu := {depart: -1}
	var file := [depart]
	while not file.is_empty():
		var ile: int = file.pop_front()
		for k in liaisons.size():
			var l: Vector2i = liaisons[k]
			var autre := l.y if l.x == ile else (l.x if l.y == ile else -1)
			if autre >= 0 and not venu.has(autre):
				venu[autre] = k
				file.append(autre)
	if not venu.has(sommet):
		return "aucun pont ne mène au sommet"
	var suite: Array = []
	var ile := sommet
	while ile != depart:
		var k: int = venu[ile]
		var l: Vector2i = liaisons[k]
		var pont: Array = ponts[k]
		suite.push_front(pont if l.y == ile else [pont[3], pont[2], pont[1], pont[0]])
		ile = l.x if l.y == ile else l.y
	for pont: Array in suite:
		for p: Vector3 in pont:
			_points.append(iles.to_global(p))
	return ""


func _sur_les_iles(iles: Node3D) -> bool:
	return iles.has_method("porte") and bool(iles.porte(_joueur().global_position)) and _joueur().global_position.y > 2.0


## À chaque image. Vrai tant qu'il marche ; faux une fois au bout du chemin.
func jouer(delta: float) -> bool:
	_mains.tic(delta)
	if _points.is_empty():
		_mains.arreter()
		return false
	if _vivres.image(true):
		_mains.arreter()  # une demi-seconde, le sac ouvert : une potion
		return true
	_vivres.boire_si_il_faut()
	if _gardiens.jouer(delta):
		_la_ou_coince = Vector3.INF
		return true
	var ici := _joueur().global_position
	var but: Vector3
	# Tombé d'une île : ses points se suivaient encore vus du dessus, et il finissait sous le tremplin,
	# quarante mètres plus bas, à attendre les piqués (049954). Il reprend au pied de l'escalier.
	if not _au_sol and not _descend and _rang > 1 and _joueur().is_on_floor() \
			and ici.y < minf(_points[_rang - 1].y, _points[_rang].y) - 5.0:
		_tombe_s += delta
		if _tombe_s > 0.4:
			_tombe_s = 0.0
			_rang = 0
			_au_sol = true
			_mains.noter("montée : tombé de l'île, en %s ; il reprend au pied de l'escalier" % _arrondi(ici))
	else:
		_tombe_s = 0.0
	if _au_sol:
		var pied := _points[0]
		if Vector2(pied.x - ici.x, pied.z - ici.z).length() < 4.0:
			_au_sol = false
			_mains.noter("au pied de l'escalier des îles, en %s" % _arrondi(ici))
		var de_cote := _sortir_de_sous_l_escalier(ici)
		but = de_cote if de_cote != Vector3.INF else _prochain_pas(pied)
	if not _au_sol:
		# Le plus loin des points déjà rejoints : on ne revient pas en arrière.
		while _rang < _points.size() - 1 and Vector2(_points[_rang].x - ici.x, _points[_rang].z - ici.z).length() < PRES_M:
			_rang += 1
			if _rang % 4 == 0:
				_mains.noter("montée : point %d sur %d, en %s" % [_rang, _points.size(), _arrondi(ici)])
		but = _points[_rang]
	var vers := Vector3(but.x - ici.x, 0.0, but.z - ici.z)
	if not _au_sol and _rang == _points.size() - 1 and vers.length() < 0.5:
		_mains.arreter()
		if not _note_faite:
			_note_faite = true
			_mains.noter("au milieu du portail noir, en %s" % _arrondi(ici))
		return false
	# Il regarde où il va (la vue suit), et court droit devant.
	_mains.tourner_vers(but)
	_mains.courir(vers)
	_debloquer(delta, ici, vers)
	return true


# Dessous ou contre l'escalier, ses rampes l'arrêtent : il s'en écarte de côté, le longe
# jusqu'à son pied, puis le prend de face. INF : rien ne le gêne.
func _sortir_de_sous_l_escalier(ici: Vector3) -> Vector3:
	var pied := _points[0] * Vector3(1, 0, 1)
	var axe := (_points[2] - _points[0]) * Vector3(1, 0, 1)
	var long := axe.length()
	axe = axe.normalized()
	var de_lui := ici * Vector3(1, 0, 1) - pied
	var avance := de_lui.dot(axe)
	if avance < 1.5 or avance > long + 4.0:
		return Vector3.INF
	var travers := axe.cross(Vector3.UP)
	var ecart := de_lui.dot(travers)
	var cote := 1.0 if ecart >= 0.0 else -1.0
	if absf(ecart) < 4.0:
		return ici + travers * cote * 4.0
	if absf(ecart) < 9.0:
		return ici - axe * 4.0
	return Vector3.INF


func _prochain_pas(vers: Vector3) -> Vector3:
	return _chemin.pas(_joueur(), vers)


# Rien gagné en une seconde, touche tenue : un saut, puis un pas de côté au coup suivant.
func _debloquer(delta: float, ici: Vector3, vers: Vector3) -> void:
	if _la_ou_coince == Vector3.INF or ici.distance_to(_la_ou_coince) > 0.4:
		_la_ou_coince = ici
		_depuis_coince = 0.0
		return
	_depuis_coince += delta
	if _depuis_coince < COINCE_S:
		return
	_depuis_coince = 0.0
	_deblocages += 1
	if _deblocages % 2 == 1:
		_mains.sauter()
		_mains.noter("montée : coincé en %s, il saute" % _arrondi(ici))
	else:
		var cote := vers.normalized().cross(Vector3.UP) * (1.0 if _deblocages % 4 == 0 else -1.0)
		_mains.courir(cote)
		_mains.noter("montée : coincé en %s, un pas de côté" % _arrondi(ici))


func deblocages() -> int:
	return _deblocages


static func _arrondi(v: Vector3) -> String:
	return "(%.0f, %.0f, %.0f)" % [v.x, v.y, v.z]
