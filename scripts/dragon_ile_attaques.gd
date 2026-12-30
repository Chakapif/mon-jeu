extends Node
## =============================================================================
## dragon_ile_attaques.gd — Ce que fait le dragon vert une fois posé sur l'île
## =============================================================================
## Posé par dragon_ile.gd. Toujours le même rythme, une attaque à la fois : il se tourne
## lentement vers le héros, se fige dès que la zone paraît, frappe, puis reste fatigué.
## Et toujours le même ordre, celui de data/dragon_ile.json : mâchoire, souffle, boules de
## feu. Il passe celle qui n'atteindrait pas le héros ; les boules l'atteignent partout.
## tours() est le seul endroit qui donne la forme d'une attaque : ce qui se dessine et ce
## qui blesse viennent de là. Le héros doit pouvoir en sortir à temps sans quitter l'île :
## test_dragon_machoire.gd le calcule pour chaque attaque de data/dragon_ile.json.

const Effets := preload("res://scripts/effets_danger.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Feu := preload("res://scripts/dragon_ile_feu.gd")
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)  # comme les gardiens et la Brute
const LISERE_M := 0.3
const TRANCHES := 16  # d'un bord à l'autre d'un éventail
const COTES := 28     # le tour d'un rond
const TIRAGES := 200  # essais pour placer les ronds

enum Etat { VEILLE, ANNONCE, FRAPPE, FATIGUE }

var reglages: Dictionary
var etat := Etat.VEILLE
## L'attaque en cours, ou la dernière.
var genre := ""
## Le rang de celle qu'il essaiera d'abord.
var prochaine := 0
## Le tour de chaque zone annoncée, vu de dessus ; vide : rien ne menace.
var zones: Array[PackedVector2Array] = []
var tirage := RandomNumberGenerator.new()

var _ile: Node       # dragon_ile.gd
var _dragon: Path3D
var _combat: Node    # dragon_combat.gd
var _joueur: CharacterBody3D
var _feu: Feu
var _reste := 0.0    # secondes dans cet état ; entre deux boules, avant la suivante
var _allure := 0.0   # radians par seconde
var _pietine := false
var _touche := false # cette attaque a touché le héros
var _pris := 0.0     # la part de sa vie qu'elle lui a prise
var _crachees := 0
var _dessins: Array[Node3D] = []  # un par zone
var _boules := []                 # celle qui tombe sur chaque zone, ou null


func _init(ile: Node, dragon: Path3D) -> void:
	name = "AttaquesAuSol"
	_ile = ile
	_dragon = dragon
	reglages = ile.reglages["combat"]
	_reste = float(reglages["premiere_s"])
	tirage.randomize()


func _ready() -> void:
	_combat = _ile.get_parent()
	_feu = Feu.new(_combat._attaques._jouer_son)
	add_child(_feu)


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
			_lancer_les_boules()
			if _reste <= 0.0:
				_commencer_a_frapper()
				_frapper()
		Etat.FRAPPE:
			_lancer_les_boules()
			_frapper()
		Etat.FATIGUE:
			if _reste <= 0.0:
				_veiller(float(reglages["repos_s"]))


## Secondes avant la fin de ce qu'il fait.
func reste() -> float:
	return _reste


## Le tour de ce que touche une attaque, d'où il est et comme il est tourné. Un éventail
## devant sa gueule ou, pour une fiche qui a un « nombre », des ronds autour du héros.
func tours(voulu: String) -> Array[PackedVector2Array]:
	var fiche: Dictionary = reglages["attaques"][voulu]
	return _ronds(fiche) if fiche.has("nombre") else _eventail(fiche)


func dans(menaces: Array[PackedVector2Array], point: Vector3) -> bool:
	return menaces.any(func(tour: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), tour))


## Vrai là où le coup annoncé blessera.
func menace(point: Vector3) -> bool:
	return dans(zones, point)


## Le coup annoncé ne partira pas.
func effacer() -> void:
	_retirer_les_zones()
	_feu.eteindre()


