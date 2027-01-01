extends RefCounted
## =============================================================================
## terre.gd — La plateforme de la terre (le Ver géant), au clavier et à la souris (quête 16)
## =============================================================================
## Inspiré du pilote du test (scripts/boss_final/terre/pilote_ver.gd), qui reste aux tests.
## Il lit ce qu'un joueur voit : le grondement, le sol qui se creuse ou se fend, les pierres,
## la griffe ; il n'écrit rien. Il tourne à la souris (bouton droit tenu), court en huit
## directions, les sorts partent de leur touche, la cible se prend d'un clic droit bref,
## l'autel avec F (mains.gd).
##   var terre := Terre.new(mains, plateforme)
##   terre.jouer(delta)    à chaque image physique (mains.tic() est fait par le duel)
##
## Il prend ce que le héros a en main : de près à l'épée, de loin à l'arbalète.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const PhaseSol := preload("res://scripts/boss_final/terre/phase_sol.gd")
const OndeDuCoeur := preload("res://scripts/boss_final/terre/onde_du_coeur.gd")
const GriffeDuMur := preload("res://scripts/boss_final/terre/griffe_du_mur.gd")
const E := PhaseSol.Etape
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
const REACTION := 0.25
## Un appui de saut ne compte qu'à l'image suivante : la touche reste enfoncée.
const APPUI_S := 0.04
const COTE_HAUT_M := 2.3     # jusqu'où il monte quand le Ver penche
const SAUT_AVANT_S := 0.3    # il saute, ou dashe, si peu avant que la ruade passe
const DASH_AVANT_S := 0.12
const DROIT_S := 0.6        # et se remet d'abord dans l'axe du dos : le dash part devant lui
const DASH_COURT_M := 5.7   # un dash sur son dos, au bord extérieur de la courbe…
const DASH_LONG_M := 6.7    # … et au bord intérieur
const RACINES_M := 1.7      # leur portée, et un peu de marge
const PAS_DE_COTE_M := 2.0  # pour s'écarter d'un petit ver
const DE_COTE_RAD := 0.6
const DERRIERE_M := 4.0    # derrière la colonne où il attire la ligne
const DANS_L_AXE_M := 1.3  # la ligne passera à moins que ça de son pied
const GESTE_S := 0.95         # une attaque peut retarder un dash de 0,8 s
const PAS_S := 0.1          # il regarde devant lui par dixièmes de seconde
## Entre deux de ces pas, la pierre et lui se rapprochent de 1,8 m : à 0,25 m, elle le
## frôlait et l'a touché une fois.
const MARGE_PIERRE_M := 0.5
const DETOUR_M := 2.2       # au-delà, il aime mieux attendre
const TOURNE_RAD_S := 2.2   # la vue, pas plus vite qu'une main
const SORTS := ["fleche_explosive", "tir_en_eventail", "foudre", "boule_de_feu", "lancer_poignards"]
const ARME_SEULE := 30.0    # dégâts par seconde du coup automatique, à peu près
const PREVOIT := 5          # attaques d'avance, pour choisir la première

## Comment il monte dans le ventre.
enum Montee {DEVANT, BIENTOT_ARRET, ARRET, RECUL, DETOUR}

## Ne frappe jamais avec l'arme : seulement ses sorts, de loin.
var sorts_seuls := false
## Sur le dos : brûle-t-il les racines, tue-t-il les petits vers ?
var frapper := true
var tuer := true
## Sur le dos : le temps qu'il met à répondre à une ruade, et la part qu'il rate.
var reaction := REACTION
var rate := 0.0
var hasard := RandomNumberGenerator.new()
## Secondes où il a dû attendre un anneau du dos.
var attente := 0.0

var _mains: Mains
var _heros: CharacterBody3D
var _clic_a := -10.0
var _autel_note := false
var _combat: Node
var _p: Node3D               # plateforme_terre.gd
var _temps := 0.0
var _appui := 0.0            # quand la touche de saut a été enfoncée
var _vises := {}             # cible -> quand il a frappé vers elle
var _f_enfoncee := false
var _reste_la := false
var _piege := Vector3.INF    # la colonne où il attire la ligne
var _erreurs := {}           # geste -> s'y trompe-t-il
var _ruades_vues := 0
var _se_trompe := false
var _dresse_vu := 0          # le petit ver dressé qu'il regarde
var _rate_les_crocs := false


