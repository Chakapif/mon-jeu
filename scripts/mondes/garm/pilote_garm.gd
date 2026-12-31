extends RefCounted
## =============================================================================
## pilote_garm.gd — Un joueur appliqué face à Garm, pour les tests
## =============================================================================
## Les vraies touches, les vraies capacités, un temps de réaction humain ; il ne lit que ce
## qu'on voit : sa posture, la zone du bond, la chaîne, les pierres.
## « style » : "tours" (il tourne autour des pierres), "droit" (il traverse la cour tout droit),
## "rien" (il ne bouge pas), "hasard" (il frappe sans s'occuper de la chaîne), "archer" (il
## recule sans arrêt et tire de loin : une flèche toutes les TIR_S).
## Seul le premier doit gagner.

const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const REACTION := 0.35
const BORD_M := 40.0         # m : au-delà, les marches
const TOUR_M := 4.5          # m du bord d'un fût : il en fait le tour serré
const ATTEND_A_M := 17.0     # m : plus loin que ça, il laisse le chien revenir sur lui
const DE_JUSTESSE := 0.8     # m : il a vu à quelle distance le chien repart à l'envers
const TIR_S := 1.2           # s : l'archer tire
const FLECHE := 20           # ce qu'une flèche lui ôte, avant ce qui passe

var style := "tours"
var rate := 0.0              # part des attaques où il se trompe
var hasard := RandomNumberGenerator.new()
var tour_m := TOUR_M

var _heros: CharacterBody3D
var _combat: Node
var _cour: Node3D
var _garm: Node3D
var _temps := 0.0
var _etat := -1
var _vu_a := 0.0
var _se_trompe := false
var _sortie := Vector3.INF
var _sens := 1.0
var _pierre := -1
var _but := Vector3.INF
var _ecart_avant := 0.0      # angle entre la chaîne et lui, à l'image d'avant
var _tir_a := 0.0
var _tourne := 1.0           # l'archer longe le bord dans ce sens
## Les flèches tirées par l'archer.
var tirs := 0


## [param cour] : le nœud où est son combat ; [param garm] : lui.
func _init(heros: CharacterBody3D, cour: Node3D, garm: Node3D, comment := "tours") -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_cour = cour
	_garm = garm
	style = comment
	tour_m = float(garm.regles["pierre_m"]) + TOUR_M


static func tout_relacher() -> void:
	for touche: String in TOUCHES + ["sauter"]:
		Input.action_release(touche)


# Le saut reste appuyé jusqu'à ce qu'il parte : rappuyer à chaque image le retarderait sans fin.
func relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)
	if not _heros.is_on_floor():
		Input.action_release("sauter")


func jouer(delta: float) -> void:
	_temps += delta
	relacher()
	var lui: Node3D = _garm
	if not _combat.est_vivant() or lui.fait_quoi == lui.Garm.TOMBE:
		return
	if lui.fait_quoi != _etat:
		_etat = lui.fait_quoi
		if _etat != lui.Garm.BOND:  # le bond suit son annonce : il l'a déjà vu
			_vu_a = _temps
			_sortie = Vector3.INF
		_ecart_avant = 0.0
		if _etat in [lui.Garm.RAMASSE, lui.Garm.GRONDE, lui.Garm.TIRE, lui.Garm.ARRACHE, lui.Garm.GRIFFE, lui.Garm.JETTE]:
			_se_trompe = hasard.randf() < rate
	var ciblage := _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != lui:
		ciblage.attaquer(lui)
	if lui.fait_quoi == lui.Garm.DORT:
		_vers(lui.global_position)
		return
	if style == "rien":
		return
	var vu := _temps - _vu_a >= REACTION and not _se_trompe
	if vu and lui.fait_quoi in [lui.Garm.RAMASSE, lui.Garm.BOND, lui.Garm.CHUTE, lui.Garm.GRIFFE] and _sortir_de_la_zone(lui):
		return
	if _sortir_de_la_glace():
		return
	if lui.fait_quoi == lui.Garm.MORD and not _se_trompe and not _combat.bouclier_leve():
		_faire_face(lui.global_position)
		_combat.lancer("blocage")
		return
	if lui.fait_quoi == lui.Garm.FAUCHE and not _se_trompe:
		_sauter_la_chaine(lui)
	if style == "archer":
		_archer(lui)
	elif lui.part_qui_passe() >= 1.0 or style == "hasard":
		_frapper(lui)
	elif style == "droit":
		_tout_droit()
	else:
		_tourner(lui)


