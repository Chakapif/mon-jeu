extends RefCounted
## =============================================================================
## pilote_foudre.gd — Un joueur appliqué, pour les tests et les films de la Foudre
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, et ne sait que ce qu'un
## joueur voit : les zones annoncées, les boules, sa charge, le silence.
##   var pilote := Pilote.new(heros, plateforme)   une fois la plateforme démarrée
##   pilote.jouer(delta)       à chaque image physique, jusqu'à l'autel compris
##   pilote.lacher_tout()      à la fin

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
## Ses attaques, de la plus forte à la plus faible ; les lentes s'incantent.
const LENTS := ["foudre", "boule_de_feu"]
const RAPIDES := ["coup_puissant", "lancer_poignards"]
## Sous une zone rouge, il en sort quand il lui reste moins que cela.
const SORT_S := 1.8
## Contre un gardien, il frappe jusqu'à ce moment : trois mètres, c'est 0,3 s de course.
const DERNIER_MOMENT_S := 0.75
const FIN_D_EXAMEN_S := 0.4  # entre la fin d'une incantation et le coup, avec une marge
const DASH_M := 8.0
const ANTICIPE_S := 1.8
const ENTRE_DEUX_PARADES_S := 5.0
const TOURNE_RAD_S := 2.2  # la vue, à l'arrêt : pas plus vite qu'une main

var _joueur: CharacterBody3D
var _combat: Node
var _p: Node3D            # la plateforme
var _temps := 0.0
var _derniere_parade := -INF
var _touches := {}        # action -> tenue
var _saut := 0            # pas avant de relâcher la touche
var _etape := 0           # où il en est du morceau de circuit
var _morceau := -1


func _init(joueur: CharacterBody3D, plateforme: Node3D) -> void:
	_joueur = joueur
	_combat = joueur.get_node("CombatJoueur")
	_p = plateforme
	_p.phase_commencee.connect(func(_rang: int, _rappel: bool) -> void:
		_etape = 0
		lacher_tout())
	# Une grosse erreur ramène au début du morceau : lui aussi recommence.
	_p.punitions.commencee.connect(func(_j: Node3D, _esprit: String, _erreur: String, majeure: bool) -> void:
		if majeure:
			_etape = 0)


func jouer(delta: float) -> void:
	_temps += delta
	if not _combat.est_vivant() or _p.vaincu and _p.autel == null:
		lacher_tout()
		return
	if _p.vaincu:
		_toucher_l_autel()
	elif _p.elementaire.touchable:
		_un_pas_d_examen()
	elif _p.phase == null:
		_relacher_le_saut()
	elif _p.rang == 1:
		if _p.phase.plonge:
			_parer_le_plongeon()
		else:
			_un_pas_de_pylones()
	elif _p.rang == 2:
		_un_pas_de_moities()
	elif _p.rang == 3:
		if _p.phase.rang != _morceau:
			_morceau = _p.phase.rang
			_etape = 0
			lacher_tout()
		_un_pas_de_circuit()
	_tourner_la_vue(delta)


# --- Les touches ------------------------------------------------------------------

func tenir(action: String, tenue: bool) -> void:
	if _touches.get(action, false) == tenue:
		return
	_touches[action] = tenue
	if tenue:
		Input.action_press(action)
	else:
		Input.action_release(action)


func lacher_tout() -> void:
	_saut = 0
	Input.action_release("sauter")
	for action: String in _touches.keys():
		tenir(action, false)


## Court vers [param point] ; vrai quand il y est.
func aller_vers(point: Vector3, pres := 0.6) -> bool:
	var vers := point - _joueur.global_position
	vers.y = 0.0
	if vers.length() <= pres:
		tenir("avancer", false)
		return true
	_joueur.cap = atan2(vers.x, vers.z)
	tenir("avancer", true)
	return false


# Un appui ne compte qu'au pas d'après, et un second appui trop tôt l'effacerait.
func _appuyer_sur_saut() -> void:
	if _saut == 0:
		_saut = 4
		Input.action_press("sauter")


func _relacher_le_saut() -> void:
	if _saut > 0:
		_saut -= 1
		if _saut == 0:
			Input.action_release("sauter")