func _init(mains: Mains, plateforme: Node3D) -> void:
	_mains = mains
	_heros = mains.joueur()
	_combat = _heros.get_node("CombatJoueur")
	_p = plateforme
	_mains.noter("plateforme de la terre : le Ver géant")


func tout_relacher() -> void:
	for touche: String in TOUCHES:
		_mains.tenir(touche, false)


func jouer(delta: float) -> void:
	passer(delta)
	decider()
	_tourner_la_vue(delta)


## Le temps passe, sans rien décider.
func passer(delta: float) -> void:
	_temps += delta
	if _temps - _appui > APPUI_S:
		_mains.tenir("sauter", false)


func decider() -> void:
	if not _combat.est_vivant() or _p._change:
		tout_relacher()
	elif not _p.ver.est_vivant():
		_toucher_l_autel()
	elif _p.rang == 0:
		jouer_le_sol()
	elif _p.rang == 1 and _p.examen.ouvert():
		approcher_et_attaquer(_p.ver)
	elif _p.rang == 1:
		jouer_le_dos()
	elif _p.phase.pente.dans_la_salle(_heros.global_position):
		jouer_le_coeur()
	else:
		monter()


# --- Les touches ------------------------------------------------------------------------

# Le cap se tourne à la souris vers ce point (le dash part droit devant) ; les touches de
# marche y vont déjà, en huit directions, pendant qu'il tourne.
func courir_vers(point: Vector3) -> void:
	var vers := point - _heros.global_position
	_mains.tourner_vers_cap(atan2(vers.x, vers.z))
	_mains.courir(vers)


func s_arreter() -> void:
	_mains.arreter()


func sauter() -> void:
	if _heros.is_on_floor() and not _mains.tenue("sauter"):
		_mains.tenir("sauter", true)
		_appui = _temps


# À l'arrêt, la vue reste derrière le cap : rien ne l'écrit.
func _tourner_la_vue(_delta: float) -> void:
	pass


# --- Frapper ------------------------------------------------------------------------------

## À quelle distance il se tient pour frapper.
func portee() -> float:
	if sorts_seuls:
		return 9.0
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	return 9.0 if Catalogue.capacite_selon_arme("coup_puissant", arme).get("effet", "") == "projectile" else 2.0


func approcher_et_attaquer(cible: Node3D) -> void:
	if cible.distance_bord(_heros.global_position) > portee():
		courir_vers(cible.global_position)
	else:
		_se_tourner_vers(cible)
	attaquer(cible)


func _se_tourner_vers(cible: Node3D) -> void:
	s_arreter()
	var vers := cible.global_position - _heros.global_position
	_mains.tourner_vers_cap(atan2(vers.x, vers.z))


## La meilleure attaque pour le temps qu'il a. [param libre] : secondes avant son
## prochain geste.
func attaquer(cible: Node3D, libre := 10.0) -> void:
	var ciblage := _heros.get_node("Ciblage")
	if (ciblage.cible_actuelle() != cible or not sorts_seuls and not _combat.get_node("CoupAutomatique").engagee) \
			and _temps - _clic_a > 0.4:
		_clic_a = _temps
		_mains.designer(cible)  # le clic droit bref : désigné, et l'arme y va
	if _combat.en_action() or _combat.incante():
		return
	# L'examen : les deux gros tirs d'abord. Gardés pour la fin du plan, ils partaient à la dernière
	# seconde et n'arrivaient pas à temps : 94 % (048166).
	if _p.examen.ouvert() and not sorts_seuls:
		for id: String in ["fleche_explosive", "tir_en_eventail"]:
			if _mains.a_sort(id) and _combat.recharge_restante(id) <= 0.0:
				_mains.lancer(id)
				return
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	var recharges := {}
	var fiches := {}
	for id: String in (([] if sorts_seuls else ["coup_puissant"]) + SORTS).filter(_mains.a_sort):
		recharges[id] = _combat.recharge_restante(id)
		fiches[id] = Catalogue.capacite_selon_arme(id, arme)
	var fin: float = _p.examen.restant if _p.examen.ouvert() else 10.0
	var choix: String = _meilleure_suite(cible.distance_bord(_heros.global_position), libre, fin, fiches, recharges, 0)[1]
	if choix != "" and recharges[choix] <= 0.0:
		_mains.lancer(choix)