# Il recule sans arrêt, loin du chien, et longe le bord plutôt que d'y tomber ; il tire.
func _archer(lui: Node3D) -> void:
	var ici := _cour.to_local(_heros.global_position) * Vector3(1, 0, 1)
	var fuite := _a_plat(_heros.global_position - lui.global_position).normalized()
	if ici.length() > BORD_M - 8.0:
		var long := Vector3(-ici.z, 0.0, ici.x).normalized()
		if long.dot(fuite) * _tourne < -0.3 and hasard.randf() < 0.02:
			_tourne = -_tourne
		fuite = (long * _tourne - ici.normalized() * 0.4).normalized()
	_vers(_autour_des_pierres(_heros.global_position + fuite * 3.0))
	if _temps - _tir_a > TIR_S:
		_tir_a = _temps
		tirs += 1
		lui.subir_degats(FLECHE)


# Il prend la pierre que la chaîne touche déjà, sinon la plus proche ; il en fait le tour
# dans le sens qui enroule, le chien derrière lui.
func _tourner(lui: Node3D) -> void:
	# Il tire sur sa pierre : il revient à sa portée, pour qu'il la lâche.
	if lui.fait_quoi == lui.Garm.SECOUE:
		_vers(_autour_des_pierres(lui.global_position))
		return
	# Semé de trop loin, le chien comprend et repart à l'envers : il l'attend.
	if not lui.ficelle.contacts.is_empty() and _a_plat(lui.global_position - _heros.global_position).length() > _attend_a(lui):
		_faire_face(lui.global_position)
		return
	var ficelle: RefCounted = lui.ficelle
	var ici := Vector2(_heros.global_position.x, _heros.global_position.z)
	if not ficelle.contacts.is_empty():
		_pierre = ficelle.derniere()
		_sens = ficelle.contacts.back().sens
	elif not ficelle.pierres.has(_pierre):
		_pierre = -1
		for i: int in ficelle.pierres:
			if _pierre < 0 or ici.distance_to(ficelle.pierres[i]) < ici.distance_to(ficelle.pierres[_pierre]):
				_pierre = i
		_sens = 1.0 if hasard.randf() < 0.5 else -1.0
	if _pierre < 0:
		_vers(lui.global_position)
		return
	var centre: Vector2 = ficelle.pierres[_pierre]
	var ecart := ici - centre
	# Un point en avant sur le cercle : il y court.
	var loin := ecart.length()
	var devant := ecart.normalized().rotated(_sens * (0.7 if loin < tour_m + 2.0 else acos(clampf(tour_m / loin, 0.0, 1.0)))) * tour_m
	_vers(Vector3(centre.x + devant.x, _heros.global_position.y, centre.y + devant.y))


func _attend_a(lui: Node3D) -> float:
	return minf(ATTEND_A_M, float(lui.regles["phases"][lui._phase].get("se_deroule_a_m", INF)) - DE_JUSTESSE)


func _mal_place(point: Vector3) -> bool:
	return _a_plat(point - _cour.global_position).length() > BORD_M \
		or _garm.ficelle.pierres.values().any(func(centre: Vector2) -> bool: return centre.distance_to(Vector2(point.x, point.z)) < _garm.ficelle.rayon + 1.0)


func _tout_droit() -> void:
	var ici := _cour.to_local(_heros.global_position)
	if _but == Vector3.INF or ici.distance_to(_but) < 2.0:
		_but = Vector3(-ici.x, ici.y, -ici.z).normalized() * 20.0 if ici.length() > 3.0 else Vector3(0.0, ici.y, 20.0)
	_vers(_cour.to_global(_but))


