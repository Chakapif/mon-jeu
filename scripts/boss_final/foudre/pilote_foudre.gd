extends RefCounted
## =============================================================================
## pilote_foudre.gd — Un joueur appliqué, pour les tests et les films de la Foudre
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, et ne sait que ce qu'un
## joueur voit : les dessins allumés, les fils, les dalles qui brillent, les zones
## annoncées, sa charge. Il ne connaît jamais la réponse d'une porte : il la lit.
##   var pilote := Pilote.new(heros, plateforme)   une fois la plateforme démarrée
##   pilote.jouer(delta)       à chaque image physique, jusqu'à l'autel compris
##   pilote.lacher_tout()      à la fin
## Pour savoir si le combat est assez dur, le rendre maladroit : il réagit plus tard et
## rate une partie de ses gestes. Il doit alors perdre le plus souvent.
##   pilote.reaction = 0.4 ; pilote.part_ratee = 0.2

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")
## Ses attaques, de la plus forte à la plus faible ; les lentes s'incantent.
const LENTS := ["foudre", "boule_de_feu"]
const RAPIDES := ["coup_puissant", "lancer_poignards"]
## Sous une zone rouge, il en sort quand il lui reste moins que cela.
const SORT_S := 1.8
const FIN_D_EXAMEN_S := 0.4  # entre la fin d'une incantation et le coup, avec une marge
const DASH_M := 6.4
const ANTICIPE_S := 1.8
const GARDE_LE_CAP := 0.5
const PRES_DU_CHOC_M := 11.0
const TOURNE_RAD_S := 2.2    # la vue, à l'arrêt : pas plus vite qu'une main
## Ce qu'il lui faut pour lire : une porte, le grand circuit, le labyrinthe.
const LECTURE_PORTE_S := 0.6
const LECTURE_ASSEMBLAGE_S := 2.0
const LECTURE_LABYRINTHE_S := 0.8

## Secondes entre ce qu'il voit et ce qu'il fait ; part des gestes qu'il rate.
var reaction := 0.25
var part_ratee := 0.0
## Ce qu'il a raté exprès, pour le compte rendu.
var gestes := 0
var rates := 0

var _joueur: CharacterBody3D
var _combat: Node
var _p: Node3D            # la plateforme
var _temps := 0.0
var _touches := {}        # action -> tenue
var _saut := 0            # pas avant de relâcher la touche
var _vus := {}            # chose -> quand il l'a vue
var _tirages := {}        # geste à faire -> il va le rater
var _cible: Array = []    # le dessin qu'il a choisi de former
var _cible_de: Object     # pour quelle porte
var _retenu: Array[Vector2i] = []  # les dalles qu'il a vues s'allumer
var _sens := Vector3.ZERO  # vers où il court en esquivant : il n'en change pas pour rien
var _fuyard: Node3D        # le morceau qu'il a choisi d'approcher


func _init(joueur: CharacterBody3D, plateforme: Node3D) -> void:
	_joueur = joueur
	_combat = joueur.get_node("CombatJoueur")
	_p = plateforme
	_p.phase_commencee.connect(func(_rang: int) -> void: lacher_tout())


func jouer(delta: float) -> void:
	_temps += delta
	if not _combat.est_vivant() or _p.vaincu and _p.autel == null:
		lacher_tout()
		return
	_relacher_le_saut()
	tenir("reculer", false)
	if _p.vaincu:
		_toucher_l_autel()
	elif _p.phase == null or Etourdissement.est_etourdi(_joueur):
		tenir("avancer", false)
		_regarder_les_dalles()
	elif _p.elementaire.touchable:
		_un_pas_d_examen()
	elif _p.rang == 1:
		if _p.phase.passage != null and _p.phase.porte.franchissable:
			_un_pas_de_passage(_p.phase.passage, delta)
		elif _p.phase.passage != null:
			_attendre_le_passage()
		else:
			_un_pas_de_porte(_p.phase.porte, LECTURE_PORTE_S)
	elif _p.rang == 2:
		_un_pas_de_morceaux()
	elif _p.rang == 3:
		_un_pas_de_porte(_p.phase.assemblage, LECTURE_ASSEMBLAGE_S)
	_tourner_la_vue(delta)


