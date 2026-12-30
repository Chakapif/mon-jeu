extends Node
## =============================================================================
## dragon_ile_attaques.gd — Ce que fait le dragon vert une fois posé sur l'île
## =============================================================================
## Posé par dragon_ile.gd. Toujours le même rythme, une attaque à la fois : il se tourne
## lentement vers le héros, se fige dès que la zone paraît, frappe, puis reste fatigué.
## tours() est le seul endroit qui donne la forme d'une attaque : ce qui se dessine et ce
## qui blesse viennent de là. Le héros doit pouvoir en sortir à temps sans quitter l'île :
## test_dragon_machoire.gd le calcule pour chaque attaque de data/dragon_ile.json.

const Effets := preload("res://scripts/effets_danger.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)  # comme les gardiens et la Brute
const LISERE_M := 0.3
const TRANCHES := 16  # d'un bord à l'autre d'un éventail

enum Etat { VEILLE, ANNONCE, FATIGUE }

var reglages: Dictionary
var etat := Etat.VEILLE
## Le tour de chaque zone annoncée, vu de dessus ; vide : rien ne menace.
var zones: Array[PackedVector2Array] = []

var _ile: Node       # dragon_ile.gd
var _dragon: Path3D
var _combat: Node    # dragon_combat.gd
var _joueur: CharacterBody3D
var _genre := ""
var _reste := 0.0    # secondes dans cet état
var _allure := 0.0   # radians par seconde
var _pietine := false
var _dessins: Array[Node3D] = []


func _init(ile: Node, dragon: Path3D) -> void:
	name = "AttaquesAuSol"
	_ile = ile
	_dragon = dragon
	reglages = ile.reglages["combat"]
	_reste = float(reglages["premiere_s"])


func _ready() -> void:
	_combat = _ile.get_parent()


## Appelé à chaque image par dragon_ile.gd, une fois posé.
func avancer(joueur: CharacterBody3D, delta: float) -> void:
	_joueur = joueur
	if not _joueur.get_node("CombatJoueur").est_vivant() or not _ile.sur_l_ile(_joueur.global_position):
		_attendre_le_heros()
		return
	_reste -= delta
	match etat:
		Etat.VEILLE:
			_se_tourner(delta)
			if _reste <= 0.0:
				_choisir()
		Etat.ANNONCE:
			if _reste <= 0.0:
				_frapper()
		Etat.FATIGUE:
			if _reste <= 0.0:
				_veiller(float(reglages["repos_s"]))


## Secondes avant la fin de ce qu'il fait.
func reste() -> float:
	return _reste


## Le tour de ce que touche une attaque, d'où il est et comme il est tourné.
func tours(genre: String) -> Array[PackedVector2Array]:
	var fiche: Dictionary = reglages["attaques"][genre]
	var sol: Vector3 = _ile.sol()
	var devant := Vector2(sin(_ile.cap()), cos(_ile.cap()))
	var gueule := Vector2(sol.x, sol.z) + devant * float(fiche["depuis_m"])
	var tour := PackedVector2Array([gueule])
	var ouvert := deg_to_rad(float(fiche["demi_angle"]))
	for i in TRANCHES + 1:
		tour.append(gueule + devant.rotated(lerpf(-ouvert, ouvert, float(i) / TRANCHES)) * float(fiche["rayon_m"]))
	return [tour]


func dans(menaces: Array[PackedVector2Array], point: Vector3) -> bool:
	return menaces.any(func(tour: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), tour))


## Vrai là où le coup annoncé blessera.
func menace(point: Vector3) -> bool:
	return dans(zones, point)


## Le coup annoncé ne partira pas.
func effacer() -> void:
	zones = []
	for dessin in _dessins:
		dessin.queue_free()
	_dessins.clear()


# Mort, ou tombé de l'île : il l'attend, et lui laisse le temps de revenir.
func _attendre_le_heros() -> void:
	effacer()
	_veiller(float(reglages["premiere_s"]))


func _veiller(duree: float) -> void:
	if etat != Etat.VEILLE or _pietine:
		_dragon.se_camper()
	_s_arreter()
	etat = Etat.VEILLE
	_reste = duree


func _s_arreter() -> void:
	_allure = 0.0
	_pietine = false