func _eventail(fiche: Dictionary) -> Array[PackedVector2Array]:
	var devant := _devant()
	var gueule := _au_milieu() + devant * float(fiche["depuis_m"])
	var tour := PackedVector2Array([gueule])
	var ouvert := deg_to_rad(float(fiche["demi_angle"]))
	for i in TRANCHES + 1:
		tour.append(gueule + devant.rotated(lerpf(-ouvert, ouvert, float(i) / TRANCHES)) * float(fiche["rayon_m"]))
	return [tour]


# Le premier sous le héros, les autres au hasard autour de lui, jamais l'un sur l'autre.
# Aucun ne dépasse de l'île : au ras du vide, le sien glisse vers elle sans le lâcher, et les
# autres s'écartent un peu plus s'il le faut.
func _ronds(fiche: Dictionary) -> Array[PackedVector2Array]:
	var rayon := float(fiche["rayon_m"])
	var ile := _au_milieu()
	var loin: float = _ile.rayon() - rayon
	var heros := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var milieux := [ile + (heros - ile).limit_length(loin)]
	for essai in TIRAGES:
		if milieux.size() >= int(fiche["nombre"]):
			break
		var ici: Vector2 = milieux[0] + Vector2.from_angle(tirage.randf() * TAU) \
				* tirage.randf_range(float(fiche["ecart_min_m"]), float(fiche["ecart_max_m"]) * (1.0 + float(essai) / TIRAGES))
		if ici.distance_to(ile) <= loin and milieux.all(func(autre: Vector2) -> bool:
				return ici.distance_to(autre) >= float(fiche["ecart_min_m"])):
			milieux.append(ici)
	var ronds: Array[PackedVector2Array] = []
	for milieu: Vector2 in milieux:
		var tour := PackedVector2Array()
		for i in COTES:
			tour.append(milieu + Vector2.from_angle(TAU * i / COTES) * rayon)
		ronds.append(tour)
	return ronds


func _au_milieu() -> Vector2:
	var sol: Vector3 = _ile.sol()
	return Vector2(sol.x, sol.z)


func _devant() -> Vector2:
	return Vector2(sin(_ile.cap()), cos(_ile.cap()))


# Mort, ou tombé de l'île : il l'attend, et lui laisse le temps de revenir.
func _attendre_le_heros() -> void:
	effacer()
	prochaine = 0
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


# Il ne frappe pas dans le vide : le héros est dans la zone quand elle paraît.
func _choisir() -> void:
	var genres: Array = reglages["attaques"].keys()
	for i in genres.size():
		var rang := (prochaine + i) % genres.size()
		var menaces := tours(genres[rang])
		if dans(menaces, _joueur.global_position):
			prochaine = (rang + 1) % genres.size()
			_annoncer(genres[rang], menaces)
			return


func _annoncer(voulu: String, menaces: Array[PackedVector2Array]) -> void:
	_s_arreter()
	genre = voulu
	zones = menaces
	etat = Etat.ANNONCE
	_reste = float(_fiche()["annonce_s"])
	_touche = false
	_pris = 0.0
	_crachees = 0
	for tour in zones:
		_dessiner(tour)
		_boules.append(null)
	_dragon.menacer(_fiche()["geste"], _reste)
	_combat._attaques._jouer_son("dragon_impact", _dragon.pointe("museau"))
	_combat._raconter_l_annonce(_fiche()["nom"])
	_combat.geste_commence.emit(_fiche()["nom"])


# Pendant l'annonce, elles montent de sa gueule. Chacune retombe à la fin de la sienne.
func _lancer_les_boules() -> void:
	var fiche := _fiche()
	if not fiche.has("nombre"):
		return
	while etat == Etat.ANNONCE and _crachees < int(fiche["nombre"]) \
			and 1.0 - _reste / float(fiche["annonce_s"]) >= _dragon.quand_crache(_crachees):
		_crachees += 1
		_feu.cracher(_dragon.pointe("museau"), Vector3(_devant().x, 0.0, _devant().y))
	for i in zones.size():
		var dans_s := _reste + i * float(fiche["entre_s"])
		if _boules[i] == null and dans_s <= Feu.CHUTE:
			_boules[i] = _feu.tomber(_centre(zones[i]), maxf(dans_s, 0.01))