# --- Ce qu'il voit, ce qu'il rate -----------------------------------------------------

# Vrai quand il a eu le temps de réagir à [param chose].
func _vu(chose: Variant, delai := reaction) -> bool:
	if not _vus.has(chose):
		_vus[chose] = _temps
	return _temps - _vus[chose] >= delai


# Tiré une fois pour chaque chose à faire.
func _rate(chose: Variant) -> bool:
	if not _tirages.has(chose):
		_tirages[chose] = randf() < part_ratee
		gestes += 1
		rates += 1 if _tirages[chose] else 0
	return _tirages[chose]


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
func _sauter() -> void:
	if _saut == 0 and _joueur.is_on_floor():
		_saut = 4
		Input.action_press("sauter")


func _relacher_le_saut() -> void:
	if _saut > 0:
		_saut -= 1
		if _saut == 0:
			Input.action_release("sauter")


# La caméra ne revient derrière le héros que s'il court. À l'arrêt, un joueur la tourne
# vers ce qui compte (clic gauche tenu).
func _tourner_la_vue(delta: float) -> void:
	if _p.vaincu or _p.phase == null or _joueur.en_deplacement or not _joueur.is_physics_processing():
		return
	var vers := _a_regarder() - _joueur.global_position
	vers.y = 0.0
	if vers.length() > 1.5:
		var ecart := angle_difference(_joueur.camera_rig.rotation.y, atan2(vers.x, vers.z) + PI)
		_joueur.camera_rig.rotation.y += clampf(ecart * 3.0, -TOURNE_RAD_S, TOURNE_RAD_S) * delta


func _a_regarder() -> Vector3:
	if _p.elementaire.touchable:
		return _p.elementaire.global_position
	match _p.rang:
		1:
			return _p.phase.porte.to_global(Vector3(0.0, 0.0, -30.0))
		2:
			if not _p.phase.cordes.is_empty():
				var bouts: Array = _p.phase.cordes[0]["bouts"]
				return (bouts[0].global_position + bouts[1].global_position) / 2.0
			return _le_plus_pres(_p.phase.morceaux).global_position
	return _p.phase.assemblage.global_position


func _toucher_l_autel() -> void:
	if aller_vers(_p.autel.global_position, 2.6):
		_p.autel.toucher(_joueur)


# --- Éviter -----------------------------------------------------------------------

# Vrai s'il y a du sol sous ce point, là où l'on se bat en ce moment.
func _du_sol(point: Vector3) -> bool:
	if _p.rang == 1:
		return Formes.a_plat(point, _p.chemin.centre(_p.phase.etape)) < _p.chemin.rayon() - 0.5
	return _p.arene.dedans(point, 0.5)


# Secondes avant qu'une zone annoncée frappe ce point ; INF : aucune, ou il la rate.
func danger(point: Vector3) -> float:
	var case: float = _p.arene.menace(point)
	if case < INF and (not _vu(["cases", roundi((_temps + case) * 4.0)]) or _rate(["cases", roundi((_temps + case) * 2.0)])):
		case = INF
	var plus_tot := case
	for annonce: Dictionary in _p.ciel._annonces:
		if annonce["reste"] < plus_tot and _p.ciel._dans(annonce, point) and _vu(annonce["dessin"]) and not _rate(annonce["dessin"]):
			plus_tot = annonce["reste"]
	return plus_tot