# La caméra ne revient derrière le héros que s'il court. À l'arrêt, un joueur la tourne
# vers le boss (clic gauche tenu).
func _tourner_la_vue(delta: float) -> void:
	if _p.vaincu or _p.rang < 1 or _p.rang > 2 or _joueur.en_deplacement or not _joueur.is_physics_processing():
		return
	var vers := _a_regarder() - _joueur.global_position
	vers.y = 0.0
	if vers.length() > 1.5:
		var ecart := angle_difference(_joueur.camera_rig.rotation.y, atan2(vers.x, vers.z) + PI)
		_joueur.camera_rig.rotation.y += clampf(ecart * 3.0, -TOURNE_RAD_S, TOURNE_RAD_S) * delta


func _a_regarder() -> Vector3:
	if _p.elementaire.touchable or _p.rang == 1 or _p.phase == null:
		return _p.elementaire.global_position
	var a: Vector3 = _p.phase.moities[0].global_position
	var b: Vector3 = _p.phase.moities[1].global_position
	if _p.phase.temps == _p.phase.Temps.CORDE:
		return (a + b) / 2.0
	return a if a.distance_to(_joueur.global_position) < b.distance_to(_joueur.global_position) else b


func _toucher_l_autel() -> void:
	_relacher_le_saut()
	if aller_vers(_p.autel.global_position, 2.6):
		_p.autel.toucher(_joueur)


# --- Éviter -----------------------------------------------------------------------

func _en(x: float, z: float, y := 0.05) -> Vector3:
	return _p.arene.to_global(Vector3(x, y, z))


func boules() -> Array:
	return _p.attaques.get_children().filter(func(n: Node) -> bool: return n is Node3D and n.has_method("lancer") and not n.is_queued_for_deletion())


func danger(point: Vector3) -> float:
	return minf(minf(_p.arene.menace(point), _p.attaques.menace(point)), _p.ciel.menace(point))


## Court vers [param but] en évitant ce qui va tomber. Dessous, il sort au plus court.
## Dehors, il imagine sa course dans chaque direction, et n'y va pas s'il serait
## dessous au mauvais moment. [param poursuivant] : à ne pas approcher.
func _esquiver_vers(but: Vector3, poursuivant: Node3D = null) -> void:
	var ici := _joueur.global_position
	if danger(ici) < SORT_S:
		var libres: Array = range(16).map(func(i: int) -> Vector3:
			return Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)).filter(func(sens: Vector3) -> bool:
				return poursuivant == null or Formes.a_plat(ici + sens * 3.0, poursuivant.global_position) > 4.5)
		var sortie := _sortie_la_plus_courte(ici, but, libres)
		if sortie != Vector3.ZERO:
			aller_vers(ici + sortie * 5.0)
			return
	var vers := but - ici
	vers.y = 0.0
	var arrive := vers.length() <= 0.8
	var devant := Vector3.BACK if arrive else vers.normalized()
	var choix := Vector3.ZERO
	var meilleur := -INF
	for angle: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6, 2.2, -2.2, PI, INF]:
		var sens := Vector3.ZERO if angle == INF else devant.rotated(Vector3.UP, angle)
		# Sur place, il n'avance pas ; arrivé, c'est ce qu'il préfère.
		var note := (0.5 if arrive else 0.1) if angle == INF else (0.0 if arrive else cos(angle))
		var loin := vers.length() if absf(angle) < 1.5 and not arrive else INF
		note += 4.0 * minf(_touche_dans(ici, sens, loin), ANTICIPE_S)
		if angle != INF and (_p.arene.morceau_sous(ici + sens * 1.5) < 0 or _p.arene.morceau_sous(ici + sens * 3.0) < 0):
			continue
		if poursuivant != null and Formes.a_plat(ici + sens * 3.0, poursuivant.global_position) < 4.5:
			note -= 3.0
		if note > meilleur:
			meilleur = note
			choix = sens
	if choix == Vector3.ZERO:
		tenir("avancer", false)
	else:
		aller_vers(ici + choix * 5.0)


# Dans combien de secondes il serait touché en courant vers [param sens], arrêté au bout
# de [param loin] mètres ; INF : pas avant ANTICIPE_S.
func _touche_dans(ici: Vector3, sens: Vector3, loin: float) -> float:
	for i in range(1, roundi(ANTICIPE_S * 10.0) + 1):
		var t := i / 10.0
		var tombe := danger(ici + sens * minf(_joueur.vitesse * t, loin))
		if tombe > t - 0.15 and tombe < t + 0.15:
			return t
	return INF