# [dégâts, première attaque] du meilleur enchaînement : les gestes finis avant
# [param libre], les coups portés avant [param fin].
func _meilleure_suite(loin: float, libre: float, fin: float, fiches: Dictionary, recharges: Dictionary, rang: int) -> Array:
	var meilleure := [0.0, ""]
	if rang >= PREVOIT or minf(libre, fin) <= 0.0:
		return meilleure
	for id: String in recharges:
		var fiche: Dictionary = fiches[id]
		if loin > float(fiche["portee"]) - 0.1 or recharges[id] > 1.0:
			continue
		var part: float = recharges[id] + float(fiche.get("incantation_s", 0.0))
		var passe: float = part + float(fiche["duree_action"])
		var vol: float = loin / float(fiche["vitesse_projectile"]) if fiche.has("vitesse_projectile") else 0.0
		if passe > libre or part + float(fiche["delai_impact"]) + vol > fin - 0.1:
			continue
		var apres := {}
		for autre: String in recharges:
			apres[autre] = maxf(recharges[autre] - passe, 0.0)
		apres[id] = maxf(float(fiche["delai_recharge"]) - float(fiche["duree_action"]), 0.0)
		# Pendant qu'il incante, son arme ne frappe pas toute seule.
		var total: float = float(fiche["degats"]) \
			- ARME_SEULE * float(fiche.get("incantation_s", 0.0)) \
			+ _meilleure_suite(loin, libre - passe, fin - passe, fiches, apres, rang + 1)[0]
		if total > meilleure[0]:
			meilleure = [total, id]
	return meilleure


# Sans s'arrêter : l'arme quand elle atteint, les poignards avant.
func _frapper_en_courant(cible: Node3D) -> void:
	if _combat.en_action():
		return
	var ciblage := _heros.get_node("Ciblage")
	if (ciblage.cible_actuelle() != cible or not _combat.get_node("CoupAutomatique").engagee) and _temps - _clic_a > 0.4:
		_clic_a = _temps
		_mains.designer(cible)
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	# Une racine a un seul point de vie : la Flèche explosive et l'Éventail restent pour l'examen, huit
	# secondes où il manquait un tir à chaque fois, jusqu'à la fin du chrono (047758, 047760).
	for id: String in ([] if sorts_seuls else ["coup_puissant"]) + ["lancer_poignards"]:
		if cible.distance_bord(_heros.global_position) < Catalogue.capacite_selon_arme(id, arme)["portee"] - 0.1 \
				and _combat.recharge_restante(id) <= 0.0 and _mains.lancer(id):
			_vises[cible.get_instance_id()] = _temps
			return


func _deja_vise(cible: Node3D) -> bool:
	return _temps - _vises.get(cible.get_instance_id(), -INF) < 1.4


# --- Sous nos pieds -------------------------------------------------------------------------

