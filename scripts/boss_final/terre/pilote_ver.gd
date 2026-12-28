extends RefCounted
## =============================================================================
## pilote_ver.gd — Un joueur appliqué, pour les tests et les films du Ver géant
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, et ne sait que ce qu'un
## joueur voit : le grondement, les ronds, le côté haut, les couleurs du ventre.
##   var pilote := Pilote.new(heros, plateforme)
##   pilote.jouer(delta)       à chaque image physique, jusqu'à l'autel compris
##   Pilote.tout_relacher()    à la fin
##
## Il prend ce que le héros a en main : de près à l'épée, de loin à l'arc.

const PhaseSol := preload("res://scripts/boss_final/terre/phase_sol.gd")
const E := PhaseSol.Etape
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
## Un appui de saut ne compte qu'à l'image suivante : la touche reste enfoncée.
const APPUI_S := 0.04
const COTE_HAUT_M := 1.2     # jusqu'où il monte quand le Ver se tord
const TOURNE_RAD_S := 2.2   # la vue, pas plus vite qu'une main
const SORTS := ["foudre", "boule_de_feu", "lancer_poignards"]
const ARME_SEULE := 30.0    # dégâts par seconde du coup automatique, à peu près
const PREVOIT := 5          # attaques d'avance, pour choisir la première

## Ne frappe jamais avec l'arme : seulement ses sorts, de loin.
var sorts_seuls := false
## Sur le dos : brûle-t-il les racines, tue-t-il les petits vers ?
var frapper := true
var tuer := true
## Secondes où il a dû attendre un anneau du dos.
var attente := 0.0

var _heros: CharacterBody3D
var _combat: Node
var _p: Node3D               # plateforme_terre.gd
var _temps := 0.0
var _appui := 0.0            # quand la touche de saut a été enfoncée
var _vises := {}             # cible -> quand il a frappé vers elle
var _f_enfoncee := false