## Court vers [param but] en évitant ce qui va tomber. Dessous, il sort au plus court.
## Dehors, il imagine sa course dans chaque direction, et n'y va pas s'il serait dessous
## au mauvais moment. [param poursuivants] : à ne pas approcher.
func _esquiver_vers(but: Vector3, poursuivants: Array = []) -> void:
	var ici := _joueur.global_position
	if danger(ici) < SORT_S:
		var libres: Array = range(16).map(func(i: int) -> Vector3:
			return Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)).filter(func(sens: Vector3) -> bool:
				return not _trop_pres(ici + sens * 3.0, poursuivants))
		var sortie := _sortie_la_plus_courte(ici, but, libres)
		if sortie != Vector3.ZERO:
			aller_vers(ici + sortie * 5.0)
			return
	var vers := but - ici
	vers.y = 0.0
	var arrive := vers.length() <= 0.5
	var devant := Vector3.BACK if arrive else vers.normalized()
	var choix := Vector3.ZERO
	var meilleur := -INF
	for angle: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6, 2.2, -2.2, PI, INF]:
		var sens := Vector3.ZERO if angle == INF else devant.rotated(Vector3.UP, angle)
		# Sur place, il n'avance pas ; arrivé, c'est ce qu'il préfère.
		var note := (0.5 if arrive else 0.1) if angle == INF else (0.0 if arrive else cos(angle))
		var loin := vers.length() if absf(angle) < 1.5 and not arrive else INF
		note += 4.0 * minf(_touche_dans(ici, sens, loin), ANTICIPE_S)
		if angle != INF and _pylone_devant(ici, sens, loin):
			continue
		if angle != INF and (not _du_sol(ici + sens * minf(1.5, loin)) or not _du_sol(ici + sens * minf(3.0, loin))):
			continue
		if _trop_pres(ici + sens * 3.0, poursuivants):
			note -= 3.0
		note += GARDE_LE_CAP * sens.dot(_sens)
		if note > meilleur:
			meilleur = note
			choix = sens
	_sens = choix
	if choix == Vector3.ZERO:
		tenir("avancer", false)
	else:
		aller_vers(ici + choix * minf(5.0, maxf(vers.length(), 0.3)) if choix == devant else ici + choix * 5.0, 0.2)


# On bute contre un pylône : il en fait le tour.
func _pylone_devant(ici: Vector3, sens: Vector3, loin: float) -> bool:
	var circuit: Node3D = _p.phase.porte if _p.rang == 1 else (_p.phase.assemblage if _p.rang == 3 else null)
	if circuit == null:
		return false
	return circuit.pylones.any(func(pylone: Node3D) -> bool:
		var vers := pylone.global_position - ici
		vers.y = 0.0
		var devant := vers.dot(sens)
		return devant > 0.0 and devant < minf(loin, 3.0) + 0.8 and (vers - sens * devant).length() < 0.85)


func _trop_pres(point: Vector3, poursuivants: Array) -> bool:
	return poursuivants.any(func(autre: Node3D) -> bool: return Formes.a_plat(point, autre.global_position) < 4.5)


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
			if not _du_sol(la):
				break
			if danger(la) < SORT_S or danger(la + sens * 0.6) < SORT_S:
				continue
			var trajet := pas * 0.5 + 0.02 * la.distance_to(but)
			if trajet < plus_court:
				plus_court = trajet
				choix = sens
			break
	return choix


# Vers son cap plus [param tourner], mais jamais vers le vide. Faux : pas la place.
func _dasher(tourner := 0.0) -> bool:
	for angle: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6, 2.0, -2.0, 2.4, -2.4, PI]:
		var cap: float = _joueur.cap + tourner + angle
		var sens := Vector3(sin(cap), 0.0, cos(cap))
		if [2.0, 4.0, DASH_M].all(func(loin: float) -> bool: return _du_sol(_joueur.global_position + sens * loin)):
			_joueur.cap = cap
			return _combat.lancer("dash")
	return false