## Courir près d'une colonne, faire du bruit, guider la ligne dessus, puis se figer.
func jouer_le_sol() -> void:
	var sol: Node3D = _p.phase
	var ici := _heros.global_position
	match sol.etape:
		E.GRONDE, E.REPOS, E.ENTREE:
			if sol._attaque == "queue" and sol._temps > 1.7 and sol.etape == E.GRONDE and not _rate("queue %d" % sol._tour):
				_mains.lancer("blocage")
			_rejoindre_la_colonne()
		E.ECOUTE:
			_piege = _choisir_le_piege(sol._sous_terre)
			if _combat.recharge_restante("dash") <= 2.0:
				_guider(sol._sous_terre)
			else:
				s_arreter()
				attaquer(_p.ver)
		E.TRAQUE:
			if sol._fige:
				_sortir_du_creux(sol)
			else:
				_guider(sol.sillon.tete, sol.sillon.cap)
		E.ASSOMME:
			var noeud: Node3D = null
			for n in _heros.get_tree().get_nodes_in_group("ennemis"):
				if n != _p.ver and _p.is_ancestor_of(n) and n.est_vivant() and not _deja_vise(n) \
						and (noeud == null or n.global_position.distance_to(ici) < noeud.global_position.distance_to(ici)):
					noeud = n
			if noeud == null:
				s_arreter()
				return
			if noeud.distance_bord(ici) > 2.0:
				courir_vers(noeud.global_position)
			else:
				_se_tourner_vers(noeud)
			_frapper_en_courant(noeud)  # un seul coup les brûle : le plus rapide
		E.EXAMEN:
			approcher_et_attaquer(_p.ver)


# La ligne vient vers lui : il passe derrière une colonne. Dès qu'elle va droit dessus, il
# se fige, et elle garde son cap. [param cap] : INF tant qu'elle n'est pas partie.
func _guider(tete: Vector3, cap := INF) -> void:
	var vers := _piege - tete
	vers.y = 0.0
	if cap != INF and not _rate("cap %d" % _p.phase._tour):
		var ecart := angle_difference(atan2(vers.x, vers.z), cap)
		var ma_place := Geometry3D.get_closest_point_to_segment(_heros.global_position, tete, _piege)
		if absf(ecart) < PI / 3.0 and absf(sin(ecart)) * vers.length() < DANS_L_AXE_M \
				and ma_place.distance_to(_heros.global_position) > 3.6:  # pas entre les deux
			s_arreter()
			return
	var but := _piege + vers.normalized() * DERRIERE_M
	var ici := _heros.global_position
	# La colonne est sur son chemin : il en fait le tour.
	var pres := Geometry3D.get_closest_point_to_segment(_piege, ici, but)
	if pres.distance_to(_piege) < 2.0 and ici.distance_to(but) > 1.0:
		var cote := (pres - _piege if pres.distance_to(_piege) > 0.1 else vers.cross(Vector3.UP)).normalized()
		but = _piege + cote * 3.0
	courir_en_evitant(but)


# La colonne la plus vite rejointe, sans passer trop près de lui.
func _choisir_le_piege(tete: Vector3) -> Vector3:
	var meilleure := _colonne_proche()
	var moindre := INF
	for colonne in _p.phase.colonnes:
		if not colonne["debout"]:
			continue
		var place: Vector3 = _p.phase.to_global(colonne["place"])
		var but := place + (place - tete).normalized() * DERRIERE_M
		var chemin := Geometry3D.get_closest_point_to_segment(tete, _heros.global_position, but)
		var cout := but.distance_to(_heros.global_position) + (30.0 if chemin.distance_to(tete) < 3.8 else 0.0)
		if cout < moindre:
			moindre = cout
			meilleure = place
	return meilleure


# Le sable s'ouvre sous lui : un dash, du côté le plus dégagé.
func _sortir_du_creux(sol: Node3D) -> void:
	if sol._depuis_fige < reaction or _rate("creux %d" % sol._tour):
		s_arreter()
		return
	var ici := _heros.global_position
	var travers := Vector3(cos(sol.sillon.cap), 0.0, -sin(sol.sillon.cap))
	var vers_le_milieu: Vector3 = sol.global_position - ici
	if travers.dot(vers_le_milieu) < 0.0:
		travers = -travers
	if ici.distance_to(_colonne_proche()) < 3.0 and travers.dot(_colonne_proche() - ici) > 0.0:
		travers = -travers
	courir_vers(ici + travers * 5.0)
	_mains.lancer("dash")


# Se trompe-t-il cette fois ? Tiré au sort une seule fois par geste.
func _rate(geste: String) -> bool:
	if not _erreurs.has(geste):
		_erreurs[geste] = hasard.randf() < rate
	return _erreurs[geste]


