extends RefCounted
## =============================================================================
## garm.gd — Garm étranglé avec sa chaîne, à l'arbalète, au clavier et à la souris
## =============================================================================
## Pour 08_le_chien_de_la_porte.gd, étape « garm ». Mains de 16_les_cinq_prisonniers/mains.gd.
##   var duel := Garm.new(mains, etape)
##   duel.jouer(delta)     à chaque image ; faux : il ne sait plus quoi faire (« echec »)
## L'idée est celle du pilote du test (scripts/mondes/garm/pilote_garm.gd, façon « tours ») : courir
## autour d'un fût, face à sa course (à reculons ou de côté, le chien le rattrape), dans le sens qui
## enroule la chaîne ; étranglé six secondes, tout ce qu'il reçoit passe : là seulement, il tire.
## Le reste du temps, 4 % passent : il ne gaspille ni ses sorts ni ses pas.
##   - une zone au sol (bond, charge, griffe, givre, fût qui tombe) : il en sort par le plus court ;
##   - la morsure : le bouclier juste avant qu'elle se ferme (la gueule met 0,3 s) ;
##   - la chaîne qui fauche : il saute ; un bloc : il s'en va.
## Une potion quand Garm s'étrangle, ou quand il est loin. Rien n'est écrit dans le jeu.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Chemin := preload("res://outils/pilote_combats/chemin.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "lancer_poignards"]
const REACTION := 0.3
const MARGE_M := 0.9
const TOUR_M := 4.5            # du bord du fût
const ATTEND_A_M := 17.0       # plus loin, il laisse le chien revenir
const DE_JUSTESSE := 0.8
const BORD_M := 40.0           # au-delà, les marches
const COURSE := 9.5
const PARE_AVANT_S := 0.12     # le bouclier se lève à ce moment avant que la gueule parte
const TIRE_A_M := 10.0         # du bord de ce qu'il peut toucher

var echec := ""
var etranglements := 0
var gestes := {}

var _mains: Mains
var _vivres
var _chemin := Chemin.new()
var _etape: Dictionary
var _joueur: CharacterBody3D
var _combat: Node
var _cour: Node3D
var _garm: Node3D
var _temps := 0.0
var _etat := -1
var _vu_a := 0.0
var _pierre := -1
var _sens := 1.0
var _sortie := Vector3.INF
var _sortie_a := -10.0
var _ecart_avant := 0.0
var _saut_a := -10.0
var _clic_a := -10.0
var _ligne_a := -100.0
var _sans_arche := 0.0


func _init(mains: Mains, etape: Dictionary) -> void:
	_mains = mains
	_etape = etape
	_vivres = Vivres.new(mains, mains.joueur().get_tree(), mains.joueur())
	_vivres.noter = mains.noter
	_chemin.noter = mains.noter


func bues() -> int:
	return _vivres.bues


func a_terre() -> bool:
	return is_instance_valid(_garm) and _garm.fait_quoi == _garm.Garm.TOMBE


func vie_de_garm() -> int:
	return _garm.vie_restante() if is_instance_valid(_garm) else 100


func jouer(delta: float) -> bool:
	_temps += delta
	_joueur = _mains.joueur()
	_combat = _joueur.get_node("CombatJoueur")
	_mains.tic(delta)
	var passage: Node = PassageMonde.de(_joueur)
	if passage == null or not passage.ailleurs() or passage.monde == null or passage.monde.get("combat") == null:
		return _aller_a_l_arche()
	_cour = passage.monde
	_garm = _cour.combat.garm
	if not is_instance_valid(_garm):
		echec = "Garm n'est pas dans sa cour"
		return false
	_combattre()
	return true


# --- L'arche des ruines --------------------------------------------------------------------

func _aller_a_l_arche() -> bool:
	if _vivres.image(false) or _vivres.manger_si_il_faut(false, 0.9):
		_mains.arreter()
		return true
	var arche := _mains.du_script_d_etape("_arche") as Node3D
	var la: Array = _etape.get("lieu", [])
	var but: Vector3 = arche.global_position if arche != null else Vector3(float(la[0]), 0.0, float(la[2])) if la.size() == 3 else _joueur.global_position
	var ici := _joueur.global_position
	if arche == null and _plat(but - ici).length() < 6.0:
		_mains.arreter()
		_sans_arche += 1.0 / 60.0
		if _sans_arche > 30.0:
			echec = "pas d'arche ouverte aux ruines"
			return false
		return true
	# De loin par les chemins ; tout près, droit au milieu de l'arche.
	_courir_vers(_chemin.pas(_joueur, but) if _plat(but - ici).length() > 8.0 else but)
	return true


