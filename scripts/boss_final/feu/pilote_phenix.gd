extends RefCounted
## =============================================================================
## pilote_phenix.gd — Un joueur appliqué, pour les tests et les films du Phénix
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction
## humain, et ne sait que ce qu'un joueur voit : l'oiseau, son reflet ou sa lueur,
## les zones rouges, les flammes et l'anneau jaune. Il tourne en réglant le cap,
## comme avec la souris.
##   var pilote := Pilote.new(heros, plateforme)
##   pilote.jouer(delta)    à chaque image physique
##
## En vol : il court au milieu du lac en tirant, et répond : la ligne de feu qui le suit, il
## l'emmène au bord avant qu'elle se fige, puis en sort d'un dash vers le milieu ; dash au rouge, bouclier au
## jaune, saut au ras du sol. Quand des murs de feu brûlent, ou avant de parer, il choisit
## sa place : l'oiseau paré repart d'où il vient, et il faut là-bas de quoi faire le tour.
## Là, il court en rond autour de lui pour l'enfermer. Piégé : il enchaîne ses attaques, en sautant l'aile en feu. Œuf : il
## tourne avec les flammes, et tire.

const COURSE := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const APPUI_S := 0.1         # un appui de saut ne compte qu'à l'image suivante : il le tient
const TOUR_M := 3.6          # le rayon de ses boucles
const PRESQUE_UN_TOUR := 4.4 # radians faits autour de l'oiseau avant de couper vers le début de sa trace
const PREVOIT_S := 1.0       # jusqu'où il regarde s'il court dans du rouge
const RONDE_M := 7.0         # le rayon de sa course au milieu du lac
const LIBRE_M := 4.9         # autour d'un oiseau à enfermer : ni mur, ni bord
const DEBOUT_S := 1.2        # il ne reste pas plus longtemps sur la même pierre
const SAUTE_S := 0.24        # il saute si longtemps avant que ça passe sous ses pieds
const TOURNE_RAD_S := 14.0   # un coup de souris
const RAPIDES := ["coup_puissant", "lancer_poignards"]  # se lancent en courant
const BORD_M := 2.0          # il emmène la ligne de feu jusque-là du bord du lac

## Boucles commencées, pour le bilan du test.
var tours := 0
## Secondes entre ce qu'il voit et ce qu'il fait ; part des gestes qu'il rate. Un joueur
## moins bon : 0,4 et 0,2.
var reaction := 0.35
var maladresse := 0.0
## Il ne court pas tout droit : de combien de radians il dévie, d'un côté puis de l'autre.
## Un joueur moyen : 0,6.
var zigzag := 0.0
var hasard := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _p: PlateformeElement
var _temps := 0.0
var _delta := 1.0 / 60.0
var _appui := -1.0        # quand il a appuyé sur la touche de saut
var _vues := {}           # attaque -> instant où il l'a vue
var _tirages := {}        # attaque -> il va la rater
var _avant := Vector2.INF # où était l'oiseau à l'image d'avant
var _allure := Vector2.ZERO
var _tour := false        # il est en train de tourner autour de « _centre »
var _centre := Vector2.ZERO
var _sens := 1.0
var _place := Vector2.ZERO # où il a choisi de se mettre
var _revoir := 0.0         # quand il y réfléchira de nouveau
var _pas := Vector2(1.0, 0.0)  # il change de pierre autour de sa place
var _debout := 0.0         # depuis quand il ne bouge plus
var _bords := {}           # ligne de feu -> de quel côté il l'emmène


func _init(heros: CharacterBody3D, plateforme: PlateformeElement) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_p = plateforme
	_p.lac.boucle_fermee.connect(func(_joueur: Node3D, _polygone: PackedVector2Array) -> void: _tour = false)


static func tout_relacher() -> void:
	Input.action_release("sauter")
	for touche: String in COURSE:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	_delta = delta
	for touche: String in COURSE:
		Input.action_release(touche)
	if _temps - _appui > APPUI_S:
		Input.action_release("sauter")
	if not _combat.est_vivant():
		return
	_parer()
	_sauter()
	match _p.etat:
		_p.Etat.VOL:
			_enfermer()
		_p.Etat.PIEGE:
			_frapper()
		_p.Etat.OEUF:
			_briser()
		_p.Etat.VAINCU:
			_toucher_l_autel()
	if _p.etat != _p.Etat.VOL:
		_tour = false
		_avant = Vector2.INF


func _ici() -> Vector2:
	return _p.lac.a_plat(_heros)