# Il s'y tient : à chaque pas, la sortie choisie devient plus courte que les autres.
func _sortie_la_plus_courte(ici: Vector3, but: Vector3, directions: Array) -> Vector3:
	var choix := Vector3.ZERO
	var plus_court := INF
	for sens: Vector3 in directions:
		for pas in range(1, 15):
			var la := ici + sens * (pas * 0.5)
			if _p.arene.morceau_sous(la) < 0:
				break
			if danger(la) < SORT_S or danger(la + sens * 0.6) < SORT_S:
				continue
			var trajet := pas * 0.5 + 0.02 * la.distance_to(but)
			if trajet < plus_court:
				plus_court = trajet
				choix = sens
			break
	return choix


# Jamais vers le vide : il tourne jusqu'à trouver du sol sur toute la longueur.
func _dasher(tourner := 0.0) -> void:
	for angle: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]:
		var cap: float = _joueur.cap + tourner + angle
		var sens := Vector3(sin(cap), 0.0, cos(cap))
		if [2.0, 4.0, 6.0, DASH_M].all(func(loin: float) -> bool:
				return _p.arene.morceau_sous(_joueur.global_position + sens * loin) >= 0):
			_joueur.cap = cap
			break
	_combat.lancer("dash")


# --- Phase 1 : les pylônes, puis le plongeon ----------------------------------------

func _un_pas_de_pylones() -> void:
	_relacher_le_saut()
	if not _joueur.is_physics_processing() or Etourdissement.est_etourdi(_joueur):
		return
	var contraires: Array = _p.phase.allumes().filter(func(py: Node3D) -> bool: return py.couleur != _p.aimants[_joueur].couleur)
	# Plus rien de couleur contraire : il lui faut une parade, une toutes les 5 s.
	var lancees := boules()
	if not lancees.is_empty():
		var ecart: float = lancees[0].global_position.distance_to(_joueur.global_position + Vector3.UP)
		if contraires.is_empty() and ecart < 4.0 and _temps - _derniere_parade >= ENTRE_DEUX_PARADES_S and _combat.lancer("blocage"):
			_derniere_parade = _temps
		elif not contraires.is_empty() and ecart < 3.4 and not _combat.bouclier_leve():
			_dasher(PI / 2.0)
	for pylone: Node3D in _p.pylones:
		if not pylone.porte(_joueur):
			continue
		if pylone in contraires:
			tenir("avancer", false)
			_combat.lancer("lancer_poignards")
			return
	if contraires.is_empty():
		_esquiver_vers(_en(0, 0))
		return
	contraires.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _joueur.global_position.distance_to(a.global_position) < _joueur.global_position.distance_to(b.global_position))
	var but: Node3D = contraires[0]
	var sens: Vector3 = but.global_position - _joueur.global_position
	sens.y = 0.0
	if _joueur.is_on_floor() and _p.aimants[_joueur].pole_vise(sens) == but:
		aller_vers(but.global_position)
		_appuyer_sur_saut()
	else:
		_esquiver_vers(_en(0, 0))


func _parer_le_plongeon() -> void:
	_relacher_le_saut()
	if _p.phase._chute >= 0.0 and _p.phase._chute < 0.5:
		tenir("avancer", false)
		_combat.lancer("blocage")
	else:
		_esquiver_vers(_en(0, 0))


# --- Phase 2 : la corde, puis la chasse ----------------------------------------------

func un_pas_de_corde() -> void:
	_relacher_le_saut()
	var phase: Node3D = _p.phase
	if phase._reste > 0.0:
		_esquiver_vers(_en(0, 0))
		return
	var ici: Vector3 = _joueur.global_position - _p.arene.global_position
	var devant: float = ici.dot(phase._marche) - phase._avance
	# Un éclair sur lui : il s'écarte le long de la corde.
	if _p.ciel.menace(_joueur.global_position) < SORT_S:
		aller_vers(_joueur.global_position
			+ _sortie_la_plus_courte(_joueur.global_position, _en(0, 0), [phase._axe, -phase._axe]) * 5.0)
	elif _joueur.is_on_floor():
		tenir("avancer", false)
	if devant > 0.0 and devant < 5.6 and _joueur.is_on_floor():
		_appuyer_sur_saut()