func _init(heros: CharacterBody3D, plateforme: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_p = plateforme


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	passer(delta)
	decider()
	_tourner_la_vue(delta)


## Le temps passe, sans rien décider.
func passer(delta: float) -> void:
	_temps += delta
	if _temps - _appui > APPUI_S:
		Input.action_release("sauter")


func decider() -> void:
	if not _combat.est_vivant() or _p._change:
		tout_relacher()
	elif not _p.ver.est_vivant():
		_toucher_l_autel()
	elif _p.rang == 0:
		jouer_le_sol()
	elif _p.examen.ouvert():
		approcher_et_attaquer(_p.ver)
	elif _p.rang == 1:
		jouer_le_dos()
	else:
		monter()


# --- Les touches ------------------------------------------------------------------------

func courir_vers(point: Vector3) -> void:
	var vers := point - _heros.global_position
	_heros.cap = atan2(vers.x, vers.z)
	Input.action_press("avancer")


func s_arreter() -> void:
	Input.action_release("avancer")


func sauter() -> void:
	if _heros.is_on_floor() and not Input.is_action_pressed("sauter"):
		Input.action_press("sauter")
		_appui = _temps


# À l'arrêt, un joueur tourne la vue vers ce qu'il frappe (clic gauche tenu).
func _tourner_la_vue(delta: float) -> void:
	if _heros.en_deplacement or not _heros.is_physics_processing():
		return
	var ecart := angle_difference(_heros.camera_rig.rotation.y, _heros.cap + PI)
	_heros.camera_rig.rotation.y += clampf(ecart * 3.0, -TOURNE_RAD_S, TOURNE_RAD_S) * delta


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
	_heros.cap = atan2(vers.x, vers.z)


## La meilleure attaque pour le temps qu'il a. [param libre] : secondes avant son
## prochain geste.
func attaquer(cible: Node3D, libre := 10.0) -> void:
	var ciblage := _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != cible or not sorts_seuls and not _combat.get_node("CoupAutomatique").engagee:
		if sorts_seuls:
			ciblage.choisir(cible)
		else:
			ciblage.attaquer(cible)
	if _combat.en_action() or _combat.incante():
		return
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	var recharges := {}
	var fiches := {}
	for id: String in ([] if sorts_seuls else ["coup_puissant"]) + SORTS:
		recharges[id] = _combat.recharge_restante(id)
		fiches[id] = Catalogue.capacite_selon_arme(id, arme)
	var fin: float = _p.examen.restant if _p.examen.ouvert() else 10.0
	var choix: String = _meilleure_suite(cible.distance_bord(_heros.global_position), libre, fin, fiches, recharges, 0)[1]
	if choix != "" and recharges[choix] <= 0.0:
		_combat.lancer(choix)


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
	if ciblage.cible_actuelle() != cible or not _combat.get_node("CoupAutomatique").engagee:
		ciblage.attaquer(cible)
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	for id: String in ([] if sorts_seuls else ["coup_puissant"]) + ["lancer_poignards"]:
		if cible.distance_bord(_heros.global_position) < Catalogue.capacite_selon_arme(id, arme)["portee"] - 0.1 \
				and _combat.recharge_restante(id) <= 0.0 and _combat.lancer(id):
			_vises[cible.get_instance_id()] = _temps
			return


func _deja_vise(cible: Node3D) -> bool:
	return _temps - _vises.get(cible.get_instance_id(), -INF) < 1.4


# --- Sous nos pieds -------------------------------------------------------------------------

## Courir près d'une colonne, faire du bruit, s'écarter à temps.
func jouer_le_sol() -> void:
	var sol: Node3D = _p.phase
	var ici := _heros.global_position
	match sol.etape:
		E.GRONDE, E.REPOS, E.ENTREE:
			if sol._attaque == "queue" and sol._temps > 1.7 and sol.etape == E.GRONDE:
				_combat.lancer("blocage")
			_rejoindre_la_colonne()
		E.ECOUTE:
			if sol.a_plat(ici, _colonne_proche()) < 5.0 and _combat.recharge_restante("dash") <= 2.0:
				_rejoindre_la_colonne()
			else:
				s_arreter()
				attaquer(_p.ver)
		E.TRAQUE:
			if not sol._fige:
				_rejoindre_la_colonne()
			else:
				var loin: Vector3 = ici - _colonne_proche()
				loin.y = 0.0
				courir_vers(ici + loin.normalized() * 5.0)
				_combat.lancer("dash")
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

## Courir vers la tête : sauter les épines, frapper sans s'arrêter, tenir le côté haut.
func jouer_le_dos() -> void:
	var dos: Node3D = _p.phase
	if _p.occupe(_heros):
		return
	var ici: float = dos.distance_de(_heros.global_position)
	var rang: int = dos.rang_de(_heros.global_position)
	if rang < 0:
		return
	var z: float = ici - (rang + 0.5) * 12.0
	# Ce qui se frappe, le plus proche d'abord : racines devant, petits vers autour. Un
	# poignard met une seconde à arriver : il vise le suivant sans attendre.
	var cible: Node3D = null
	var devant := 19.0
	for r in [rang, rang + 1]:
		if r >= dos.anneaux.size() or not frapper:
			continue
		for noeud in dos.anneaux[r]["noeuds"]:
			var reste: float = (r + 0.5) * 12.0 + noeud["z"] - ici
			if not is_instance_valid(noeud["noeud"]) or not noeud["noeud"].est_vivant() or reste <= 0.0 or reste >= devant:
				continue
			if reste < 3.0:
				_tenir_le_cote_haut()
				_frapper_en_courant(noeud["noeud"])
				return
			if not _deja_vise(noeud["noeud"]):
				cible = noeud["noeud"]
				devant = reste
	var ecart: float = dos.torsion.cote_haut() * COTE_HAUT_M
	for ver in dos.petits_vers.vivants():
		var reste: float = ver.distance - ici
		if not tuer:
			if reste > -1.0 and reste < 9.0 and not ver.poursuit:
				ecart = 2.8 * (dos.torsion.cote_haut() if dos.torsion.cote_haut() != 0.0 else 1.0)
			continue
		if ver.poursuit and reste < -2.5:
			continue
		if reste < 2.6 and not (dos.vague.active and ici - dos.vague.front < 4.0):
			_tenir_le_cote_haut()
			_frapper_en_courant(ver)
			return
		if reste < devant and not _deja_vise(ver):
			cible = ver
			devant = reste
	if cible != null:
		_frapper_en_courant(cible)
	for e in dos.anneaux[rang]["epines"]:
		if e - z > 0.0 and e - z < _heros.vitesse * 0.36:
			sauter()
	# Un dash ne saute pas les épines.
	var gene: bool = dos.anneaux[rang]["epines"].any(func(e: float) -> bool: return e - z > -1.0 and e - z < 8.0)
	# Il part là où le héros regarde : jamais de travers, il n'y a que dix mètres de large.
	var droit: bool = _heros.devant().dot((dos.place_a(ici + 1.0) - dos.place_a(ici)).normalized()) > 0.95
	if dos.vague.active and ici - dos.vague.front < 5.0 and not gene and droit:
		_combat.lancer("dash")
	if rang + 1 >= dos.anneaux.size() or dos.enfoncement(rang + 1) < 0.05 or z < 4.0:
		courir_vers(dos.place_a(ici + 4.0, ecart))
	else:
		s_arreter()
		attente += 1.0 / Engine.physics_ticks_per_second  # il n'y a pas encore d'anneau devant lui


# Arrêté pour frapper, il ne se laisse pas glisser.
func _tenir_le_cote_haut() -> void:
	var dos: Node3D = _p.phase
	var manque: float = dos.torsion.cote_haut() * COTE_HAUT_M - dos.ecart_de(_heros.global_position)
	if dos.torsion.cote_haut() == 0.0 or absf(manque) < 0.3:
		s_arreter()
	else:
		courir_vers(dos.place_a(dos.distance_de(_heros.global_position), dos.ecart_de(_heros.global_position) + manque))


# --- Dans son ventre ---------------------------------------------------------------------------------

## De côte en côte jusqu'au palier.
func grimper() -> void:
	var ventre: Node3D = _p.phase
	var cote: int = ventre.cote_de(_heros)
	if cote < 0 or _p.occupe(_heros) or cote >= ventre.sommet():
		s_arreter()
		return
	var ici: Vector3 = ventre.to_local(_heros.global_position)
	var angle := atan2(ici.x, ici.z) + 0.45  # un peu plus loin sur l'escalier
	courir_vers(ventre.to_global(Vector3(sin(angle), 0.0, cos(angle)) * 6.0))
	sauter()


## Rouge : le dash. Jaune : le bouclier.
func monter(avancer := true) -> void:
	var ventre: Node3D = _p.phase
	if avancer:
		grimper()
	else:
		s_arreter()
	if ventre.onde == "rouge" and ventre._depuis_battement > 2.35:
		_combat.lancer("dash")
	elif ventre.onde == "jaune" and ventre._depuis_battement > 1.5:
		_combat.lancer("blocage")


# --- L'autel --------------------------------------------------------------------------------------------------

func _toucher_l_autel() -> void:
	s_arreter()
	var autel: Node3D = _p.get_node_or_null("Autel")
	if autel == null or not autel.ouvert or not _heros.is_on_floor():
		return
	if _heros.global_position.distance_to(autel.global_position) > 2.8:
		courir_vers(autel.global_position)
		return
	# La vraie touche : autel.gd écoute le clavier, pas les actions fabriquées.
	_f_enfoncee = not _f_enfoncee
	var f: InputEventKey = InputMap.action_get_events("fouiller")[0].duplicate()
	f.pressed = _f_enfoncee
	Input.parse_input_event(f)