# --- Les attaques ---------------------------------------------------------------

func _vue(attaque: Object) -> bool:
	if not _vues.has(attaque.get_instance_id()):
		_vues[attaque.get_instance_id()] = _temps
	return _temps - _vues[attaque.get_instance_id()] > reaction


# Un maladroit rate une partie de ses gestes : tiré une fois pour chaque chose à faire.
func _rate(quoi: Variant) -> bool:
	if not _tirages.has(quoi):
		_tirages[quoi] = maladresse > 0.0 and hasard.randf() < maladresse
	return _tirages[quoi]


func _parer() -> void:
	for a in _p.attaques.en_cours:
		if a.sorte == "aile" and a.joueur == _heros and _vue(a) and a.restant < 1.0 \
				and not _combat.bouclier_leve() and not _rate(a.get_instance_id()):
			_combat.lancer("blocage")


# Au ras du sol : il saute juste avant que ça passe sous ses pieds.
func _sauter() -> void:
	if _heros.is_on_floor() and _temps - _appui > APPUI_S and _saut_dans() < SAUTE_S:
		Input.action_press("sauter")
		_appui = _temps


# Secondes avant la prochaine attaque au ras du sol ; INF s'il n'en voit pas.
func _saut_dans() -> float:
	var bientot := INF
	for a in _p.attaques.en_cours:
		if not a.sorte in ["vague_rase", "aile_rase"] or not _vue(a) or _rate(a.get_instance_id()):
			continue
		var dans: float = _p.attaques.arrive_dans(a, _heros)
		if a.sorte == "vague_rase":
			# Il court vers elle ou devant elle : elle arrive plus tôt, ou plus tard.
			var vers: Vector2 = _ici() - a.centre
			var fuite: float = Vector2(_heros.velocity.x, _heros.velocity.z).dot(vers.normalized())
			var vitesse := float(_p.fiche["attaques"]["vague_rase"]["vitesse"])
			dans = maxf(a.restant, 0.0) + maxf(vers.length() - a.avance, 0.0) / maxf(vitesse - fuite, 1.0)
		bientot = minf(bientot, dans)
	return bientot


# Le rouge s'est fixé sur lui : il se tourne vers la sortie la plus proche et dashe.
# Vrai tant qu'il s'en occupe.
func _dasher() -> bool:
	for a in _p.attaques.en_cours:
		if not a.sorte in ["traversee", "faux", "jaillit", "plumes"] or a.active or not _vue(a) \
				or a.restant > a.verrou - reaction or _rate(a.get_instance_id()):
			continue
		var ici := _ici()
		var sortie: Vector2 = ici - a.centre
		if a.sorte in ["traversee", "faux"]:
			var cote: Vector2 = a.direction.orthogonal()
			if absf(sortie.dot(cote)) > float(_p.fiche["attaques"][a.sorte]["largeur_m"]) / 2.0 + 0.5:
				continue
			# Le feu restera là : autant se retrouver du côté du milieu, avec l'oiseau.
			var loin := sortie.dot(cote)
			sortie = cote * signf(loin if absf(loin) > 1.5 else -ici.dot(cote) + 0.01)
		elif sortie.length() > a.rayon + (float(_p.fiche["attaques"]["plumes"]["cercle_m"]) if a.sorte == "plumes" else 0.0) + 0.5:
			continue
		elif sortie.length() < 0.5:
			sortie = Vector2(sin(_heros.cap), cos(_heros.cap))
		if (ici + sortie.normalized() * 8.0).length() > _p.rayon():
			sortie = sortie.normalized() - ici.normalized() * 1.5  # pas hors du lac
		_heros.cap = rotate_toward(_heros.cap, _cap_vers(sortie), TOURNE_RAD_S * _delta)
		Input.action_press("avancer")
		if absf(angle_difference(_heros.cap, _cap_vers(sortie))) < 0.2:
			_combat.lancer("dash")
		return true
	return false