func _colonne_proche() -> Vector3:
	var meilleure := Vector3.INF
	for colonne in _p.phase.colonnes:
		var place: Vector3 = _p.phase.to_global(colonne["place"])
		if colonne["debout"] and place.distance_to(_heros.global_position) < meilleure.distance_to(_heros.global_position):
			meilleure = place
	return meilleure


# Tourner autour, à 3 m, sans marcher dans un trou ni dans le sable.
func _rejoindre_la_colonne() -> void:
	var centre := _colonne_proche()
	var ecart := _heros.global_position - centre
	ecart.y = 0.0
	courir_en_evitant(centre + ecart.normalized().rotated(Vector3.UP, 0.5) * 3.0)


## Vers [param but], par la direction la plus proche qui ne traverse ni trou ni sable.
func courir_en_evitant(but: Vector3) -> void:
	var ici := _heros.global_position
	var vers := but - ici
	vers.y = 0.0
	vers = vers.normalized()
	for i in 17:
		var essai := vers.rotated(Vector3.UP, ceilf(i / 2.0) * (1.0 if i % 2 == 0 else -1.0) * TAU / 16.0)
		if [1.0, 2.0, 3.0].all(func(pas: float) -> bool: return _danger_en(ici + essai * pas).is_empty()):
			courir_vers(ici + essai * 3.0)
			return
	# Dedans : au plus court.
	var danger := _danger_en(ici)
	var loin: Vector3 = ici - danger.get("centre", ici - vers)
	loin.y = 0.0
	courir_vers(ici + (loin.normalized() if loin.length() > 0.1 else vers) * 3.0)


# Le trou ou le sable à cet endroit, ou {}. Le sable compte un peu avant de tomber.
func _danger_en(point: Vector3) -> Dictionary:
	var sol: Node3D = _p.phase
	for trou: Dictionary in sol.trous:
		if sol.a_plat(point, trou["centre"]) < float(sol.reglages["trou_rayon"]) + 0.4:
			return trou
	for flaque: Dictionary in sol.flaques:
		if flaque["reste"] < float(sol.reglages["sable_reste_s"]) + 0.9 \
				and sol.a_plat(point, flaque["centre"]) < float(sol.reglages["sable_rayon"]) + 0.5:
			return flaque
	return {}


# --- Sur son dos ----------------------------------------------------------------------------------

## Courir vers la tête, répondre à chaque ruade, frapper les racines sans s'arrêter.
func jouer_le_dos() -> void:
	var dos: Node3D = _p.phase
	if _p.occupe(_heros):
		return
	var ici: float = dos.distance_de(_heros.global_position)
	var rang: int = dos.rang_de(_heros.global_position)
	if rang < 0:
		return
	var ecart := _repondre_a_la_ruade(dos.rodeo)
	if dos.rodeo.ruade == "fouette" and dos.rodeo.reste() < DROIT_S:
		_se_placer_pour_le_dash(dos, ici)
		return
	ecart = _eviter_les_crocs(dos, ici, ecart)
	# Un geste d'attaque bloque le dash : rien à frapper juste avant un coup de queue.
	var libre: bool = dos.rodeo.ruade != "fouette" or dos.rodeo.reste() > GESTE_S
	# Les racines d'abord, de loin si l'arme porte ; jamais au travers.
	for r in [rang, rang + 1]:
		if r >= dos.anneaux.size() or not frapper:
			continue
		for noeud in dos.anneaux[r]["noeuds"]:
			var reste: float = (r + 0.5) * 12.0 + noeud["z"] - ici
			if not is_instance_valid(noeud["noeud"]) or not noeud["noeud"].est_vivant() or reste <= 0.0 \
					or _rate("racines %d" % noeud["noeud"].get_instance_id()):
				continue
			if libre and (reste < 3.0 or not _deja_vise(noeud["noeud"])):
				_frapper_en_courant(noeud["noeud"])
				libre = false
			if reste < 3.0:
				_tenir(ecart, 1.0 if reste < RACINES_M else 0.0)
				return
	if libre and tuer:
		_frapper_un_petit_ver(dos, ici)
	var z: float = ici - (rang + 0.5) * 12.0
	# Pour changer de côté il coupe franchement : de loin, la courbe du dos le ramènerait au milieu.
	var devant := 4.0 if absf(ecart - dos.travers_de(_heros.global_position)) < 0.3 else 2.0
	if rang + 1 >= dos.anneaux.size() or dos.enfoncement(rang + 1) < 0.05 or z < 4.0:
		courir_vers(dos.place_a(ici + devant, ecart))
	else:
		s_arreter()
		attente += 1.0 / Engine.physics_ticks_per_second  # il n'y a pas encore d'anneau devant lui