func _un_pas_de_moities() -> void:
	_relacher_le_saut()
	var phase: Node3D = _p.phase
	if phase.temps == phase.Temps.CORDE:
		un_pas_de_corde()
		return
	if phase.temps != phase.Temps.CHASSE:
		return
	if phase.pretes():
		_dasher()
	for boule in boules():
		if boule.global_position.distance_to(_joueur.global_position + Vector3.UP) < 4.0:
			_combat.lancer("blocage")
	var fuyarde: Node3D = phase.moities[0] if phase.moities[0].couleur == _p.aimants[_joueur].couleur else phase.moities[1]
	_esquiver_vers(fuyarde.global_position, phase.moities[1] if fuyarde == phase.moities[0] else phase.moities[0])


# --- Phase 3 : le circuit --------------------------------------------------------------

func _un_pas_de_circuit() -> void:
	_relacher_le_saut()
	if Etourdissement.est_etourdi(_joueur):
		return
	var phase: Node3D = _p.phase
	if phase.rang >= 0 and phase.au_combat(_joueur):
		_etape = 1 if phase.rang == 3 else 0  # il est déjà sur le quatrième morceau
		un_pas_de_gardien(phase.gardiens[phase.rang])
		return
	# Un éclair juste devant : il l'attend un instant, sauf si lui-même est dessous.
	if phase.rang in [0, 2, 3] and _joueur.is_on_floor():
		var devant: Vector3 = _joueur.global_position + _joueur.devant() * 3.0
		if _p.ciel.menace(_joueur.global_position) > 0.9 and _p.ciel.menace(devant) < 0.9:
			tenir("avancer", false)
			return
	match phase.rang:
		0:
			var places: Array[Vector3] = [_en(-13, -26)]
			for nuage: Array in phase._r["nuages"]["places_m"]:
				places.append(_en(nuage[0], nuage[1], nuage[2]))
			places.append(_en(14.5, -28.5))
			_etape = mini(_etape, places.size() - 1)
			_sauter_de_place_en_place(places)
		1:
			if not phase.rail.porte(_joueur):
				aller_vers(phase.rail.depart(), 0.3)
				return
			tenir("avancer", false)
			var cote: float = phase.rail.cote(_joueur)
			var voulu := _cote_libre(phase.rail)
			tenir("pas_droite", cote < voulu - 0.3)
			tenir("pas_gauche", cote > voulu + 0.3)
		2:
			tenir("pas_droite", false)
			tenir("pas_gauche", false)
			var ici: Vector3 = _joueur.global_position - phase.boucle.global_position
			ici.y = 0.0
			aller_vers(Vector3(phase.boucle.global_position.x, _p.arene.global_position.y, phase.boucle.global_position.z)
				+ ici.normalized().rotated(Vector3.UP, 0.4) * 4.6, 0.1)
		3:
			if phase.silence.force < 0.5 and phase.silence.temps != 0:
				tenir("avancer", false)
				return
			var chemin: Array[Vector3] = [_en(18, 21), _en(-20, 22), _en(-22, 12), phase.borne]
			# Le socle du pylône est en travers : on le contourne.
			if _joueur.global_position.x > 21.0 and _joueur.global_position.z > 26.0:
				chemin[0] = _en(19, 30)
			if aller_vers(chemin[mini(_etape, 3)], 1.0):
				_etape += 1


# Le côté du rail où le prochain éclair ne tombe pas.
func _cote_libre(rail: Node3D) -> float:
	for annonce: Dictionary in _p.ciel._annonces:
		var la: Dictionary = rail.prevoir(_joueur, annonce["reste"])
		if la.is_empty() or Formes.a_plat(la["repere"].origin, annonce["point"]) > 4.0:
			continue
		var milieu: float = (annonce["point"] - la["repere"].origin).dot(la["repere"].basis.x)
		return milieu - 2.3 if milieu > 0.0 else milieu + 2.3
	return rail.cote(_joueur)