# La ligne de feu le suit : il court droit vers le bord le plus proche, pour que le mur y
# tombe, et s'arrête près du bord. Fixée, il attend le moment de dasher (_dasher). Vrai tant
# qu'il s'en occupe.
func _emmener_la_ligne() -> bool:
	for a in _p.attaques.en_cours:
		if a.sorte != "traversee" or a.active or a.joueur != _heros or not _vue(a) or _rate(["bord", a.get_instance_id()]):
			continue
		if a.restant <= a.verrou:
			return true
		var cote: Vector2 = a.direction.orthogonal()
		var ici := _ici()
		if not _bords.has(a.get_instance_id()):
			_bords[a.get_instance_id()] = 1.0 if ici.dot(cote) >= 0.0 else -1.0
		if ici.length() >= _p.rayon() - BORD_M:
			return true
		var vers: Vector2 = cote * float(_bords[a.get_instance_id()])
		_heros.cap = rotate_toward(_heros.cap, _cap_vers(vers) + zigzag * sin(_temps * 2.5), TOURNE_RAD_S * _delta)
		Input.action_press("avancer")
		return true
	return false


# Un rouge va se fixer : ce n'est pas le moment de tirer, le geste retiendrait son dash.
func _rouge_bientot() -> bool:
	return _p.attaques.en_cours.any(func(a: Object) -> bool:
		return a.sorte in ["traversee", "faux", "jaillit", "plumes"] and not a.active \
			and a.restant < a.verrou + 0.7)


# Le chemin des prochains instants, droit devant ou en rond : [point, dans combien
# de temps].
func _chemin(cap: float, tourne: float) -> Array:
	var points: Array = []
	var ici := _ici()
	var pas := 0.05
	for n in roundi(PREVOIT_S / pas):
		ici += Vector2(sin(cap), cos(cap)) * _heros.vitesse * pas
		cap += tourne * pas
		points.append([ici, (n + 1) * pas])
	return points


# Combien de rouge sur ce chemin (0 : aucun).
func _rouge(chemin: Array) -> int:
	var total := 0
	for a in _p.attaques.en_cours:
		if not a.sorte in ["aile", "vague_rase", "aile_rase"] and _vue(a) and not _rate(a.get_instance_id()):
			total += _touche(a, chemin)
	for etape: Array in chemin:
		for mur in _p.attaques.murs:
			if etape[1] < mur.reste and Geometry2D.get_closest_point_to_segment(etape[0], mur.a, mur.b) \
					.distance_to(etape[0]) < 1.2:
				total += 1 if etape[1] > 0.4 else 4  # d'abord, ne pas y entrer tout de suite
		for oeuf in _p.oeufs:
			total += _flammes(oeuf, etape[0], etape[1])
		if etape[0].length() > _p.rayon() + 2.0:
			total += 1
	return total


# Les flammes de cet œuf seront-elles sur ce point, dans ce temps ?
func _flammes(oeuf: Object, ici: Vector2, quand: float) -> int:
	var fiche: Dictionary = _p.fiche["oeuf"]["flammes"]
	var p: Vector2 = ici - oeuf.a_plat()
	var bout: Vector2 = oeuf.aiguille().rotated(-float(fiche["rad_par_s"]) * quand)
	return 3 if absf(p.dot(bout)) < float(fiche["a_m"]) + 0.5 \
		and absf(p.cross(bout)) < float(fiche["epaisseur_m"]) / 2.0 + 0.4 else 0


func _touche(a: Object, chemin: Array) -> int:
	if a.sorte == "jaillit" and a.active:
		return 0
	var verrou: float = a.verrou
	var centre: Vector2 = a.centre
	if a.sorte in ["jaillit", "traversee", "faux"] and a.restant > verrou:
		if a.restant - verrou > PREVOIT_S:
			return 0  # elle le suit encore : rien à prévoir
		centre = chemin[clampi(roundi((a.restant - verrou) / 0.05) - 1, 0, chemin.size() - 1)][0]
	var total := 0
	for etape: Array in chemin:
		var ici: Vector2 = etape[0]
		var quand: float = etape[1]
		match a.sorte:
			"plumes":
				if absf(quand - a.restant) < 0.08 \
						and ici.distance_to(centre) < float(_p.fiche["attaques"]["plumes"]["cercle_m"]) + a.rayon + 0.5:
					total += 5
			"jaillit":
				if absf(quand - a.restant) < 0.08 and ici.distance_to(centre) < a.rayon + 0.5:
					total += 5
			"traversee", "faux":
				if quand > a.restant - 0.05 and absf((ici - centre).cross(a.direction)) \
						< float(_p.fiche["attaques"][a.sorte]["largeur_m"]) / 2.0 + 0.6:
					total += 1
			"vague":
				var place: float = a.avance - _p.rayon() - 2.0 + float(_p.fiche["attaques"]["vague"]["vitesse"]) \
					* (quand if a.active else maxf(quand - a.restant, 0.0))
				if absf(ici.dot(a.direction) - place) < 1.6 and absf(ici.dot(a.direction.orthogonal()) - a.passage) \
						> float(_p.fiche["attaques"]["vague"]["passage_m"]) / 2.0 - 0.6:
					total += 5
	return total


