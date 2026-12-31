extends RefCounted
## =============================================================================
## defense.gd — Attaqué en chemin, à l'arbalète : il se bat, puis il repart
## =============================================================================
## Pour les étapes où l'on marche ou attend dehors (15_celle_qui_attendait.gd), avec
## mains_10_13.gd et vivres_10_13.gd. Rien n'est écrit dans le jeu.
##   var defense := Defense.new(mains, vivres, arbre, heros)
##   if defense.jouer():      à chaque image, avant de marcher ; puis mains.appliquer()
##       return               vrai tant qu'il se bat, boit ou s'écarte
## Contre lui : tout ennemi éveillé (poursuite, attaque) à moins de VU_M, tireurs compris. Il vise le
## plus proche qu'il voit, s'écarte de qui vient au contact et des coups annoncés, va chercher un
## tireur qu'un mur cache, et boit s'il le faut. Ses tirs partent en courant.

const PRES_M := 6.0
const VU_M := 38.0
const LOIN_M := 12.0
const REACTION := 0.35
const CHERCHE_M := 28.0
const RENONCE_S := 6.0
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "coup_rapide"]

var abattus := 0

var _mains
var _vivres
var _arbre: SceneTree
var _heros: CharacterBody3D
var _temps := 0.0
var _place: Variant = null
var _place_a := -100.0
var _zones_vues := {}
var _cible: Node3D = null
var _frappe_a := -100.0
var _vie := -1
var _se_bat := false
var _coince_ici := Vector3.INF
var _coince_a := 0.0
var _coince := 0
var _renonce_a := -100.0
var _ciel_a := -100.0


func _init(mains, vivres, arbre: SceneTree, heros: CharacterBody3D) -> void:
	_mains = mains
	_vivres = vivres
	_arbre = arbre
	_heros = heros


func jouer() -> bool:
	_temps += 1.0 / 60.0
	var stats: Node = _heros.get_node("StatsVitales")
	if stats.pv_courants < _vie:
		_frappe_a = _temps
	_vie = stats.pv_courants
	if _cible != null and (not is_instance_valid(_cible) or not _cible.est_vivant()):
		abattus += 1
		_cible = null
	var contre := adversaires()
	if not _ciel().is_empty():
		_ciel_a = _temps
	# Sous le dragon on ne mange pas : le jeu refuse, et il attendait assis vingt secondes (046136).
	if _vivres.image(not contre.is_empty() or sous_le_dragon()):
		return true
	_vivres.boire_si_il_faut()
	if contre.is_empty() or _temps - _renonce_a < RENONCE_S:
		return _sortir_de_sous_le_dragon()
	var ici := _heros.global_position
	var pres: float = contre.map(func(e: Node3D) -> float: return _loin(e)).min()
	var zones := _zones() + _ciel()
	var dessous := zones.filter(func(z: Array) -> bool: return z[1].call(ici))
	var cible := _choisir(contre)
	if not dessous.is_empty() or pres < PRES_M or _place != null and pres < LOIN_M * 0.75:
		if _place == null or _temps - _place_a > 0.5 or ici.distance_to(_place) < 1.0 or zones.any(func(z: Array) -> bool: return z[1].call(_place)):
			_place = _mains.sortie(zones, contre, cible.global_position if cible != null else ici, 9.0)
			_place_a = _temps
			var feu := _ciel()
			if _place == null and feu.any(func(z: Array) -> bool: return z[1].call(ici)):
				_place = ici + _sens_le_moins_mauvais(feu) * 9.0
		if _place != null:
			_mains.tourner_vers(_place)
			_mains.aller_vers(_place)
			var vers: Vector3 = ((_place as Vector3) - ici) * Vector3(1, 0, 1)
			var presse := dessous.any(func(z: Array) -> bool: return float(z[2]) < 0.6)
			if (presse or pres < 2.5) and vers.length() > 0.5 and vers.normalized().dot(_mains.devant()) > 0.8:
				_mains.lancer("dash")
		_tirer(cible, false)
		return true
	_place = null
	if zones.is_empty() and pres > LOIN_M * 0.7 and _mains.se_soigner():
		return true
	if cible == null:
		# Personne en vue : un tireur le touche de derrière un mur, il va le chercher ; sinon il repart.
		var proche: Node3D = contre[0]
		for e: Node3D in contre:
			proche = e if _loin(e) < _loin(proche) else proche
		if _temps - _frappe_a > 4.0 or _loin(proche) > CHERCHE_M:
			return false
		_vers(proche)
		return true
	if _mains.tire_pour_rien(cible) > 4.0 or _mains.sans_viser(cible) > 3.0:
		_vers(cible)
		_mains.cibler(cible, 1.0)
		return true
	_mains.tourner_vers(cible.global_position)
	_tirer(cible, pres > LOIN_M and zones.is_empty())
	return true