# Sans à-coup : il prend son élan, et ralentit en arrivant face au héros.
func _se_tourner(delta: float) -> void:
	var vers: Vector3 = _joueur.global_position - _ile.sol()
	var vite := deg_to_rad(float(reglages["tourne_deg_s"]))
	var voulue := 0.0
	if Vector2(vers.x, vers.z).length() > 1.0:  # sous son ventre, il ne tourne pas sur lui-même
		voulue = clampf(angle_difference(_ile.cap(), atan2(vers.x, vers.z)) * 4.0, -vite, vite)
	_allure = move_toward(_allure, voulue, vite * 3.0 * delta)
	_ile.tourner(_allure * delta)
	var pietine := absf(_allure) > vite * (0.1 if _pietine else 0.3)
	if pietine and not _pietine:
		_dragon.pietiner()
	elif _pietine and not pietine:
		_dragon.se_camper()
	_pietine = pietine


# Il ne mord pas dans le vide : le héros doit être devant sa gueule.
func _choisir() -> void:
	for genre: String in reglages["attaques"]:
		var menaces := tours(genre)
		if dans(menaces, _joueur.global_position):
			_annoncer(genre, menaces)
			return


func _annoncer(genre: String, menaces: Array[PackedVector2Array]) -> void:
	_s_arreter()
	_genre = genre
	zones = menaces
	etat = Etat.ANNONCE
	_reste = float(_fiche()["annonce_s"])
	for tour in zones:
		_dessiner(tour)
	_dragon.mordre(_reste)
	_combat._attaques._jouer_son("dragon_impact", _dragon.pointe("museau"))
	_combat._raconter_l_annonce(_fiche()["nom"])
	_combat.geste_commence.emit(_fiche()["nom"])


func _frapper() -> void:
	var fiche := _fiche()
	var atteint := menace(_joueur.global_position) and not Styles.saute_par_dessus(_joueur)
	CoupEvite.juger(get_tree(), menace, _combat.cible, fiche["nom"])
	var gueule: Vector3 = _dragon.pointe("museau")
	_combat._attaques._jouer_son("choc", gueule)
	Effets.poussiere_ronde(_poser_un_repere(Vector3(gueule.x, _ile.sol().y, gueule.z), 2.0), 0.5, float(fiche["rayon_m"]), 1.5)
	effacer()
	etat = Etat.FATIGUE
	_reste = float(fiche["fatigue_s"])
	_dragon.s_essouffler()
	_combat._noter("%s, héros %s" % [fiche["nom"], "touché" if atteint else "manqué"])
	if not atteint:
		return
	# Une part de sa vie, sans compter l'armure : la même pour les trois styles.
	var part := minf(float(fiche["part_de_vie"]) * _combat.force, float(reglages["part_max"]))
	var vitales := _joueur.get_node("StatsVitales")
	var avant: int = vitales.pv_courants
	_combat.annoncer_attaque(fiche["nom"])
	_joueur.get_node("CombatJoueur").recevoir_part_de_vie(part, "%s %s" % [fiche["nom"], _combat.de_lui])
	_combat.coup_porte.emit(fiche["nom"], avant - vitales.pv_courants)


func _fiche() -> Dictionary:
	return reglages["attaques"][_genre]


func _dessiner(tour: PackedVector2Array) -> void:
	var milieu := Vector2.ZERO
	for point in tour:
		milieu += point / tour.size()
	var sol: float = _ile.sol().y
	var repere := _poser_un_repere(Vector3(milieu.x, sol, milieu.y))
	_dessins.append(repere)
	var bord := PackedVector3Array()
	for point in tour:
		bord.append(Vector3(point.x, sol, point.y))
	Effets.contour(repere, Transform3D(Basis.IDENTITY, -repere.global_position) * bord, ROUGE)
	Effets.lisere(repere, bord, LISERE_M, Color(ROUGE, 0.9))


# Un point fixe de l'île, d'où part un effet. [param duree] : il s'en va seul.
func _poser_un_repere(ou: Vector3, duree := 0.0) -> Node3D:
	var repere := Node3D.new()
	repere.name = "ZoneDragon"
	repere.top_level = true
	add_child(repere, true)
	repere.global_position = ou
	if duree > 0.0:
		get_tree().create_timer(duree, false, true).timeout.connect(repere.queue_free)
	return repere