# Saute dès qu'il n'y a plus de sol un peu devant lui.
func _sauter_de_place_en_place(places: Array[Vector3]) -> void:
	if aller_vers(places[_etape], 0.7) and _joueur.is_on_floor():
		_etape = mini(_etape + 1, places.size() - 1)
		aller_vers(places[_etape])
	if not _joueur.is_on_floor():
		return
	# Un éclair tombera là-bas pendant le saut : il attend sur son nuage.
	var menace: float = _p.ciel.menace(places[_etape])
	var trajet := maxf(Formes.a_plat(_joueur.global_position, places[_etape]) / _joueur.vitesse, 0.7)
	if menace < trajet + 0.4 and _p.ciel.menace(_joueur.global_position) == INF:
		tenir("avancer", false)
		return
	var devant: Vector3 = _joueur.global_position + _joueur.devant() * 0.6 + Vector3.UP * 0.5
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(devant, devant + Vector3.DOWN * 1.5, 1, [_joueur.get_rid()]))
	if sol.is_empty() and _touches.get("avancer", false):
		_appuyer_sur_saut()


# Au contact, mais jamais sous un éclair : un pas de côté au dernier moment, et un sort
# lent dès que l'éclair d'avant est tombé, s'il a le temps de finir.
func un_pas_de_gardien(gardien: Node3D) -> void:
	var menace: float = _p.ciel.menace(_joueur.global_position)
	if menace < DERNIER_MOMENT_S:
		_relacher_le_saut()
		var abri := _abri_pres_de(gardien)
		if abri.is_finite():
			aller_vers(abri, 0.2)
			return
	_frapper_de_pres(gardien, (LENTS + RAPIDES).filter(func(sort: String) -> bool:
		var preparation: float = Catalogue.obtenir_capacite(sort).get("incantation_s", 0.0)
		return preparation == 0.0 or menace - preparation > DERNIER_MOMENT_S))


# La place sûre la plus proche, autour du gardien ; INF s'il n'y en a pas.
func _abri_pres_de(gardien: Node3D) -> Vector3:
	var ici := _joueur.global_position
	for rayon: float in [2.2, 4.0, 6.0]:
		var choix := Vector3.INF
		for i in 12:
			var la: Vector3 = gardien.global_position + Vector3(rayon, 0, 0).rotated(Vector3.UP, i * TAU / 12.0)
			if _p.ciel.menace(la) == INF and _p.arene.morceau_sous(la) == gardien.morceau \
					and _p.pylones.all(func(py: Node3D) -> bool: return Formes.a_plat(py.global_position, la) > 3.4) \
					and ici.distance_to(la) < ici.distance_to(choix):
				choix = la
		if choix.is_finite():
			return choix
	return Vector3.INF


# --- Frapper ------------------------------------------------------------------------------

# Au contact, ce qui rend le plus par seconde d'abord, comme dans examen_degats.gd. À la
# fin, un sort lent n'aurait plus le temps de partir : des coups rapides.
func _un_pas_d_examen() -> void:
	var reste: float = _p.examen.restant
	_frapper_de_pres(_p.elementaire, (LENTS + RAPIDES).filter(func(sort: String) -> bool:
		var preparation: float = Catalogue.obtenir_capacite(sort).get("incantation_s", 0.0)
		return preparation == 0.0 or preparation + FIN_D_EXAMEN_S < reste))


func _frapper_de_pres(cible: Node3D, sorts: Array) -> void:
	_relacher_le_saut()
	tenir("pas_droite", false)
	tenir("pas_gauche", false)
	var ciblage := _joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != cible or not _combat.get_node("CoupAutomatique").engagee:
		ciblage.attaquer(cible)
	if cible.distance_bord(_joueur.global_position) > 1.8:
		if not _combat.incante():
			aller_vers(_contourner(cible.global_position))
		return
	tenir("avancer", false)
	var vers: Vector3 = cible.global_position - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	if _combat.en_action():
		return
	for sort: String in sorts:
		if _combat.lancer(sort):
			return


# Un socle sur le chemin : passer à côté, comme le ferait un joueur.
func _contourner(but: Vector3) -> Vector3:
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var la := Vector2(but.x, but.z)
	for pylone: Node3D in _p.pylones:
		var pied := Vector2(pylone.global_position.x, pylone.global_position.z)
		var pres := Geometry2D.get_closest_point_to_segment(pied, ici, la)
		if pres.distance_to(pied) < 3.2:
			var cote := (la - ici).orthogonal().normalized()
			if cote.dot(pres - pied) < 0.0:
				cote = -cote
			var detour := pied + cote * 4.5
			return Vector3(detour.x, but.y, detour.y)
	return but