# Vorndrak passe aussi en évènement du monde, n'importe quand : son piqué et son feu s'annoncent au
# sol, et rester en place y coûte un quart de la vie toutes les dix secondes (045927, la nuit de la 12).
func _sortir_de_sous_le_dragon() -> bool:
	var ciel := _ciel()
	var ici := _heros.global_position
	if ciel.is_empty() or not ciel.any(func(z: Array) -> bool: return z[1].call(ici)):
		_place = null
		return false
	if _place == null or _temps - _place_a > 0.5 or ciel.any(func(z: Array) -> bool: return z[1].call(_place)):
		_place = _mains.sortie(ciel, [], ici, 12.0)
		_place_a = _temps
	if _place == null:
		# Aucune place sans feu ni pente autour de lui : il restait planté sous le piqué (046978, quatre
		# coups de suite). Il court alors dans le sens le moins mauvais ; le feu prend moins que le piqué.
		_place = ici + _sens_le_moins_mauvais(ciel) * 9.0
		_place_a = _temps
	_mains.tourner_vers(_place)
	_mains.aller_vers(_place)
	return true


func _sens_le_moins_mauvais(ciel: Array) -> Vector3:
	var ici := _heros.global_position
	var espace := _heros.get_world_3d().direct_space_state
	var choix := Vector3.FORWARD
	var meilleur := INF
	for i in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var cout := 0.0
		for pas: float in [2.0, 4.0, 6.0, 8.5]:
			for z: Array in ciel:
				if z[1].call(ici + sens * pas):
					cout += pas if z[0] == "Vorndrak piqué" else 3.0
		for haut: float in [0.6, 1.4]:
			var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * haut, ici + sens * 7.0 + Vector3.UP * haut)
			rayon.exclude = [_heros.get_rid()]
			var choc := espace.intersect_ray(rayon)
			if not choc.is_empty():
				cout += 4.0 * (7.0 - ici.distance_to(choc["position"]))
		if cout < meilleur:
			meilleur = cout
			choix = sens
	return choix


## Vorndrak le chasse : une attaque annoncée il y a moins de douze secondes (un piqué toutes les dix).
func sous_le_dragon() -> bool:
	return _temps - _ciel_a < 12.0


func _ciel() -> Array:
	var duel: Node = _arbre.get_first_node_in_group("duel_dragons")
	var attaques: Variant = duel.get("attaques") if duel != null else null
	if not is_instance_valid(attaques):
		return []
	var zones := []
	if attaques.genre == "pique" and attaques.phase in [attaques.Phase.ANNONCE, attaques.Phase.PIQUE]:
		var centre: Vector3 = attaques.zone_centre
		var rayon := float(attaques.reglages["pique"]["rayon_m"]) + 1.2
		zones.append(["Vorndrak piqué", func(p: Vector3) -> bool: return Vector2(p.x - centre.x, p.z - centre.z).length() < rayon,
			0.5 if attaques.phase == attaques.Phase.PIQUE else 2.0])
	for feu in attaques.arcs + attaques.flaques:
		zones.append(["Vorndrak feu", func(p: Vector3) -> bool: return feu.menace(p, attaques._horloge, 0.9), 1.0])
	return zones