# Une boule jaune arrive : le bouclier s'il est prêt, sinon un dash de côté. Rend vrai s'il
# lui faut d'abord revenir vers le milieu, pour avoir la place de dasher.
func _repondre_aux_boules() -> bool:
	for boule: Node3D in _p.attaques.boules():
		var ecart: float = boule.global_position.distance_to(_joueur.global_position + Vector3.UP)
		if not _vu(boule) or boule._plus_pres < ecart - 0.3 or _combat.bouclier_leve() or _rate(boule):
			continue
		if _combat.recharge_restante("blocage") == 0.0:
			if ecart < 6.0:
				_combat.lancer("blocage")
		elif ecart < 4.5:
			_dasher(PI / 2.0)
		elif ecart < 14.0 and _combat.recharge_restante("blocage") > (ecart - 4.0) / 12.0:
			return true
	return false


# --- Les portes et le grand circuit ---------------------------------------------------

func _un_pas_de_porte(circuit: Node3D, lecture_s: float) -> void:
	if _repondre_aux_boules() and _p.rang == 1:
		_esquiver_vers(_p.chemin.centre(_p.phase.etape))
		return
	if circuit.fige or not _vu(circuit, lecture_s):
		_esquiver_vers(_joueur.global_position)
		return
	if _cible_de != circuit or _cible.is_empty():
		_cible_de = circuit
		_cible = _choisir(circuit)
	_remplir(circuit)


# Parmi ce qui marche, ce qui lui fait faire le moins de chemin. Distrait, il lit mal.
func _choisir(circuit: Node3D) -> Array:
	var bons: Array = circuit.panneau.allumes() if "panneau" in circuit else _lire_l_assemblage(circuit)
	if "panneau" in circuit and _rate([circuit, _temps]):
		var tous: Array = range(1 << circuit.prises.size()).map(func(i: int) -> Array:
			return Logique.dessin(i, circuit.prises.size()).map(func(un: bool) -> int: return 1 if un else 0))
		return tous.pick_random()
	var choix: Array = bons[0]
	for bon: Array in bons:
		if _trajet(circuit, bon) < _trajet(circuit, choix):
			choix = bon
	return choix


# Il suit les fils : chaque porte lit ses deux voisines du dessous, et la petite porte à
# une entrée retourne le fil où elle est posée.
func _lire_l_assemblage(circuit: Node3D) -> Array:
	var bons := []
	for i in 16:
		var valeurs: Array = Logique.dessin(i, 4).map(func(un: bool) -> int: return 1 if un else 0)
		var dessous := valeurs
		var porte := 0
		for combien: int in [3, 2, 1]:
			var rangee := []
			for k in combien:
				var recues := [dessous[k], dessous[k + 1]]
				for cote in 2:
					if circuit.logique.fil_retourne == porte * 2 + cote:
						recues[cote] = 1 - recues[cote]
				rangee.append(1 if recues in circuit.panneaux[porte].allumes() else 0)
				porte += 1
			dessous = rangee
		if dessous[0] == 1:
			bons.append(valeurs)
	return bons


# En mètres, à peu près : d'un pylône à une entrée, autant de fois qu'il le faut.
func _trajet(circuit: Node3D, cible: Array) -> float:
	var total := 0.0
	var ici := _joueur.global_position
	var charge: int = _p.aimants[_joueur].charge
	var reste := _a_changer(circuit, cible)
	while not reste.is_empty():
		var prise := _prochaine(circuit, cible, reste, ici, charge)
		reste.erase(prise)
		var la: Vector3 = circuit.prises[prise].global_position
		if charge != cible[prise]:
			var pylone: Vector3 = circuit.pylone_de(cible[prise]).global_position
			total += Formes.a_plat(ici, pylone)
			ici = pylone
		total += Formes.a_plat(ici, la)
		ici = la
		charge = Formes.RIEN
	return total


func _a_changer(circuit: Node3D, cible: Array) -> Array:
	return range(cible.size()).filter(func(i: int) -> bool: return circuit.prises[i].valeur != cible[i])