func _commencer_a_frapper() -> void:
	etat = Etat.FRAPPE
	var fiche := _fiche()
	if fiche.has("nombre"):
		_reste = 0.0
		_dragon.se_camper()
	elif fiche.has("dure_s"):
		_reste = float(fiche["dure_s"])
		var devant := Vector3(_devant().x, 0.0, _devant().y)
		_dragon.bruler()
		_feu.souffler(_ile.sol() + devant * float(fiche["depuis_m"]), _dragon.pointe("museau"), devant,
			float(fiche["rayon_m"]), float(fiche["demi_angle"]), _reste)


# La mâchoire frappe une fois, le souffle brûle « dure_s », les boules tombent une à une,
# toutes les « entre_s ».
func _frapper() -> void:
	var fiche := _fiche()
	if fiche.has("nombre"):
		while _reste <= 0.0 and not zones.is_empty():
			_reste += float(fiche["entre_s"])
			_exploser()
		if not zones.is_empty():
			return
	else:
		if not _touche:
			_toucher(zones)
		if _reste > 0.0:
			return
		if not fiche.has("dure_s"):
			_mordre()
	_retirer_les_zones()
	_combat._noter("%s, héros %s" % [fiche["nom"], "touché" if _touche else "manqué"])
	etat = Etat.FATIGUE
	_reste = float(fiche["fatigue_s"])
	_dragon.s_essouffler()


func _mordre() -> void:
	var gueule: Vector3 = _dragon.pointe("museau")
	_combat._attaques._jouer_son("choc", gueule)
	Effets.poussiere_ronde(_poser_un_repere(Vector3(gueule.x, _ile.sol().y, gueule.z), 2.0), 0.5, float(_fiche()["rayon_m"]), 1.5)


# La boule suivante touche le sol : son rond s'efface.
func _exploser() -> void:
	var rond: Array[PackedVector2Array] = [zones.pop_front()]
	_dessins.pop_front().queue_free()
	var boule: Node3D = _boules.pop_front()
	if boule != null:
		boule.queue_free()
	_feu.exploser(_centre(rond[0]), float(_fiche()["rayon_m"]))
	_toucher(rond)


# Une part de sa vie, sans compter l'armure : la même pour les trois styles. Une attaque
# entière ne prend jamais plus de « part_max », même s'il reste sous plusieurs boules.
func _toucher(ici: Array[PackedVector2Array]) -> void:
	var fiche := _fiche()
	CoupEvite.juger(get_tree(), func(point: Vector3) -> bool: return dans(ici, point), _combat.cible, fiche["nom"])
	if not dans(ici, _joueur.global_position) or Styles.saute_par_dessus(_joueur):
		return
	_touche = true
	var part := minf(float(fiche["part_de_vie"]) * _combat.force, float(reglages["part_max"]) - _pris)
	if part < 0.001:
		return
	var vitales := _joueur.get_node("StatsVitales")
	var avant: int = vitales.pv_courants
	_combat.annoncer_attaque(fiche["nom"])
	_joueur.get_node("CombatJoueur").recevoir_part_de_vie(part, "%s %s" % [fiche["nom"], _combat.de_lui])
	var perdus: int = avant - vitales.pv_courants
	_pris += float(perdus) / vitales.pv_max
	_combat.coup_porte.emit(fiche["nom"], perdus)


func _fiche() -> Dictionary:
	return reglages["attaques"][genre]


func _retirer_les_zones() -> void:
	zones = []
	_boules.clear()
	for dessin in _dessins:
		dessin.queue_free()
	_dessins.clear()


# Le milieu d'un tour, sur l'herbe.
func _centre(tour: PackedVector2Array) -> Vector3:
	var milieu := Vector2.ZERO
	for point in tour:
		milieu += point / tour.size()
	return Vector3(milieu.x, _ile.sol().y, milieu.y)


func _dessiner(tour: PackedVector2Array) -> void:
	var repere := _poser_un_repere(_centre(tour))
	_dessins.append(repere)
	var bord := PackedVector3Array()
	for point in tour:
		bord.append(Vector3(point.x, repere.global_position.y, point.y))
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