# --- Courir ---------------------------------------------------------------------

# Court dans ce cap (en rond s'il « tourne »), ou dans le plus proche sans rouge.
# Vrai s'il a pu garder ce qu'il voulait.
func _courir(cap: float, tourne := 0.0) -> bool:
	var choisi := cap
	var moindre := _rouge(_chemin(cap, tourne))
	if moindre > 0:
		for n: int in [1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8]:
			var essai := cap + n * PI / 8.0
			var rouge := _rouge(_chemin(essai, 0.0))
			if rouge < moindre:
				moindre = rouge
				choisi = essai
	_heros.cap = rotate_toward(_heros.cap, choisi + zigzag * sin(_temps * 2.5), TOURNE_RAD_S * _delta)
	Input.action_press("avancer")
	return choisi == cap


static func _cap_vers(vers: Vector2) -> float:
	return atan2(vers.x, vers.y)


# Tourne à « rayon » mètres de ce point ; de loin, il y court.
func _tourner_autour(centre: Vector2, rayon: float) -> bool:
	var vers := centre - _ici()
	var loin := vers.length()
	if loin > rayon + 2.0:
		# Droit sur le bord du cercle, du côté où il tournera.
		return _courir(_cap_vers(vers) - _sens * asin(clampf(rayon / loin, 0.0, 1.0)))
	# Le long du cercle ; un peu vers le centre s'il est trop loin, et l'inverse.
	var ecart := clampf((loin - rayon) / rayon * 2.0, -1.0, 1.0)
	return _courir(_cap_vers(vers) - _sens * (PI / 2.0 - ecart), _sens * _heros.vitesse / rayon)


# --- En vol ---------------------------------------------------------------------

# Le vrai : le seul qui a un reflet, ou une lueur sous la lave.
func _oiseau() -> Node3D:
	for o in _p.oiseaux:
		if o.corps.a_un_reflet:
			return o.corps
	return null


func _enfermer() -> void:
	var oiseau := _oiseau()
	if oiseau == null:
		return
	if _dasher():
		_tour = false
		return
	if _emmener_la_ligne():
		_tour = false
		return
	if not _rouge_bientot():
		_tirer(_p.cible, RAPIDES)
	var lui := Vector2(oiseau.position.x, oiseau.position.z)
	_allure = (lui - _avant) / _delta if _avant != Vector2.INF else Vector2.ZERO
	_avant = lui
	for a in _p.attaques.en_cours:
		if a.sorte == "vague" and _vue(a):
			_passer_la_vague(a)
			return
	if oiseau.pose != oiseau.Pose.SONNE:
		_tour = false  # il vole trop haut
		if _coup_d_aile() or not _p.attaques.murs.is_empty():
			# Pendant une traversée, il ne sait pas encore d'où l'oiseau reviendra.
			_se_placer(Vector2.INF if _p.attaques.en_cours.any(func(a: Object) -> bool:
				return a.sorte in ["traversee", "faux"]) else _d_ou_il_viendra(lui))
		else:
			_tourner_autour(Vector2.ZERO, RONDE_M)
		return
	var bout := _bout_de_trace(lui)
	if bout != Vector2.INF and not _coupe(_ici(), bout):
		_courir(_cap_vers(bout - _ici()))  # presque un tour : il coupe droit vers le début de sa trace
		return
	if _coupe(_ici(), lui) and _allure.length() < 6.0:
		_tour = false
		_passer_le_mur(lui)
		return
	if _allure.length() > 6.0:
		_tour = false  # il recule encore : on va vers là
		_courir(_cap_vers(lui - _ici()))
		return
	var duree: float = TAU * TOUR_M / _heros.vitesse
	if not _tour:
		var trajet: float = maxf(_ici().distance_to(lui) - TOUR_M, 0.0) / _heros.vitesse
		_centre = lui + _allure * (trajet + duree / 2.0)
		if _ici().distance_to(_centre) < TOUR_M + 1.0:
			_tour = true
			tours += 1
	elif lui.distance_to(_centre) > TOUR_M + 0.5:
		_tour = false
	if not _tourner_autour(_centre, TOUR_M):
		_tour = false