# Dans l'axe du dos, et là où le dash finira avant les racines ou les passera.
func _se_placer_pour_le_dash(dos: Node3D, ici: float) -> void:
	courir_vers(dos.place_a(ici + 4.0, clampf(dos.travers_de(_heros.global_position), -COTE_HAUT_M, COTE_HAUT_M)))
	var racines := _racines_a(dos, ici)
	var trop_loin := racines - DASH_LONG_M - RACINES_M
	if racines < DASH_COURT_M - RACINES_M or trop_loin > 0.0 and trop_loin < 0.5:
		s_arreter()


# À combien de mètres devant lui sont les prochaines racines debout.
func _racines_a(dos: Node3D, ici: float) -> float:
	for r in range(dos.rang_a(ici), mini(dos.rang_a(ici) + 2, dos.anneaux.size())):
		for noeud in dos.anneaux[r]["noeuds"]:
			var reste: float = (r + 0.5) * 12.0 + noeud["z"] - ici
			if is_instance_valid(noeud["noeud"]) and noeud["noeud"].est_vivant() and reste > 0.0:
				return reste
	return INF


# Rend l'écart au milieu qu'il doit tenir. Il ne répond qu'après « reaction », et
# seulement s'il ne se trompe pas cette fois (« rate »).
func _repondre_a_la_ruade(rodeo: Node3D) -> float:
	if rodeo.historique.size() != _ruades_vues:
		_ruades_vues = rodeo.historique.size()
		_se_trompe = hasard.randf() < rate
	# Couché, il reste en haut, même si la ruade suivante s'annonce déjà.
	var tient := 0.0
	if absf(rodeo.penche) >= 0.5 and not (rodeo.ruade == "penche" and _se_trompe):
		tient = signf(rodeo.penche) * COTE_HAUT_M
	if rodeo.ruade == "" or rodeo.depuis() < reaction or _se_trompe:
		return tient
	match rodeo.ruade:
		"penche":
			return rodeo.cote * COTE_HAUT_M
		"cabre":
			if rodeo.reste() < SAUT_AVANT_S:
				sauter()
		"fouette":
			if rodeo.reste() < DASH_AVANT_S:
				_mains.lancer("dash")
	return tient


# Un petit ver se dresse tout près : le bouclier s'il est prêt, et un pas de côté. Pas
# de bouclier juste avant un coup de queue : il empêcherait le dash.
func _eviter_les_crocs(dos: Node3D, ici: float, ecart: float) -> float:
	var ver: Node3D = dos.petits_vers.qui_se_dresse()
	if ver == null or absf(ver.distance - ici) > 8.0:
		return ecart
	if ver.get_instance_id() != _dresse_vu or ver.depuis < 0.02:
		_dresse_vu = ver.get_instance_id()
		_rate_les_crocs = hasard.randf() < rate
	if _rate_les_crocs or ver.depuis < reaction:
		return ecart
	var rodeo: Node3D = dos.rodeo
	if dos.petits_vers.mord_dans(ver) < 0.2 and absf(ver.distance - ici) < 3.0 \
			and not (rodeo.ruade == "fouette" and rodeo.reste() < GESTE_S):
		_mains.lancer("blocage")
	if rodeo.ruade == "penche":
		return ecart  # il reste du côté haut
	var cote := 1.0 if dos.travers_de(_heros.global_position) >= ver.ecart else -1.0
	if absf(ver.ecart + cote * PAS_DE_COTE_M) > COTE_HAUT_M:
		cote = -cote
	return ver.ecart + cote * PAS_DE_COTE_M


