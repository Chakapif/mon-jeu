extends RefCounted
## =============================================================================
## gardiens.gd — Sur chaque île volante, battre le monstre qui en ferme le pont
## =============================================================================
## Pour montee.gd (quêtes 14 et 16). Le premier pas sur une île (ou sur le pont qui y mène)
## ouvre un portail ; un monstre en sort, et sa mort ouvre le pont suivant (gardiens_iles.gd).
##   var gardiens := Gardiens.new(mains)
##   gardiens.jouer(delta)    vrai tant qu'il a un combat à finir ici (mains.tic() est déjà fait)
## Il lit ce qu'un joueur voit : la zone que le monstre annonce, le disque du piqué du dragon, son
## feu. Il en sort, se tient à DISTANCE_M du monstre, sur l'île, et tire. Rien n'est écrit.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "lancer_poignards"]
const DISTANCE_M := 8.0
const REACTION := 0.35
const MARGE_M := 0.7
const BORD_M := 1.6

var battus := 0

var _mains: Mains
var _joueur: CharacterBody3D
var _combat: Node
var _temps := 0.0
var _clic_a := -10.0
var _place := Vector3.INF
var _place_a := -10.0
var _vue := -1.0              # quand la zone du monstre est parue
var _ile := -1
var _debut := 0.0


func _init(mains: Mains) -> void:
	_mains = mains


func jouer(delta: float) -> bool:
	_temps += delta
	_joueur = _mains.joueur()
	_combat = _joueur.get_node("CombatJoueur")
	var garde: Node = _joueur.get_tree().get_first_node_in_group("gardiens_iles")
	if garde == null or not bool(garde.get("en_garde")) or int(garde.get("ile")) < 0:
		if _ile >= 0:
			battus += 1
			_mains.noter("île %d : le gardien est battu en %.0f s, le pont s'ouvre" % [_ile, _temps - _debut])
			_ile = -1
			_place = Vector3.INF
		return false
	var iles: Node3D = garde.get_parent()
	if int(garde.ile) != _ile:
		_ile = int(garde.ile)
		_debut = _temps
		_mains.noter("île %d : un portail s'ouvre" % _ile)
	var centre: Vector3 = iles.to_global(iles.centre(_ile))
	var rayon := float(iles.positions[_ile].w) - BORD_M
	var ici := _joueur.global_position
	if Vector2(ici.x - centre.x, ici.z - centre.z).length() > rayon + BORD_M or absf(ici.y - centre.y) > 1.5:
		return false  # encore sur le pont : il avance
	var gardien: Node3D = garde.gardien if is_instance_valid(garde.gardien) else null
	if gardien == null or gardien.zones.is_empty():
		_vue = -1.0
	elif _vue < 0.0:
		_vue = _temps
	var presse := _menace(ici, gardien)
	if presse or _place == Vector3.INF or _temps - _place_a > 0.6 or _menace(_place, gardien):
		_place = _choisir(centre, rayon, gardien)
		_place_a = _temps
	var vers := (_place - ici) * Vector3(1, 0, 1)
	if vers.length() > 0.6:
		_mains.courir(vers)
		if presse:
			_mains.tourner_vers(_place)
			if vers.length() > 3.0 and vers.angle_to(_joueur.devant() * Vector3(1, 0, 1)) < 0.35:
				_mains.lancer("dash")
	else:
		_mains.arreter()
	if gardien != null and bool(gardien.actif):
		if not presse:
			_mains.tourner_vers(gardien.global_position)
		_tirer(gardien)
	return true


# Ce qui va frapper ce point : la zone du monstre (vue depuis REACTION), le piqué, le feu.
func _menace(point: Vector3, gardien: Node3D) -> bool:
	if gardien != null and _vue >= 0.0 and _temps - _vue >= REACTION:
		for zone: Dictionary in gardien.zones:
			if _pres_de_la_zone(gardien, zone, point):
				return true
	return du_dragon(_joueur.get_tree(), point)


func _pres_de_la_zone(gardien: Node3D, zone: Dictionary, point: Vector3) -> bool:
	if gardien.touche(zone, point):
		return true
	return range(8).any(func(i: int) -> bool:
		return gardien.touche(zone, point + Vector3(MARGE_M, 0.0, 0.0).rotated(Vector3.UP, i * PI / 4.0)))


## Le disque de son piqué, un arc de feu, une flaque : ce point y est-il ?
static func du_dragon(arbre: SceneTree, point: Vector3) -> bool:
	var attaques: Node = arbre.get_first_node_in_group("dragon_attaques")
	if attaques == null:
		return false
	if attaques.genre == "pique" and attaques.phase in [attaques.Phase.ANNONCE, attaques.Phase.PIQUE]:
		var centre: Vector3 = attaques.zone_centre
		if Vector2(point.x - centre.x, point.z - centre.z).length() < float(attaques.reglages["pique"]["rayon_m"]) + MARGE_M:
			return true
	return (attaques.arcs + attaques.flaques).any(func(feu) -> bool: return feu.menace(point, attaques._horloge, 0.5))


func _choisir(centre: Vector3, rayon: float, gardien: Node3D) -> Vector3:
	var ici := _joueur.global_position
	var choisie := ici
	var moindre := INF
	for part: float in [0.0, 0.3, 0.55, 0.8, 1.0]:
		for i in (1 if part == 0.0 else 16):
			var point := centre + Vector3(rayon * part, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 16.0)
			point.y = ici.y
			var cout := point.distance_to(ici)
			if _menace(point, gardien):
				cout += 100.0
			elif _menace(ici.lerp(point, 0.5), gardien):
				cout += 6.0
			if gardien != null:
				cout += 2.0 * absf(point.distance_to(gardien.global_position) - minf(DISTANCE_M, rayon * 1.4))
				# Pas à travers le monstre.
				if Geometry3D.get_closest_point_to_segment(gardien.global_position, ici, point).distance_to(gardien.global_position) < 2.5:
					cout += 15.0
			if cout < moindre:
				moindre = cout
				choisie = point
	return choisie


func _tirer(cible: Node3D) -> void:
	if _mains.cible_actuelle() != cible:
		if _temps - _clic_a > 0.4:
			_clic_a = _temps
			_mains.designer(cible)
		return
	if _combat.en_action() or _combat.incante() or _combat.bouclier_leve():
		return
	for sort: String in TIRS:
		if _mains.lancer(sort):
			return