# L'entrée par laquelle continuer : celle de la charge qu'il porte, sinon la plus courte.
func _prochaine(circuit: Node3D, cible: Array, reste: Array, ici: Vector3, charge: int) -> int:
	var choix: int = reste[0]
	var plus_court := INF
	for i: int in reste:
		var la: Vector3 = circuit.prises[i].global_position
		var trajet := Formes.a_plat(ici, la)
		if charge != cible[i]:
			var pylone: Vector3 = circuit.pylone_de(cible[i]).global_position
			trajet = Formes.a_plat(ici, pylone) + Formes.a_plat(pylone, la)
		if trajet < plus_court:
			plus_court = trajet
			choix = i
	return choix


func _remplir(circuit: Node3D) -> void:
	var reste := _a_changer(circuit, _cible)
	if reste.is_empty():  # il s'était trompé : il relit
		_cible = []
		return
	var charge: int = _p.aimants[_joueur].charge
	var i := _prochaine(circuit, _cible, reste, _joueur.global_position, charge)
	if charge == _cible[i]:
		_esquiver_vers(circuit.prises[i].global_position)
		return
	# Du bord intérieur du pylône : pas besoin d'aller jusqu'au pied.
	var pylone: Vector3 = circuit.pylone_de(_cible[i]).global_position
	_esquiver_vers(pylone.move_toward(circuit.prises[i].global_position, 1.0))


# --- Les passages -----------------------------------------------------------------------

func _attendre_le_passage() -> void:
	_regarder_les_dalles()
	var passage: Node3D = _p.phase.passage
	aller_vers(passage.en(0.0, passage.debut - 2.4), 0.4)


func _un_pas_de_passage(passage: Node3D, delta: float) -> void:
	_regarder_les_dalles()
	match (passage.get_script() as Script).resource_path.get_file().trim_suffix(".gd"):
		"obstacles":
			_passer_les_obstacles(passage)
		"memoire":
			_refaire_le_chemin(passage)
		"mur":
			_faire_casser_le_mur(passage)
		"balayage":
			_viser_les_trous(passage)
		"labyrinthe":
			_sortir_du_labyrinthe(passage, delta)
		"echiquier":
			_suivre_l_echiquier(passage)
		_:
			aller_vers(passage.en(0.0, passage.fin + 4.0))


func _passer_les_obstacles(passage: Node3D) -> void:
	aller_vers(passage.en(0.0, passage.fin + 4.0))
	var ici: float = passage.ou(_joueur.global_position).y
	var suivant := {}
	for obstacle: Dictionary in passage.obstacles:
		_vu(obstacle["noeud"])  # il les voit tous venir
		if obstacle["devant"] > ici - 0.4 and (suivant.is_empty() or obstacle["devant"] < suivant["devant"]):
			suivant = obstacle
	if suivant.is_empty() or not _vu(suivant["noeud"]) or _rate(suivant["noeud"]):
		return
	var ecart: float = suivant["devant"] - ici
	match suivant["sorte"]:
		"rouge":
			if ecart < 5.5:
				_combat.lancer("dash")
		"jaune":
			if ecart < 12.0 and not _combat.bouclier_leve():
				_combat.lancer("blocage")
		"saut":
			if ecart < 11.0:
				_sauter()


# Il retient ce qui s'allume, dans l'ordre. Tombé, il regarde encore.
func _regarder_les_dalles() -> void:
	if _p.phase == null or _p.rang != 1 or _p.phase.passage == null or not "temps" in _p.phase.passage:
		return
	var passage: Node3D = _p.phase.passage
	if passage.temps != passage.Temps.MONTRER:
		return
	if passage._montre < 0:
		_retenu.clear()
	for case: Vector2i in passage.dalles:
		if passage.dalles[case].lueur() >= 1.0 and not case in _retenu:
			_retenu.append(case)