# --- Le combat -----------------------------------------------------------------------------

func _combattre() -> void:
	var lui := _garm
	var E: Dictionary = lui.Garm
	if lui.fait_quoi == E.TOMBE:
		_mains.arreter()
		return
	if lui.fait_quoi != _etat:
		if lui.fait_quoi == E.ETRANGLE:
			etranglements += 1
			_noter("étranglé (%d), Garm à %d %%, héros à %d %%" % [etranglements, lui.vie_restante(), roundi(_vie() * 100.0)])
		_etat = lui.fait_quoi
		if _etat != E.BOND:  # le bond suit son annonce : il l'a déjà vu
			_vu_a = _temps
			_sortie = Vector3.INF
		_ecart_avant = 0.0
	if _temps - _ligne_a > 10.0:
		_ligne_a = _temps
		_noter("%s à %.0f m, Garm à %d %%, héros à %d %%, chaîne libre %.0f m, %d fûts debout" % [E.keys()[_etat].to_lower(), _loin(),
			lui.vie_restante(), roundi(_vie() * 100.0), lui.ficelle.libre(), lui.debout()])
	if lui.fait_quoi == E.DORT:
		_courir_vers(lui.global_position)
		return
	var ouvert: bool = lui.part_qui_passe() >= 1.0
	# Au sac : une demi-seconde, seulement quand rien n'arrive.
	if _vivres.image(true):
		if not ouvert:
			_tourner(false)
		else:
			_mains.arreter()
		return
	if _parer(E):
		return
	if _temps - _vu_a >= REACTION and _sortir_de_la_zone():
		return
	if _sortir_de_la_glace():
		return
	if lui.fait_quoi == E.FAUCHE:
		_sauter_la_chaine()
	var tranquille: bool = ouvert and float(lui._reste) > 3.0 or lui.fait_quoi in [E.COURT, E.SOUFFLE, E.ARRACHE] and _loin() > 15.0
	if tranquille and _vivres.boire_si_il_faut(0.6 if ouvert else 0.45):
		return
	if ouvert:
		_tirer(float(lui._reste))
	else:
		_tourner(true)


# La gueule se ferme 0,3 s après être partie : le bouclier levé juste avant. Vrai s'il ne fait que ça.
func _parer(E: Dictionary) -> bool:
	var lui := _garm
	var reste := float(lui._reste)
	var part: bool = lui.fait_quoi == E.GRONDE and reste <= float(lui.regles["morsure"]["mord_s"]) + PARE_AVANT_S or lui.fait_quoi == E.MORD
	if not part:
		return false
	if not _combat.bouclier_leve() and _mains.lancer("blocage"):
		_compter("blocage")
	_mains.tourner_vers(lui.global_position)
	_mains.arreter()
	return true


# --- Tourner autour des fûts ------------------------------------------------------------------

func _tourner(avec_arret: bool) -> void:
	var lui := _garm
	var E: Dictionary = lui.Garm
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	if lui.fait_quoi == E.SECOUE:
		_courir_vers(_autour_des_pierres(lui.global_position))  # à sa portée, il lâche la pierre
		return
	var ficelle: RefCounted = lui.ficelle
	if avec_arret and not ficelle.contacts.is_empty() and _loin() > _attend_a():
		_mains.arreter()  # semé de trop loin, il repartirait à l'envers
		_mains.tourner_vers(lui.global_position)
		return
	if not ficelle.contacts.is_empty():
		_pierre = ficelle.derniere()
		_sens = ficelle.contacts.back().sens
	elif not ficelle.pierres.has(_pierre):
		_pierre = -1
		for i: int in ficelle.pierres:
			if _pierre < 0 or ici.distance_to(ficelle.pierres[i]) < ici.distance_to(ficelle.pierres[_pierre]):
				_pierre = i
		# Du côté où sa course va déjà.
		if _pierre >= 0:
			var vers: Vector2 = ficelle.pierres[_pierre] - ici
			var cap: Vector3 = _joueur.devant()
			_sens = -1.0 if vers.cross(Vector2(cap.x, cap.z)) >= 0.0 else 1.0
	if _pierre < 0:
		_courir_vers(_au_large())
		return
	var tour := float(lui.regles["pierre_m"]) + TOUR_M
	var centre: Vector2 = ficelle.pierres[_pierre]
	var ecart := ici - centre
	var loin := ecart.length()
	var devant := ecart.normalized().rotated(_sens * (0.7 if loin < tour + 2.0 else acos(clampf(tour / loin, 0.0, 1.0)))) * tour
	var la := Vector3(centre.x + devant.x, _joueur.global_position.y, centre.y + devant.y)
	# Son pas suivant le mettrait dans la zone : il s'arrête au bord.
	if _dans_la_zone(_joueur.global_position + _plat(la - _joueur.global_position).normalized() * 1.6, 0.4):
		_mains.arreter()
		_mains.tourner_vers(la)
		return
	_courir_vers(la)