## Pour un module qui marche avec d'autres mains (16_les_cinq_prisonniers/mains.gd) : une seule
## paire à la fois, l'autre lâche tout avant. Vrai tant qu'il se bat.
func jouer_a_la_place_de(autres, delta: float) -> bool:
	if jouer():
		if not _se_bat:
			_se_bat = true
			autres.lacher_tout()
			autres.noter("attaqué : il se bat")
		_mains.appliquer(delta)
		return true
	lacher(autres)
	return false


func lacher(autres = null) -> void:
	if not _se_bat:
		return
	_se_bat = false
	_mains.lacher_tout()
	if autres != null:
		autres.noter("plus personne contre lui, %d abattus en tout : il repart" % abattus)


## Éveillés contre lui, à portée d'un tir.
func adversaires() -> Array:
	return _arbre.get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		if not e is Node3D or not e.is_inside_tree() or not e.has_method("est_vivant") or not e.est_vivant() \
				or e.is_in_group(&"veilles_de_l_eglise") or not e.is_physics_processing():
			return false
		return e.get("etat") != null and int(e.get("etat")) in [1, 2, 3] and _loin(e) < VU_M \
			and absf((e as Node3D).global_position.y - _heros.global_position.y) < 12.0)


# Celui qu'il a commencé, tant qu'il le voit ; sinon le plus proche en vue.
func _choisir(contre: Array) -> Node3D:
	if _cible != null and _cible in contre and _loin(_cible) < _loin_du_plus_proche(contre) + 6.0 and _mains.en_vue(_cible):
		return _cible
	_cible = null
	for e: Node3D in contre:
		if (_cible == null or _loin(e) < _loin(_cible)) and _mains.en_vue(e):
			_cible = e
	return _cible


func _loin_du_plus_proche(contre: Array) -> float:
	return contre.map(func(e: Node3D) -> float: return _loin(e)).min()


func _vers(e: Node3D) -> void:
	var pas: Vector3 = _mains.prochain_pas(e.global_position)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)
	_debloquer()


# Contre un mur, touche tenue : il saute, puis serre son chemin ; au bout de trois fois au même
# endroit il laisse ce combat RENONCE_S et reprend sa route, hors de la vue du tireur.
func _debloquer() -> void:
	var ici := _heros.global_position
	if ici.distance_to(_coince_ici) > 1.5:
		_coince_ici = ici
		_coince_a = _temps
		_coince = 0
	elif _temps - _coince_a > 1.2:
		_coince_a = _temps
		_coince += 1
		_mains.sauter()
		_mains.suivre_de_pres()
		if _coince >= 3:
			_coince = 0
			_renonce_a = _temps


func _tirer(cible: Node3D, tranquille: bool) -> void:
	if cible == null:
		return
	_mains.cibler(cible, 1.0)
	if not _mains.vise(cible):
		return
	if tranquille and _temps - _frappe_a > 2.0 and _mains.incanter("boule_de_feu"):
		return
	for sort: String in TIRS:
		_mains.lancer(sort)


func _zones() -> Array:
	return _mains.coups_annonces(_heros.global_position, 18.0).filter(func(z: Array) -> bool:
		if not _zones_vues.has(z[0]) or _temps - float(_zones_vues[z[0]][1]) > 0.3:
			_zones_vues[z[0]] = [_temps, _temps]
		_zones_vues[z[0]][1] = _temps
		return _temps - float(_zones_vues[z[0]][0]) >= REACTION)


func _loin(e: Node3D) -> float:
	return Vector2(e.global_position.x - _heros.global_position.x, e.global_position.z - _heros.global_position.z).length()