func _refaire_le_chemin(passage: Node3D) -> void:
	var rang: int = passage.atteinte + 1
	if rang >= _retenu.size():
		aller_vers(passage.en(0.0, passage.fin + 4.0))
		return
	var case := _retenu[rang]
	if rang == 0 and passage.ou(_joueur.global_position).y < passage.debut + 0.3:
		# D'abord en face de la première, sur le bord solide.
		aller_vers(passage.en(passage.ou(passage.dalles[case].global_position).x, passage.debut + 0.6), 0.2)
		return
	# Un trou de mémoire : il part tout droit. Un geste, c'est quatre dalles.
	if _rate([passage, rang / 4, passage.dalles.values().filter(func(d: Node3D) -> bool: return d.tombee).size()]):
		case = passage.case_sous(passage.ou(_joueur.global_position)) + Vector2i(0, 1)
		if not passage.dalles.has(case):
			return
	aller_vers(passage.dalles[case].global_position, 0.3)


func _faire_casser_le_mur(passage: Node3D) -> void:
	if passage.murs.is_empty():
		aller_vers(passage.en(0.0, passage.fin + 4.0))
		return
	var mur: float = passage.murs[0]["devant"]
	if passage.fige():
		if not _vu(["plongeon", passage.cercle]) or _rate(["plongeon", passage.cercle]):
			return
		if Formes.a_plat(_joueur.global_position, passage.cercle) < passage.rayon() + 0.3:
			aller_vers(passage.en(passage.ou(_joueur.global_position).x, passage.ou(_joueur.global_position).y - 8.0))
			_combat.lancer("dash")
		else:
			tenir("avancer", false)
		return
	aller_vers(passage.en(0.0, mur - 1.6), 0.3)


# Il vise le trou là où il sera quand le mur arrivera, et n'avance que s'il a le temps.
func _viser_les_trous(passage: Node3D) -> void:
	var ici: Vector2 = passage.ou(_joueur.global_position)
	var mur := {}
	for autre: Dictionary in passage.murs:
		_vu(autre["noeud"])
		if autre["devant"] > ici.y - 0.3 and (mur.is_empty() or autre["devant"] < mur["devant"]):
			mur = autre
	if mur.is_empty() or not _vu(mur["noeud"]) or _rate(mur["noeud"]):
		aller_vers(passage.en(ici.x, passage.fin + 4.0))
		return
	var allure: float = _p.allure(_joueur)
	for devant: float in [1.0, 0.85, 0.6, 0.3, 0.0, -0.5]:
		var t := maxf((mur["devant"] - ici.y) / (passage._vitesse + devant * allure), 0.02)
		var trou := _ou_sera_le_trou(passage, mur, t)
		var cote := clampf((trou - ici.x) / t * 1.15, -allure, allure)
		if absf(trou - ici.x) < 0.25:
			cote = 0.0
		if Vector2(cote, devant * allure).length() <= allure * 1.02 or devant < 0.0:
			var pas := Vector2(cote, devant * allure)
			if pas.length() < 0.5:
				tenir("avancer", false)
			else:
				aller_vers(passage.en(ici.x + pas.x, ici.y + pas.y), 0.05)
			return


func _ou_sera_le_trou(passage: Node3D, mur: Dictionary, secondes: float) -> float:
	var limite: float = passage._demi - passage._demi_trou
	var la: float = mur["trou"] + mur["glisse"] * secondes
	if absf(la) > limite:
		la = signf(la) * (2.0 * limite - absf(la))
	return la