func _sortir_de_la_zone(lui: Node3D) -> bool:
	if not lui._est_dans_la_zone(_heros):
		if _sortie == Vector3.INF and not _entrerait(lui):
			return false
		_faire_face(lui.global_position)
		return true
	if _sortie == Vector3.INF and lui.coup["forme"] == "cone" and float(lui.coup["portee_m"]) > 6.0 \
			and float(lui.coup["demi_angle_deg"]) < 30.0:
		# Long et étroit : de côté, du côté où il est déjà.
		var cote: Vector3 = lui._sens.cross(Vector3.UP)
		var ecart: float = (_heros.global_position - lui._pied).dot(cote)
		var bord := _a_plat(_heros.global_position - lui._pied).length() * tan(deg_to_rad(float(lui.coup["demi_angle_deg"]))) + 1.5
		_sortie = _heros.global_position + cote * ((bord if ecart >= 0.0 else -bord) - ecart)
		if _mal_place(_sortie):
			_sortie = _heros.global_position + cote * ((-bord if ecart >= 0.0 else bord) - ecart)
	if _sortie == Vector3.INF and lui.coup["forme"] == "cone":
		# L'éventail devant lui : en arrière, ou de côté si derrière c'est le vide.
		var ecart := _a_plat(_heros.global_position - lui._pied)
		var dos: Vector3 = ecart.normalized() if ecart.length() > 0.3 else lui._sens
		_sortie = _heros.global_position + dos * (float(lui.coup["portee_m"]) + 1.2 - ecart.length())
		if _mal_place(_sortie):
			_sortie = _heros.global_position + lui._sens.cross(Vector3.UP) * 3.5
	if _sortie == Vector3.INF:
		var cote: Vector3 = lui._sens.cross(Vector3.UP)
		var ecart: float = (_heros.global_position - lui._pied).dot(cote)
		var bord: float = float(lui.coup["largeur_m"]) / 2.0 + 1.2
		# Le côté le plus court, sauf s'il finit dans une pierre ou dans le vide.
		_sortie = _heros.global_position + cote * ((bord if ecart >= 0.0 else -bord) - ecart)
		if _mal_place(_sortie):
			_sortie = _heros.global_position + cote * ((-bord if ecart >= 0.0 else bord) - ecart)
	_vers(_sortie)
	if lui._reste < 0.3 and lui._est_dans_la_zone(_heros) and _combat.recharge_restante("dash") == 0.0:
		_combat.lancer("dash")
	return true


# Un bloc tombe sur lui : il s'en va droit devant, ou du côté le plus court.
func _sortir_de_la_glace() -> bool:
	for bloc: Node3D in _heros.get_tree().get_nodes_in_group("blocs_de_garm"):
		var ecart := _a_plat(_heros.global_position - bloc.global_position)
		if bloc._temps < REACTION or ecart.length() > bloc.rayon() + 0.4:
			continue
		_vers(_heros.global_position + (ecart if ecart.length() > 0.3 else Vector3(sin(_heros.cap), 0.0, cos(_heros.cap))).normalized() * 3.0)
		return true
	return false


# Son pas suivant le mettrait-il dans la zone ? Alors il s'arrête au bord.
func _entrerait(lui: Node3D) -> bool:
	var avant := _heros.global_position
	_heros.global_position += Vector3(sin(_heros.cap), 0.0, cos(_heros.cap)) * 1.2
	var dedans: bool = lui._est_dans_la_zone(_heros)
	_heros.global_position = avant
	return dedans


# Il saute quand la chaîne va l'atteindre : il la voit venir, sa propre course comprise.
func _sauter_la_chaine(lui: Node3D) -> void:
	var ecart: float = absf(lui._angle_du_heros())
	var vite := (_ecart_avant - ecart) * Engine.physics_ticks_per_second
	_ecart_avant = ecart
	if vite <= 0.0:
		return
	var dans_s := ecart / vite
	if dans_s < 0.3 and _heros.is_on_floor() and not Input.is_action_pressed("sauter"):
		Input.action_press("sauter")


# Il va à la patte (ou à la gueule, si elle est basse) la plus proche, et frappe.
func _frapper(lui: Node3D) -> void:
	var cible: Vector3 = lui.global_position
	for point: Vector3 in lui.points_a_frapper():
		if _a_plat(point - _heros.global_position).length() < _a_plat(cible - _heros.global_position).length() or cible == lui.global_position:
			cible = point
	var loin: float = lui.distance_bord(_heros.global_position)
	if loin > 1.0:
		_vers(_autour_des_pierres(cible))
	else:
		_faire_face(cible)
	if loin <= 1.8:
		for coup: String in ["coup_puissant", "coup_rapide"]:
			if _combat.recharge_restante(coup) == 0.0 and _combat.lancer(coup):
				return


# Une pierre entre lui et ce point : il passe par son bord, du côté le plus court.
func _autour_des_pierres(point: Vector3) -> Vector3:
	var ici := Vector2(_heros.global_position.x, _heros.global_position.z)
	var la := Vector2(point.x, point.z)
	for centre: Vector2 in _garm.ficelle.pierres.values():
		var proche := Geometry2D.get_closest_point_to_segment(centre, ici, la)
		var rayon: float = _garm.ficelle.rayon
		if proche.distance_to(centre) > rayon + 0.5 or proche.distance_to(ici) < 0.05:
			continue
		var cote := (proche - centre).normalized() if proche.distance_to(centre) > 0.05 else (la - ici).normalized().orthogonal()
		var bord := centre + cote * (rayon + 1.5)
		return Vector3(bord.x, point.y, bord.y)
	return point


func _faire_face(point: Vector3) -> void:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.z)


func _vers(point: Vector3) -> void:
	_faire_face(point)
	Input.action_press("avancer")


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
