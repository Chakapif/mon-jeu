extends RefCounted
## =============================================================================
## pilote_phenix.gd — Un joueur appliqué, pour les tests et les films du Phénix
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction
## humain, et ne sait que ce qu'un joueur voit : l'oiseau, son reflet ou sa lueur,
## les zones rouges, les murs de feu et l'anneau jaune. Il tourne en réglant le cap,
## comme avec la souris.
##   var pilote := Pilote.new(heros, plateforme)
##   pilote.jouer(delta)    à chaque image physique
##
## En vol : il court en rond autour de l'oiseau pour l'enfermer, en tirant. Piégé :
## il enchaîne ses attaques. Œuf : trois tirs rapides.

const REACTION := 0.35
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter"]
const TOUR_M := 3.6          # le rayon de ses boucles
const PREVOIT_S := 1.0       # jusqu'où il regarde s'il court dans du rouge
const TOURNE_RAD_S := 14.0   # un coup de souris
const ORDRE := ["foudre", "boule_de_feu", "coup_puissant", "lancer_poignards"]
const RAPIDES := ["coup_puissant", "lancer_poignards"]  # se lancent en courant

## Boucles commencées, pour le bilan du test.
var tours := 0

var _heros: CharacterBody3D
var _combat: Node
var _p: PlateformeElement
var _temps := 0.0
var _delta := 1.0 / 60.0
var _vues := {}           # attaque -> instant où il l'a vue
var _avant := Vector2.INF # où était l'oiseau à l'image d'avant
var _allure := Vector2.ZERO
var _tour := false        # il est en train de tourner autour de « _centre »
var _centre := Vector2.ZERO
var _sens := 1.0


func _init(heros: CharacterBody3D, plateforme: PlateformeElement) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_p = plateforme
	_p.lac.boucle_fermee.connect(func(_joueur: Node3D, _polygone: PackedVector2Array) -> void: _tour = false)


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	_delta = delta
	tout_relacher()
	if not _combat.est_vivant():
		return
	_parer()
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
	return _temps - _vues[attaque.get_instance_id()] > REACTION


func _parer() -> void:
	for a in _p.attaques.en_cours:
		if a.sorte == "aile" and a.joueur == _heros and _vue(a) and a.restant < 1.0 \
				and not _combat.bouclier_leve():
			_combat.lancer("blocage")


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
		if a.sorte != "aile" and _vue(a):
			total += _touche(a, chemin)
	for etape: Array in chemin:
		for mur in _p.attaques.murs:
			if etape[1] < mur.reste and Geometry2D.get_closest_point_to_segment(etape[0], mur.a, mur.b) \
					.distance_to(etape[0]) < 1.2:
				total += 1
		if etape[0].length() > _p.rayon() + 2.0:
			total += 1
	return total


func _touche(a: Object, chemin: Array) -> int:
	var verrou := float(_p.fiche["attaques"]["verrou_s"])
	var centre: Vector2 = a.centre
	if a.sorte in ["geyser", "traversee"] and a.restant > verrou:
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
			"geyser":
				if absf(quand - a.restant) < 0.08 and ici.distance_to(centre) < a.rayon + 0.5:
					total += 5
			"traversee":
				if quand > a.restant - 0.05 and absf((ici - centre).cross(a.direction)) \
						< float(_p.fiche["attaques"]["traversee"]["largeur_m"]) / 2.0 + 0.6:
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
	_heros.cap = rotate_toward(_heros.cap, choisi, TOURNE_RAD_S * _delta)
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
	_tirer(_p.cible, RAPIDES)
	var lui := Vector2(oiseau.position.x, oiseau.position.z)
	_allure = (lui - _avant) / _delta if _avant != Vector2.INF else Vector2.ZERO
	_avant = lui
	for a in _p.attaques.en_cours:
		if a.sorte == "vague" and _vue(a):
			_passer_la_vague(a)
			return
	if _p.attaques.occupe(oiseau) or _allure.length() > 6.0:
		_tour = false  # il attaque ou il revient : on reste au milieu, sans s'arrêter
		_tourner_autour(Vector2.ZERO, 6.0)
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


