extends Node
## =============================================================================
## garde_du_coffre.gd — Le coffre de la maison a une vie, et des ennemis s'en prennent à lui
## =============================================================================
## Posé sous le coffre par maison_attaquee.gd ; réglages : « attaque.coffre » dans
## data/construction.json. Une part des ennemis entrés dans la maison va au coffre
## (mission.gd) ; un coup du héros les en détourne. Le héros parti, ils le laissent.
## Laissé tranquille, il se répare seul. Détruit : maison_attaquee.gd le retire.

signal attaque_commencee
signal detruit

const Mission := preload("res://scripts/mission.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Bulle := preload("res://scripts/bulle_ennemis.gd")
const ENTRE_DEUX_EXAMENS := 0.5  # s

var reglages: Dictionary
var maison: Node3D  # maison.gd
var cible: Node3D

var _envoyes: Array = []  # ceux qui ont reçu cette mission
var _calme := INF         # secondes depuis le dernier coup
var _examen_dans := 0.0


func _init() -> void:
	name = "Garde"


func _ready() -> void:
	cible = CibleDeMission.poser(get_parent(), "Ton coffre", int(reglages["vie"]), float(reglages["rayon_m"]))
	cible.touchee.connect(_sur_coup)
	cible.detruite.connect(func(_de: Node3D) -> void: detruit.emit())


func _physics_process(delta: float) -> void:
	_calme += delta
	if _calme >= float(reglages["se_refait_s"]):
		cible.soigner(cible.pv_max)
	_examen_dans -= delta
	if _examen_dans <= 0.0:
		_examen_dans = ENTRE_DEUX_EXAMENS
		_repartir()


func _exit_tree() -> void:
	_rappeler_tous()


func _sur_coup(_pv: int, _de: Node3D) -> void:
	if _calme >= float(reglages["se_refait_s"]):
		attaque_commencee.emit()
	_calme = 0.0


# Un sur deux, ou ce que disent les réglages : seul, un ennemi reste sur le héros.
func _repartir() -> void:
	_envoyes = _envoyes.filter(func(un) -> bool:
		return is_instance_valid(un) and un.est_vivant() and un.marche != null and un.marche.cible == cible)
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or not get_node("/root/Joueur").personnage.est_vivant() \
			or Bulle.distance_a_plat(heros.global_position, cible.global_position) > float(reglages["heros_m"]):
		_rappeler_tous()
		return
	var libres: Array = get_tree().get_nodes_in_group("ennemis").filter(_peut_y_aller)
	var voulus := floori((libres.size() + _envoyes.size()) * float(reglages["part"]))
	libres.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(cible.global_position) < b.global_position.distance_squared_to(cible.global_position))
	for ennemi: CharacterBody3D in libres.slice(0, maxi(voulus - _envoyes.size(), 0)):
		Mission.donner(ennemi, cible, reglages["mission"])
		_envoyes.append(ennemi)


# Entré dans la maison à la poursuite du héros, et sans autre mission (un siège).
func _peut_y_aller(ennemi: Node) -> bool:
	return ennemi is CharacterBody3D and "marche" in ennemi and ennemi.marche == null and not ennemi.is_in_group("boss") \
		and ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE] and maison.contient(ennemi.global_position)


func _rappeler_tous() -> void:
	for un in _envoyes:
		if is_instance_valid(un) and un.marche != null and un.marche.cible == cible:
			Mission.retirer(un)
	_envoyes.clear()