# Celui qui vient de sortir devant, ou celui qui va mordre.
func _frapper_un_petit_ver(dos: Node3D, ici: float) -> void:
	for ver in dos.petits_vers.vivants():
		var reste: float = ver.distance - ici
		if reste > -3.0 and reste < 14.0 and not _deja_vise(ver):
			_frapper_en_courant(ver)
			return


# Sur place un instant, à cet écart du milieu. [param recule] : de tant de mètres, quand un
# dash l'a posé au pied des racines.
func _tenir(ecart: float, recule := 0.0) -> void:
	var dos: Node3D = _p.phase
	var la: float = dos.travers_de(_heros.global_position)
	if absf(ecart - la) < 0.3 and recule == 0.0:
		s_arreter()
	else:
		courir_vers(dos.place_a(dos.distance_de(_heros.global_position) - recule, ecart))


# --- Dans son ventre ---------------------------------------------------------------------------------

## Se décaler devant les pierres, contourner l'acide ou l'attendre : courir s'il existe
## un chemin sûr, sinon s'arrêter bientôt, tout de suite, ou reculer. En dernier, un
## grand détour.
func monter() -> void:
	var pente: Node3D = _p.phase.pente
	if _p.occupe(_heros):
		s_arreter()
		return
	var ici: float = pente.avance_de(_heros.global_position)
	var ecart: float = pente.ecart_de(_heros.global_position)
	if _rate("montee %d" % _p.phase.chutes._rang):
		courir_vers(pente.place(ici + 4.0, ecart))
		return
	# Le milieu d'abord : de là, les deux côtés sont proches.
	var couloirs := range(-6, 7).map(func(i: int) -> float: return i * 0.9)
	couloirs.sort_custom(func(a: float, b: float) -> bool:
		return absf(a - ecart) + 0.3 * absf(a) < absf(b - ecart) + 0.3 * absf(b))
	var meilleur := [-1.0, Montee.DEVANT, 0.0]
	for allure: Montee in Montee.values():
		for couloir: float in couloirs:
			if allure == Montee.DEVANT and absf(couloir - ecart) > DETOUR_M:
				continue
			var sur: float = _temps_sur(ici, ecart, allure, couloir)
			if sur > meilleur[0]:
				meilleur = [sur, allure, couloir]
			if sur == INF:
				break
		if meilleur[0] == INF:
			break
	var devant: float = {Montee.ARRET: 0.0, Montee.RECUL: -4.0}.get(meilleur[1], 4.0)
	var lateral := clampf(meilleur[2] - ecart, -4.0, 4.0)
	if devant == 0.0 and absf(lateral) < 0.3:
		s_arreter()
	else:
		courir_vers(pente.place(ici + devant, ecart + lateral))


# Secondes avant d'être touché en montant ainsi ; INF : pas d'ici la fin de ce qu'il
# voit venir.
func _temps_sur(avance: float, ecart: float, allure: Montee, couloir: float) -> float:
	var ventre: Node3D = _p.phase
	var pierre: Dictionary = ventre.reglages["chutes"]["pierre"]
	var rayon_goutte := float(ventre.reglages["chutes"]["goutte"]["rayon"]) + 0.4
	var t := 0.0
	while t < 2.6:
		t += PAS_S
		var sens: float = {Montee.BIENTOT_ARRET: 1.0 if t < 0.45 else 0.0, Montee.ARRET: 0.0, Montee.RECUL: -1.0}.get(allure, 1.0)
		var travers := clampf(couloir - ecart, -4.0, 4.0)
		if sens != 0.0 or absf(travers) >= 0.3:
			var pas: Vector2 = Vector2(sens * 4.0, travers).normalized() * _heros.vitesse * PAS_S
			avance += pas.x * ventre.pente.rayon_milieu / (ventre.pente.rayon_milieu + ecart)
			ecart += pas.y
		for p: Dictionary in ventre.chutes.pierres:
			if _a_plat_dans_la_pente(avance, ecart, p["avance"] - float(pierre["allure"]) * t, ventre.chutes.ecart_de_la_pierre(p)) \
					< ventre.chutes.portee_pierre() + MARGE_PIERRE_M:
				return t
		for g: Dictionary in ventre.chutes.gouttes:
			if absf(g["reste"] - t) <= PAS_S and _a_plat_dans_la_pente(avance, ecart, g["avance"], g["ecart"]) < rayon_goutte:
				return t
	return INF