func _attend_a() -> float:
	return minf(ATTEND_A_M, float(_garm.regles["phases"][_garm._phase].get("se_deroule_a_m", INF)) - DE_JUSTESSE)


# Plus un fût debout : loin de lui, sans tomber de la plateforme.
func _au_large() -> Vector3:
	var ici := _joueur.global_position
	var fuite := _plat(ici - _garm.global_position).normalized()
	var du_milieu := _plat(ici - _cour.global_position)
	if du_milieu.length() > BORD_M - 10.0:
		var long := Vector3(-du_milieu.z, 0.0, du_milieu.x).normalized()
		fuite = (long * (1.0 if long.dot(fuite) >= 0.0 else -1.0) - du_milieu.normalized() * 0.4).normalized()
	return ici + fuite * 4.0


# --- Sortir des zones ----------------------------------------------------------------------------

## La règle de garm.gd (_est_dans_la_zone), pour un point ; [param marge] l'élargit.
func _dans_la_zone(point: Vector3, marge := 0.0) -> bool:
	var lui := _garm
	var E: Dictionary = lui.Garm
	var coup: Dictionary = lui.coup
	if coup.is_empty() or not lui.fait_quoi in [E.RAMASSE, E.BOND, E.CHUTE, E.GRIFFE]:
		return false
	var sens: Vector3 = lui._sens
	var vers := _plat(point - lui._pied)
	if coup["forme"] == "cone":
		var loin := vers.length()
		return loin <= float(coup["portee_m"]) + 0.3 + marge \
			and (loin < 0.8 + marge or deg_to_rad(maxf(rad_to_deg(sens.angle_to(vers)) - float(coup["demi_angle_deg"]) - 4.0, 0.0)) * loin <= marge)
	var long := vers.dot(sens)
	return long >= -0.5 - marge and long <= float(coup["portee_m"]) + 0.5 + marge \
		and absf(vers.dot(sens.cross(Vector3.UP))) <= float(coup["largeur_m"]) / 2.0 + marge


func _sortir_de_la_zone() -> bool:
	var ici := _joueur.global_position
	if not _dans_la_zone(ici, 0.3):
		return false
	if _sortie == Vector3.INF or _temps - _sortie_a > 0.25:
		if _sortie == Vector3.INF:
			_compter("esquive")
		_sortie = _plus_courte_sortie()
		_sortie_a = _temps
	var vers := _plat(_sortie - ici)
	_mains.tourner_vers(_sortie)
	_mains.courir(vers)
	var reste := float(_garm._reste)
	if vers.length() > 1.5 and vers.length() / COURSE > reste - 0.1 and vers.angle_to(_plat(_joueur.devant())) < 0.4 and _mains.lancer("dash"):
		_compter("dash")
	return true


func _plus_courte_sortie() -> Vector3:
	var ici := _joueur.global_position
	var choisie := ici + _plat(ici - _garm.global_position).normalized() * 8.0
	var moindre := INF
	for i in 24:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 24.0)
		for pas in range(1, 37):
			var la := ici + sens * (pas * 0.5)
			if _mal_place(la):
				break
			if _dans_la_zone(la, MARGE_M):
				continue
			# Le même côté que sa course coûte moins : il n'a pas à se retourner.
			var cout := pas * 0.5 + 0.8 * sens.angle_to(_plat(_joueur.devant()))
			if cout < moindre:
				moindre = cout
				choisie = la
			break
	return choisie


func _mal_place(point: Vector3) -> bool:
	return _plat(point - _cour.global_position).length() > BORD_M \
		or _garm.ficelle.pierres.values().any(func(centre: Vector2) -> bool: return centre.distance_to(Vector2(point.x, point.z)) < _garm.ficelle.rayon + 0.9)