# Le seul trou du mur de lave : il y tourne en rond en l'attendant.
func _passer_la_vague(a: Object) -> void:
	_tour = false
	var le_long: Vector2 = a.direction.orthogonal() * a.passage
	var place: float = a.avance - _p.rayon() - 2.0
	var ici := _ici()
	if ici.dot(a.direction) < place - 2.0:
		_tourner_autour(Vector2.ZERO, 6.0)  # elle est passée
		return
	var profondeur := clampf(ici.dot(a.direction), -12.0, 12.0)
	_tourner_autour(le_long + a.direction * profondeur, 2.0)


# --- Frapper --------------------------------------------------------------------

func _tirer(cible: Node3D, attaques: Array, reste := INF) -> bool:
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
				and float(fiche.get("incantation_s", 0.0)) + float(fiche["delai_impact"]) + vol < reste \
				and _combat.lancer(attaque):
			return true
	return false


# Il est au sol, sur une île : on s'arrête et on enchaîne, sauf pour un geyser.
func _frapper() -> void:
	var reste: float = _p.examen.restant
	if not _p.lac.est_solide(_ici()):
		_tirer(_p.cible, RAPIDES, reste)
		_courir(_cap_vers(_p.lac.a_plat(_p.cible) - _ici()))
		return
	var geyser := INF
	for a in _p.attaques.en_cours:
		if a.sorte == "geyser" and _vue(a):
			geyser = a.restant
			if a.restant < float(_p.fiche["attaques"]["verrou_s"]) and _ici().distance_to(a.centre) < a.rayon + 0.6:
				_s_ecarter(a)
				return
	if _combat.incante():
		return
	_regarder(_p.cible)
	# Un sort entier avant de devoir bouger, sinon les tirs rapides.
	if geyser == INF or not _tirer(_p.cible, ["foudre", "boule_de_feu"], minf(geyser - 0.8, reste)):
		_tirer(_p.cible, ORDRE if geyser == INF else RAPIDES, reste)


# Le point de l'île le plus proche hors du geyser.
func _s_ecarter(a: Object) -> void:
	var ici := _ici()
	var meilleur := ici
	var pres := INF
	for n in 24:
		var point: Vector2 = a.centre + Vector2.from_angle(TAU * n / 24.0) * (a.rayon + 1.0)
		var note := point.distance_to(ici) + (0.0 if _p.lac.est_solide(point) else 100.0)
		if note < pres:
			pres = note
			meilleur = point
	_heros.cap = _cap_vers(meilleur - ici)
	Input.action_press("avancer")


# On regarde ce qu'on frappe : à l'arrêt, la vue ne revient pas seule derrière le
# héros, il la tourne comme à la souris.
func _regarder(cible: Node3D) -> void:
	var vers: Vector2 = _p.lac.a_plat(cible) - _ici()
	if vers.length() > 0.2:
		_heros.cap = rotate_toward(_heros.cap, _cap_vers(vers), TOURNE_RAD_S * _delta)
	var vue := _heros.get_node("CameraPivot")
	vue.tourner(clampf(angle_difference(vue.rotation.y, _heros.cap + PI) * 4.0, -3.0, 3.0) * _delta, 0.0, false)


# Trois coups, n'importe lesquels. Le vrai œuf a une tache claire à ses pieds.
func _briser() -> void:
	for oeuf in _p.oeufs:
		if oeuf.vrai:
			_tirer(oeuf.cible, RAPIDES)
			_tourner_autour(oeuf.a_plat(), 7.0)
			return


func _toucher_l_autel() -> void:
	if _p.autel == null or _p.autel.toucher(_heros):
		return
	_courir(_cap_vers(_p.lac.a_plat(_p.autel) - _ici()))