# Sa trace fait-elle déjà presque le tour de [param lui] ? Alors le point de son début le
# plus proche, ce qu'un joueur vise pour la refermer ; sinon INF.
func _bout_de_trace(lui: Vector2) -> Vector2:
	var trace: PackedVector2Array = _p.lac.trace(_heros)
	var ici := _ici()
	var tourne := 0.0
	var bout := Vector2.INF
	for i in range(trace.size() - 2, -1, -1):
		tourne += angle_difference((trace[i] - lui).angle(), (trace[i + 1] - lui).angle())
		if absf(tourne) > PRESQUE_UN_TOUR and trace[i].distance_to(ici) < bout.distance_to(ici):
			bout = trace[i]
	return bout


# --- Se placer --------------------------------------------------------------------

func _coup_d_aile() -> bool:
	return _p.attaques.en_cours.any(func(a: Object) -> bool:
		return a.sorte == "aile" and a.joueur == _heros and _vue(a))


# Il tourne autour de lui avant de frapper : il prévoit où il s'arrêtera.
func _d_ou_il_viendra(lui: Vector2) -> Vector2:
	for a in _p.attaques.en_cours:
		if a.sorte == "aile" and a.joueur == _heros and _vue(a) and a.restant > a.verrou:
			return _ici() + _p.attaques.place_dans(a, a.restant - a.verrou)
	return lui


# Mètres sans mur de feu ni bord autour de ce point.
func _libre(ici: Vector2) -> float:
	var libre: float = _p.rayon() - 1.0 - ici.length()
	for mur in _p.attaques.murs:
		libre = minf(libre, Geometry2D.get_closest_point_to_segment(ici, mur.a, mur.b).distance_to(ici))
	return libre


# Mètres jusqu'à la dalle la plus proche : on n'y laisse pas de trace, la boucle s'y coupe.
func _loin_du_solide(ici: Vector2) -> float:
	var loin := INF
	for dalle: Array in _p.lac.dalles:
		loin = minf(loin, ici.distance_to(dalle[0]) - float(dalle[1]))
	return loin


func _coupe(de: Vector2, vers: Vector2) -> bool:
	return _p.attaques.murs.any(func(mur: Object) -> bool:
		return Geometry2D.segment_intersects_segment(de, vers, mur.a, mur.b) != null)


# La place la plus proche où il est tranquille et, si l'oiseau [param lui] va frapper, d'où
# il le renverra là où l'on peut en faire le tour. Il s'y tient en changeant de pierre.
func _se_placer(lui: Vector2) -> void:
	var ici := _ici()
	if _temps >= _revoir:
		_revoir = _temps + 0.25
		var note := INF
		for tour in 7:
			for n in 16:
				var p := ici + Vector2.from_angle(TAU * n / 16.0) * 2.0 * tour
				var prix := 2.0 * tour + 3.0 * maxf(3.0 - _libre(p), 0.0)
				if _coupe(ici, p):
					prix += 15.0
				if lui != Vector2.INF:
					var tombe := (p + (lui - p).normalized() * float(_p.fiche["phenix"]["recul_pare_m"])).limit_length(
						_p.rayon() - float(_p.fiche["phenix"]["loin_du_bord_m"]))
					prix += 20.0 * maxf(LIBRE_M - minf(_libre(tombe), _loin_du_solide(tombe)), 0.0) \
						+ (40.0 if _coupe(p, tombe) else 0.0)
				if _libre(p) > 1.5 and prix < note:
					note = prix
					_place = p
	if _coupe(ici, _place):
		_passer_le_mur(_place)
		return
	var vers := _place + _pas - ici
	if vers.length() > 0.6:
		_debout = _temps
		_courir(_cap_vers(vers))
	elif _temps - _debout > DEBOUT_S:
		_pas = -_pas


# Droit au mur, et au travers au dash ; tant qu'il n'est pas revenu, il attend devant.
func _passer_le_mur(vers: Vector2) -> void:
	var ici := _ici()
	var cap := _cap_vers(vers - ici)
	var loin := INF
	for mur in _p.attaques.murs:
		var point = Geometry2D.segment_intersects_segment(ici, vers, mur.a, mur.b)
		if point != null:
			loin = minf(loin, ici.distance_to(point))
	_heros.cap = rotate_toward(_heros.cap, cap, TOURNE_RAD_S * _delta)
	if absf(angle_difference(_heros.cap, cap)) > 0.2:
		return  # il se tourne d'abord
	if loin > 3.0 or _p.attaques.esquive(_heros) or loin > 1.5 and _combat.lancer("dash"):
		Input.action_press("avancer")
	elif loin < 1.8:
		Input.action_press("reculer")