# Un bloc tombe là où il est : il s'en va, dans le sens de sa course s'il le peut.
func _sortir_de_la_glace() -> bool:
	var ici := _joueur.global_position
	for bloc: Node3D in _joueur.get_tree().get_nodes_in_group("blocs_de_garm"):
		var ecart := _plat(ici - bloc.global_position)
		var rayon := float(bloc.rayon()) + 0.6
		if float(bloc._temps) < REACTION or ecart.length() > rayon:
			continue
		var choisie := ecart.normalized() if ecart.length() > 0.3 else _plat(_joueur.devant())
		var moindre := INF
		for i in 16:
			var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)
			var long := -ecart.dot(sens) + sqrt(maxf(ecart.dot(sens) ** 2 - ecart.length_squared() + rayon * rayon, 0.0))
			if _mal_place(ici + sens * (long + 0.5)) or _dans_la_zone(ici + sens * (long + 0.5), 0.5):
				continue
			var cout := long + 0.6 * sens.angle_to(_plat(_joueur.devant()))
			if cout < moindre:
				moindre = cout
				choisie = sens
		_courir_vers(ici + choisie * 4.0)
		return true
	return false


func _sauter_la_chaine() -> void:
	var ecart: float = absf(_garm._angle_du_heros())
	var vite := (_ecart_avant - ecart) * 60.0
	_ecart_avant = ecart
	if vite > 0.0 and ecart / vite < 0.28 and _joueur.is_on_floor() and _temps - _saut_a > 0.5:
		_saut_a = _temps
		_compter("saut")
		_mains.sauter()


# --- Tirer -------------------------------------------------------------------------------------

func _tirer(reste: float) -> void:
	var lui := _garm
	var loin: float = lui.distance_bord(_joueur.global_position)
	var vue := _place_en_vue()
	if vue != Vector3.INF:
		_courir_vers(vue)  # un fût entre eux : aucun tir ne part
	elif loin > TIRE_A_M:
		_courir_vers(_autour_des_pierres(lui.global_position))
	else:
		_mains.arreter()
		_mains.tourner_vers(lui.global_position)
	if _mains.cible_actuelle() != lui:
		if _temps - _clic_a > 0.3:
			_clic_a = _temps
			_mains.designer(lui)
		return
	if _combat.incante() or _combat.en_action() or _combat.bouclier_leve():
		return
	if reste > 1.9 and not _mains.en_mouvement() and _mains.lancer("boule_de_feu"):
		return
	for sort: String in TIRS:
		if _mains.lancer(sort):
			return


# La place la plus proche d'où aucun fût ne le cache ; INF : il le voit d'ici.
func _place_en_vue() -> Vector3:
	var ici := _joueur.global_position
	if _le_voit(ici):
		return Vector3.INF
	for pas in range(1, 13):
		for i in 24:
			var la := ici + Vector3.BACK.rotated(Vector3.UP, i * TAU / 24.0) * pas
			if not _mal_place(la) and _le_voit(la):
				return la + (la - ici).normalized() * 0.5
	return Vector3.INF


func _le_voit(point: Vector3) -> bool:
	var ici := Vector2(point.x, point.z)
	var la := Vector2(_garm.global_position.x, _garm.global_position.z)
	return _garm.ficelle.pierres.values().all(func(centre: Vector2) -> bool:
		return Geometry2D.get_closest_point_to_segment(centre, ici, la).distance_to(centre) > _garm.ficelle.rayon + 0.5)


# Un fût entre lui et ce point : il passe par son bord, du côté le plus court.
func _autour_des_pierres(point: Vector3) -> Vector3:
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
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


# --- Outils --------------------------------------------------------------------------------------

func _courir_vers(point: Vector3) -> void:
	var vers := _plat(point - _joueur.global_position)
	if vers.length() < 0.2:
		return
	_mains.tourner_vers(point)
	_mains.courir(vers)


func _loin() -> float:
	return _plat(_garm.global_position - _joueur.global_position).length()


func _vie() -> float:
	var stats: Node = _joueur.get_node("StatsVitales")
	return float(stats.pv_courants) / maxf(stats.pv_max, 1.0)


func _compter(quoi: String) -> void:
	gestes[quoi] = int(gestes.get(quoi, 0)) + 1


func _noter(texte: String) -> void:
	_mains.noter("q8 : " + texte)


static func _plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