func _sortir_du_labyrinthe(passage: Node3D, _delta: float) -> void:
	var ici: Vector2 = passage.ou(_joueur.global_position)
	if not _vu(passage, LECTURE_LABYRINTHE_S):
		tenir("avancer", false)
		return
	if ici.y > passage.fin - 0.2:
		aller_vers(passage.en(ici.x if ici.y < passage.fin + 0.6 else 0.0, passage.fin + 4.0))
		return
	var case: Vector2i = passage.case_sous(ici)
	if case.x < 0:  # d'abord en face de l'entrée, sinon il longe le mur
		var devant_l_entree: float = passage.ou(passage.milieu(passage.entree)).x
		if absf(ici.x - devant_l_entree) > 0.7:
			aller_vers(passage.en(devant_l_entree, passage.debut - 1.2), 0.2)
		else:
			aller_vers(passage.milieu(passage.entree), 0.3)
		return
	var charge: int = _p.aimants[_joueur].charge
	if passage.plots.get(case, charge) != charge:  # d'abord la charge du pylône d'ici
		aller_vers(passage.milieu(case), 0.2)
		return
	var chemin: Array = passage.chemin(case, charge)
	# À chaque changement de charge, il peut hésiter.
	if _rate([passage, case, charge]) and not _vu([passage, case, charge], reaction + 0.8):
		tenir("avancer", false)
		return
	if chemin.size() < 2:
		aller_vers(passage.en(passage.ou(passage.milieu(passage.sortie)).x, passage.fin + 4.0))
		return
	# Un couloir après l'autre : il se recentre avant de tourner.
	var but: Vector3 = passage.milieu(chemin[1][0])
	var milieu: Vector3 = passage.milieu(case)
	var axe := (but - milieu).normalized()
	var ecart := _joueur.global_position - milieu
	ecart.y = 0.0
	var de_cote := ecart - axe * ecart.dot(axe)
	if de_cote.length() > 0.9:
		aller_vers(milieu, 0.2)
	else:
		aller_vers(but, 0.2)


func _suivre_l_echiquier(passage: Node3D) -> void:
	for i: int in passage._suivante:  # il les voit toutes paraître
		_vu([passage, i, passage.porte(i)])
	var rang: int = passage.atteinte + 1
	if rang >= passage.dalles.size():
		aller_vers(passage.en(0.0, passage.fin + 4.0))
		return
	var ici: Vector3 = passage.place(rang - 1) if rang > 0 else passage.en(passage.ou(passage.place(0)).x, passage.debut + 0.6)
	# La suivante n'est pas encore là, ou il ne l'a pas encore vue : il attend au milieu.
	if not passage.porte(rang) or not _vu([passage, rang, true]):
		if not passage.porte(rang):
			_vus.erase([passage, rang, true])
		if _joueur.is_on_floor():
			aller_vers(ici, 0.4)
		return
	var la: Vector3 = passage.place(rang)
	aller_vers(la, 0.3)
	if Formes.a_plat(ici, la) > passage._pas * 1.5 and not _rate([passage, "saut", rang]):
		# Une case manque : il saute du bord.
		if _joueur.is_on_floor() and Formes.a_plat(_joueur.global_position, ici) > passage._pas * 0.28 \
				and Formes.a_plat(_joueur.global_position, la) < Formes.a_plat(ici, la):
			_sauter()


# --- Les quatre morceaux ------------------------------------------------------------------

func _le_plus_pres(morceaux: Array) -> Node3D:
	var choix: Node3D = morceaux[0]
	for morceau: Node3D in morceaux:
		if morceau.global_position.distance_squared_to(_joueur.global_position) < choix.global_position.distance_squared_to(_joueur.global_position):
			choix = morceau
	return choix


func _un_pas_de_morceaux() -> void:
	var phase: Node3D = _p.phase
	match phase.temps:
		phase.Temps.CORDES:
			_sauter_les_cordes(phase)
		phase.Temps.CHASSE:
			_faire_se_percuter(phase)
		_:
			tenir("avancer", false)


# Dans combien de secondes chaque corde sera sur ce point (positif : à venir).
func _arrivees(phase: Node3D, point: Vector3) -> Array:
	var arrivees := []
	for corde: Dictionary in phase.cordes:
		var dans: float = maxf(corde["retard"], 0.0) + maxf(phase._reste, 0.0) \
			+ phase.devant_la_corde(corde, point) / float(phase._r["cordes"]["vitesse_ms"])
		if dans > -0.05:
			arrivees.append(dans)
	return arrivees


# Un saut passe deux cordes presque ensemble, ou il en faut deux bien séparés. Entre les
# deux, il change de place.
func _bonne_place(arrivees: Array) -> bool:
	if arrivees.size() < 2:
		return true
	var ecart := absf(arrivees[0] - arrivees[1])
	return ecart < 0.3 or ecart > 1.1