# Le seul trou du mur de lave : il y tourne en rond en l'attendant.
func _passer_la_vague(a: Object) -> void:
	_tour = false
	var le_long: Vector2 = a.direction.orthogonal() * a.passage
	var place: float = a.avance - _p.rayon() - 2.0
	var ici := _ici()
	if ici.dot(a.direction) < place - 2.0:
		_tourner_autour(Vector2.ZERO, RONDE_M)  # elle est passée
		return
	var profondeur := clampf(ici.dot(a.direction), -12.0, 12.0)
	_tourner_autour(le_long + a.direction * profondeur, 2.0)


# --- Frapper --------------------------------------------------------------------

# [param reste] : le coup doit toucher avant. [param debout] : et l'incantation finir avant.
func _tirer(cible: Node3D, attaques: Array, reste := INF, debout := INF) -> bool:
	if not cible.touchable:
		return false
	if _heros.get_node("Ciblage").cible_actuelle() != cible:
		_heros.get_node("Ciblage").attaquer(cible)
	var loin: float = cible.distance_bord(_heros.global_position)
	for attaque: String in attaques:
		var fiche: Dictionary = Catalogue.capacite_selon_arme(attaque,
			_heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme"))
		var vol := loin / float(fiche["vitesse_projectile"]) if fiche.has("vitesse_projectile") else 0.0
		if loin < float(fiche["portee"]) - 0.5 and _combat.recharge_restante(attaque) == 0.0 \
				and float(fiche.get("incantation_s", 0.0)) < debout \
				and float(fiche.get("incantation_s", 0.0)) + float(fiche["delai_impact"]) + vol < reste \
				and _combat.lancer(attaque):
			return true
	return false


# Il est au sol, sur une île : on s'arrête et on enchaîne, en sautant l'aile en feu.
func _frapper() -> void:
	var reste: float = _p.examen.restant
	if not _p.lac.est_solide(_ici()):
		_tirer(_p.cible, RAPIDES, reste)
		_courir(_cap_vers(_p.lac.a_plat(_p.cible) - _ici()))
		return
	if _combat.incante():
		return
	_regarder(_p.cible)
	# Un sort entier avant de devoir sauter, sinon les tirs rapides.
	var saut := _saut_dans()
	if saut == INF:  # elle revient toujours au même rythme
		var tour: Dictionary = _p.fiche["attaques"]["aile_rase"]
		saut = maxf(_p._aile, 0.0) + float(tour["annonce_s"]) + float(tour["tour_s"]) / 2.0
	if not _heros.is_on_floor() or not _tirer(_p.cible, ["foudre", "boule_de_feu"], reste, saut - SAUTE_S):
		_tirer(_p.cible, RAPIDES, reste)


# On regarde ce qu'on frappe : à l'arrêt, la vue ne revient pas seule derrière le
# héros, il la tourne comme à la souris.
func _regarder(cible: Node3D) -> void:
	var vers: Vector2 = _p.lac.a_plat(cible) - _ici()
	if vers.length() > 0.2:
		_heros.cap = rotate_toward(_heros.cap, _cap_vers(vers), TOURNE_RAD_S * _delta)
	var vue := _heros.get_node("CameraPivot")
	vue.tourner(clampf(angle_difference(vue.rotation.y, _heros.cap + PI) * 4.0, -3.0, 3.0) * _delta, 0.0, false)


# Trois coups, n'importe lesquels. Le vrai œuf a une tache claire à ses pieds. Il tourne
# dans le sens des flammes, entre les deux ; rattrapé, il les traverse au dash.
func _briser() -> void:
	for oeuf in _p.oeufs:
		if not oeuf.vrai:
			continue
		_sens = 1.0
		var ici := _ici()
		var loin: float = ici.distance_to(oeuf.a_plat())
		var devant := Vector2(sin(_heros.cap), cos(_heros.cap))
		if loin < float(_p.fiche["oeuf"]["flammes"]["a_m"]) + 1.0 \
				and (_flammes(oeuf, ici + devant * 1.5, 0.12) > 0 or _flammes(oeuf, ici, 0.2) > 0):
			_combat.lancer("dash")
			Input.action_press("avancer")
			return
		_tirer(oeuf.cible, RAPIDES)
		_tourner_autour(oeuf.a_plat(), 6.0)
		return


func _toucher_l_autel() -> void:
	if _p.autel == null or _p.autel.toucher(_heros):
		return
	_courir(_cap_vers(_p.lac.a_plat(_p.autel) - _ici()))