func _a_plat_dans_la_pente(avance: float, ecart: float, autre_avance: float, autre_ecart: float) -> float:
	var milieu: float = _p.phase.pente.rayon_milieu
	return (Vector2.from_angle(avance / milieu) * (milieu + ecart)).distance_to(
		Vector2.from_angle(autre_avance / milieu) * (milieu + autre_ecart))


# --- Devant le cœur --------------------------------------------------------------------------------------

## Frapper le cœur entre deux gestes.
func jouer_le_coeur() -> void:
	_reste_la = false
	var libre := repondre()
	if libre <= 0.0 or _combat.bouclier_leve() or _combat._dash_restant > 0.0:
		return
	var ver: Node3D = _p.ver
	var loin: float = ver.distance_bord(_heros.global_position)
	var voulu := minf(portee(), 7.0) - 0.4
	if absf(loin - voulu) > 0.6 and not _combat.incante() and not _reste_la:
		var vers := ver.global_position - _heros.global_position
		courir_vers(_heros.global_position + vers * signf(loin - voulu))
		libre = minf(libre, 1.0)  # en courant, rien qui s'incante
	elif _heros.is_on_floor():
		_se_tourner_vers(ver)
	else:
		return
	if ver.touchable:
		attaquer(ver, libre)


## Le bon geste au bon moment. Rend les secondes libres avant le prochain ; 0 : il est
## en train de répondre.
func repondre() -> float:
	var salle: Node3D = _p.phase.salle
	# Aux sorts seuls, il commence sans savoir ce qui vient : un geste coupe l'incantation.
	var libre: float = 10.0 if sorts_seuls else salle._prochaine - salle._temps + 1.1
	for attaque in salle.attaques:
		if _rate("coeur %d" % attaque.get_instance_id()):
			continue
		if attaque is OndeDuCoeur:
			var reste: float = attaque.arrive_dans(_heros) - 0.45
			if reste <= 0.0:
				_mains.lancer("blocage")
			libre = minf(libre, reste)
		elif attaque is GriffeDuMur:
			var reste: float = attaque.arrive_dans(_heros) - 0.25
			if reste <= 0.0:
				sauter()
			libre = minf(libre, reste)
		elif not attaque.fixe:
			libre = minf(libre, attaque.se_fixe_dans() + REACTION)
		elif attaque.vise(_heros):
			if attaque.fixe_depuis() >= REACTION:
				tourner_autour(1.0)
				_mains.lancer("dash")
			libre = 0.0
		else:
			_reste_la = true  # sorti de la bande : il n'y retourne pas
	return maxf(libre, 0.0)


## Le long du cercle, à la même distance du cœur.
func tourner_autour(cote: float) -> void:
	var salle: Node3D = _p.phase.salle
	var ici: Vector3 = salle.to_local(_heros.global_position)
	var r := clampf(Vector2(ici.x, ici.z).length(), 3.0, salle.rayon - 0.7)
	var angle := atan2(ici.x, ici.z) + cote * 3.0 / r
	courir_vers(salle.to_global(Vector3(sin(angle), 0.0, cos(angle)) * r))


# --- L'autel --------------------------------------------------------------------------------------------------

func _toucher_l_autel() -> void:
	s_arreter()
	var autel: Node3D = _p.get_node_or_null("Autel")
	if autel == null or not autel.ouvert or not _heros.is_on_floor():
		return
	if _heros.global_position.distance_to(autel.global_position) > 2.8:
		courir_vers(autel.global_position)
		return
	if not _autel_note:
		_autel_note = true
		_mains.noter("le Ver est vaincu : il touche l'autel de la terre")
	_mains.fouiller()  # la vraie touche F