func _sauter_les_cordes(phase: Node3D) -> void:
	var ici := _joueur.global_position
	var arrivees := _arrivees(phase, ici)
	var plus_tot: float = arrivees.min() if not arrivees.is_empty() else INF
	if plus_tot > 0.7 or arrivees.is_empty():
		var but := ici
		if not _bonne_place(arrivees):
			for loin: float in [1.5, 3.0, 4.5, 6.0, 9.0]:
				for i in 12:
					var la := ici + Vector3.BACK.rotated(Vector3.UP, i * TAU / 12.0) * loin
					if but == ici and _du_sol(la) and _bonne_place(_arrivees(phase, la)):
						but = la
		_esquiver_vers(but)
	elif _joueur.is_on_floor() and danger(ici) > plus_tot + 0.3:
		tenir("avancer", false)
	var ensemble: float = arrivees.filter(func(dans: float) -> bool: return dans < plus_tot + 0.35).max() if not arrivees.is_empty() else INF
	if (plus_tot + ensemble) / 2.0 < 0.42 and not _rate([phase, "corde", phase.cordes.size(), arrivees.size()]):
		_sauter()


func _faire_se_percuter(phase: Node3D) -> void:
	var charge: int = _p.aimants[_joueur].charge
	var pretes: Array = phase.pretes()
	if pretes.is_empty():
		_vus.erase("pretes")
	elif _vu("pretes") and _loin_du_choc(pretes) < PRES_DU_CHOC_M and not _rate([phase, "dash", roundi(_temps)]):
		_dasher()
	_repondre_aux_boules()
	var fuyards: Array = phase.morceaux.filter(func(m: Node3D) -> bool: return m.charge == charge)
	var poursuivants: Array = phase.morceaux.filter(func(m: Node3D) -> bool: return m.charge != charge)
	if fuyards.is_empty():
		_esquiver_vers(_p.arene.global_position, poursuivants)
		return
	if not pretes.is_empty():  # trop loin pour frapper à temps : il s'approche
		_esquiver_vers((pretes[0].global_position + pretes[1].global_position) / 2.0, poursuivants)
		return
	var proche := _le_plus_pres(fuyards)
	if not is_instance_valid(_fuyard) or not _fuyard in fuyards or Formes.a_plat(_fuyard.global_position, _joueur.global_position) \
			> Formes.a_plat(proche.global_position, _joueur.global_position) + 4.0:
		_fuyard = proche
	_esquiver_vers(_fuyard.global_position, poursuivants)


# Le temps de frapper part dès le choc : le trajet compte.
func _loin_du_choc(pretes: Array) -> float:
	return Formes.a_plat((pretes[0].global_position + pretes[1].global_position) / 2.0, _joueur.global_position)


# --- Frapper ------------------------------------------------------------------------------

# Au contact, ce qui rend le plus par seconde d'abord, comme dans examen_degats.gd. À la
# fin, un sort lent n'aurait plus le temps de partir : des coups rapides.
func _un_pas_d_examen() -> void:
	var reste: float = _p.examen.restant
	_frapper_de_pres(_p.elementaire, (LENTS + RAPIDES).filter(func(sort: String) -> bool:
		var preparation: float = Catalogue.obtenir_capacite(sort).get("incantation_s", 0.0)
		return preparation == 0.0 or preparation + FIN_D_EXAMEN_S < reste))


func _frapper_de_pres(cible: Node3D, sorts: Array) -> void:
	var ciblage := _joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != cible or not _combat.get_node("CoupAutomatique").engagee:
		ciblage.attaquer(cible)
	if cible.distance_bord(_joueur.global_position) > 1.8:
		if not _combat.incante():
			aller_vers(cible.global_position)
		return
	tenir("avancer", false)
	var vers: Vector3 = cible.global_position - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	if _combat.en_action():
		return
	for sort: String in sorts:
		if _combat.lancer(sort):
			return
