extends RefCounted
## =============================================================================
## garlon.gd — Quête 12 : battre à l'arbalète celui qu'on ne voit pas, dans la clairière
## =============================================================================
## Pour portes.gd (ses gestes : _filer, _aller, _tirer). Invisible, il ne se vise pas de loin ; ses
## traces, son souffle et son ombre disent où il est. Pour le découvrir, comme un joueur :
##   - se tenir à une ronde d'un sapin chargé : son cercle, ou sa ruée, passe dessous, il est enseveli ;
##   - parer son coup doré (la pique).
## Découvert, il ne se défend plus : tout ce qui tire part, d'assez loin pour ne pas être pris au réveil.
## Le reste du temps : la neige se fend, il sort de la bande ; l'arc rouge, il recule.
##   var garlon := Garlon.new(portes)
##   garlon.jouer(monde, duel, delta)      à chaque image

const REACTION := 0.25
const PARE_S := 0.28          # le bouclier levé tant de secondes avant le fer
const TIR_M := 7.0

var esquives := {}

var _p                         # portes.gd
var _temps := 0.0
var _annonce_a := -1.0
var _attaque := ""
var _sens := Vector2.ZERO
var _sapin: Node3D = null
var _sapin_a := -100.0


func _init(portes) -> void:
	_p = portes


func jouer(monde: Node3D, duel: Node3D, delta: float) -> void:
	_temps += delta
	var ici: Vector2 = _p._plan(monde, _p._joueur.global_position)
	var lui: Vector2 = duel.ici()
	if str(duel.attaque) != _attaque:
		_attaque = str(duel.attaque)
		_annonce_a = -1.0
		_sens = Vector2.ZERO
	if _attaque != "" and duel._effet != null and _annonce_a < 0.0:
		_annonce_a = _temps
		esquives[_attaque] = int(esquives.get(_attaque, 0)) + 1
	if duel.vulnerable():
		_tirer(monde, duel, ici, lui)
		return
	if _annonce_a >= 0.0 and _temps - _annonce_a >= REACTION and _repondre(monde, duel, ici, lui):
		return
	if duel.corps.vu:  # la neige tient encore sur lui : il se vise
		_p._tirer(duel.cible)
	_se_placer(monde, duel, ici, lui)


func _tirer(monde: Node3D, duel: Node3D, ici: Vector2, lui: Vector2) -> void:
	var loin := ici.distance_to(lui)
	if loin > 16.0 or _un_tronc(monde, ici, lui) != null:
		var de_cote := (lui - ici).normalized().orthogonal() * (1.0 if ici.cross(lui) >= 0.0 else -1.0)
		_p._aller(monde, _contourner(monde, ici, lui if loin > 16.0 else ici + de_cote * 3.0))
	elif loin < 3.0:
		_p._aller(monde, ici + (ici - lui).normalized() * 3.0)
	else:
		_p._mains.arreter()
	_p._tirer(duel.cible)


func _repondre(monde: Node3D, duel: Node3D, ici: Vector2, lui: Vector2) -> bool:
	var ecart := ici - lui
	match _attaque:
		"ruee", "charge":
			if _sens == Vector2.ZERO:
				_sens = _de_cote(monde, ici, duel._vers, ecart)
			var large := absf(ecart.cross(duel._vers))
			if ecart.dot(duel._vers) < -1.5 or large > float(duel.reglages["attaques"][_attaque]["demi_large_m"]) + 1.2:
				return false  # passé, ou déjà dehors
			_p._filer(monde, ici + _sens * 5.0)
			return true
		"pique", "lance":
			var fiche: Dictionary = duel.reglages["attaques"][_attaque]
			var reste: float = float(fiche["annonce_s"]) + float(fiche["elan_s"]) - duel._temps if _attaque == "pique" and duel.etat == duel.Etat.ARRET \
				else (float(fiche.get("elan_s", 0.0)) - duel._temps if _attaque == "pique" else ecart.length() / maxf(duel._vitesse, 8.0))
			_p._mains.arreter()
			_p._mains.tourner_vers(monde.to_global(Vector3(lui.x, 0.0, lui.y)))
			if reste <= PARE_S + 0.15 and not _p._combat.bouclier_leve() and not _p._mains.lancer("blocage") \
					and float(_p._combat.recharge_restante("blocage")) > reste:
				_p._filer(monde, ici + ecart.normalized().orthogonal() * 5.0)
			return true
		"fauche":
			if ecart.length() > float(duel.reglages["attaques"]["fauche"]["portee_m"]) + 0.6:
				return false
			_p._filer(monde, ici + ecart.normalized() * 5.0)
			return true
	return false


# Le côté le plus dégagé de sa course ; déjà d'un côté de l'axe, il y reste.
func _de_cote(monde: Node3D, ici: Vector2, axe: Vector2, ecart: Vector2) -> Vector2:
	var cote := axe.normalized().orthogonal()
	var deja := signf(ecart.dot(cote)) * minf(absf(ecart.dot(cote)), 1.0) * 4.0
	return cote if _libre(monde, ici + cote * 4.0) + deja >= _libre(monde, ici - cote * 4.0) - deja else -cote


func _libre(monde: Node3D, point: Vector2) -> float:
	var libre := 25.0 - point.length()
	for sapin: Node3D in monde.sapins:
		libre = minf(libre, point.distance_to(sapin.centre))
	return minf(libre, 6.0)


# À une ronde d'un sapin blanc, du côté du milieu : en tournant autour du héros, il passe dessous.
func _se_placer(monde: Node3D, duel: Node3D, ici: Vector2, lui: Vector2) -> void:
	if _sapin == null or not is_instance_valid(_sapin) or not _sapin.charge or _temps - _sapin_a > 6.0:
		_sapin_a = _temps
		_sapin = null
		for sapin: Node3D in monde.sapins:
			if sapin.charge and (_sapin == null or ici.distance_to(sapin.centre) < ici.distance_to(_sapin.centre)):
				_sapin = sapin
	var but := Vector2.ZERO
	if _sapin != null:
		but = _sapin.centre - _sapin.centre.normalized() * float(duel.reglages["pied"]["rayon_ronde_m"])
	if ici.distance_to(but) > 0.7:
		_p._aller(monde, _contourner(monde, ici, but))
	else:
		_p._mains.arreter()
	_p._mains.tourner_vers(monde.to_global(Vector3(lui.x, 0.0, lui.y)))


func _un_tronc(monde: Node3D, de: Vector2, vers: Vector2) -> Node3D:
	for sapin: Node3D in monde.sapins:
		if Geometry2D.get_closest_point_to_segment(sapin.centre, de, vers).distance_to(sapin.centre) < 0.7 \
				and sapin.centre.distance_to(vers) > 1.0 and sapin.centre.distance_to(de) > 0.3:
			return sapin
	return null


func _contourner(monde: Node3D, ici: Vector2, but: Vector2) -> Vector2:
	var sapin := _un_tronc(monde, ici, but)
	if sapin == null:
		return but
	var cote := (but - ici).orthogonal().normalized()
	var proche := Geometry2D.get_closest_point_to_segment(sapin.centre, ici, but)
	return sapin.centre + (cote if (sapin.centre + cote).distance_to(proche) <= (sapin.centre - cote).distance_to(proche) else -cote) * 1.8
