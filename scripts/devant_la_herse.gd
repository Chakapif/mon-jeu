extends Node
## =============================================================================
## devant_la_herse.gd — Ce que fait un ennemi arrêté par la herse
## =============================================================================
## Posé par herse.gd, dans les gestes de l'ennemi (ennemi.gd, « gestes »). Tant qu'elle
## tient et que son but est de l'autre côté, il s'avance, se serre contre les autres et la
## frappe. Le héros à portée, ou dehors tout près : il s'occupe de lui, comme d'habitude.

const NOM := "DevantLaHerse"
const Voisinage := preload("res://scripts/voisinage.gd")
const Calques := preload("res://scripts/calques.gd")
const CoupDeBrute := preload("res://scripts/coup_de_brute.gd")
const SERRE_M := 1.0        # en dessous, deux ennemis se poussent
const POUSSEE := 5.0        # il s'arrête derrière celui de devant, à 0,8 m
const SANS_AVANCER_S := 0.4

var _ennemi: CharacterBody3D
var _herse: Node3D
var _tenu := false
var _plante := false
var _au_plus_pres := INF
var _pietine := 0.0      # secondes sans se rapprocher
var _patience := 0.0     # secondes avant d'essayer d'avancer encore
var _impact := -1.0
var _vise := false       # la hache levée de la Brute est pour la herse


func _init(ennemi: CharacterBody3D, herse: Node3D) -> void:
	name = NOM
	_ennemi = ennemi
	_herse = herse


func _ready() -> void:
	_ennemi.gestes.append(self)
	_ennemi.coup_donne.connect(func() -> void:
		if _vise:
			_herse.casser())
	_barrer()  # un archer qui saute de son éléphant n'appelle tenir() qu'une fois au sol


# Vrai si elle l'arrête.
func _barrer() -> bool:
	var barre: bool = _herse.baissee() and _herse.dehors(_ennemi.global_position)
	_ennemi.collision_mask = _ennemi.collision_mask | Calques.HERSE if barre else _ennemi.collision_mask & ~Calques.HERSE
	return barre


func tenir(delta: float) -> bool:
	var barre := _barrer()
	if _ennemi.coup_leve != null and _ennemi.coup_leve.leve():
		return false  # la hache est en l'air : elle retombe d'elle-même
	_vise = false
	# Arrêté par la herse, il n'est pas coincé : vagues_chateau.gd l'enverrait dans la cour.
	if barre and _ennemi.marche != null and _ennemi.marche.a_la_porte():
		_ennemi.marche.coince = 0.0
	if not barre or not _doit_attendre():
		_lacher()
		return false
	_tenir(delta)
	return true


# Un coup du héros le fait broncher comme d'habitude.
func tient() -> bool:
	return false


func annuler() -> bool:
	_impact = -1.0
	return false


func _doit_attendre() -> bool:
	if _ennemi.etat == _ennemi.Etat.MORT or _ennemi.etat == _ennemi.Etat.TOUCHE or _ennemi.danse() or _ennemi._impact_dans >= 0.0:
		return false
	if _herse.distance(_ennemi.global_position) > float(_herse.reglages["attend_m"]) + (2.0 if _tenu else 0.0):
		return false
	_ennemi._trouver_sa_cible()
	var heros: Node3D = _ennemi._cible
	var marche = _ennemi.marche
	if heros == null or not _ennemi._cible_vivante() or _ennemi._hors_d_atteinte():
		return marche != null
	var ecart := heros.global_position - _ennemi.global_position
	var loin := Vector2(ecart.x, ecart.z).length()
	if _herse.dans_la_cour(heros.global_position):
		if loin <= _ennemi.portee_attaque and absf(ecart.y) < 2.0 and (_ennemi.attaque.is_empty() or _ennemi._voit_sa_cible()):
			return false  # il le frappe à travers les barreaux
		return marche != null or _ennemi.etat == _ennemi.Etat.POURSUITE or _ennemi.etat == _ennemi.Etat.ATTAQUE
	return marche != null and not marche.en_poursuite() \
		and loin > float(marche.reglages()["repere_tetu_m" if marche.tetu else "repere_m"])


func _lacher() -> void:
	if not _tenu:
		return
	_tenu = false
	_plante = false
	_impact = -1.0
	_ennemi._chemin_perime_dans = 0.0
	if _ennemi.marche != null and not _ennemi.marche.en_poursuite():
		_ennemi.marche.reprendre_au_plus_pres()
	if _ennemi.etat == _ennemi.Etat.MARCHE or _ennemi.etat == _ennemi.Etat.POURSUITE:
		_ennemi._jouer(_ennemi.anim_poursuite)


func _tenir(delta: float) -> void:
	if not _tenu:
		_tenu = true
		_au_plus_pres = INF
		_pietine = 0.0
	var en_route: bool = _ennemi.marche != null and not _ennemi.marche.en_poursuite()
	_ennemi._changer_etat(_ennemi.Etat.MARCHE if en_route else _ennemi.Etat.POURSUITE)
	_ennemi.lecteur.active = true
	_ennemi.velocity = Vector3(0.0, 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta, 0.0)
	var distance: float = _herse.distance(_ennemi.global_position)
	if _plante:
		_rester(delta, distance)
	else:
		_s_approcher(delta, distance)
	_ennemi.move_and_slide()


func _s_approcher(delta: float, distance: float) -> void:
	var pas := _vers_la_herse()
	_ennemi.velocity.x = pas.x
	_ennemi.velocity.z = pas.z
	if pas.length() > 0.5:
		_ennemi._regarder(pas)
	_pietine += delta
	if distance < _au_plus_pres - 0.2:
		_au_plus_pres = distance
		_pietine = 0.0
	if _pietine > SANS_AVANCER_S:
		_plante = true
		_patience = randf_range(0.8, 1.6)


func _rester(delta: float, distance: float) -> void:
	_ennemi._regarder(_herse.devant(_ennemi.global_position, 0.0) - _ennemi.global_position)
	if distance <= float(_herse.reglages["frappe_m"]):
		_frapper(delta)
		return
	_ennemi._jouer(_ennemi.anim_repos)
	_patience -= delta
	if _patience > 0.0:
		return
	_patience = randf_range(0.8, 1.6)
	if _vers_la_herse().length() > _allure() * 0.6:  # une place s'est libérée devant
		_plante = false
		_au_plus_pres = distance
		_pietine = 0.0
		_ennemi._jouer(_ennemi.anim_poursuite)


func _frapper(delta: float) -> void:
	if _est_une_brute():
		if _ennemi._recharge <= 0.0:
			_vise = true
			_ennemi._recharge = _ennemi.cadence_attaque
			_ennemi.coup_leve.lever(_herse.devant(_ennemi.global_position, 0.0) - _ennemi.global_position)
		return
	_herse.compter()
	if _impact >= 0.0:
		_impact -= delta
		if _impact < 0.0:
			_herse.recevoir_un_coup(_ennemi.global_position)
	elif _ennemi._recharge <= 0.0:
		_ennemi._recharge = _ennemi.cadence_attaque * randf_range(0.8, 1.2)  # pas tous ensemble
		_impact = _ennemi.delai_impact
		_ennemi._jouer(_ennemi.anim_attaque, true)
	elif not _ennemi.lecteur.is_playing():
		_ennemi._jouer(_ennemi.anim_repos)


# La Brute passe devant tout le monde.
func _vers_la_herse() -> Vector3:
	var vers: Vector3 = _herse.devant(_ennemi.global_position, 1.6 if _est_une_brute() else 0.9) - _ennemi.global_position
	vers = Vector3(vers.x, 0.0, vers.z).limit_length(1.0)
	if not _est_une_brute():
		vers += Voisinage.poussee(_ennemi, SERRE_M) * POUSSEE
	return vers.limit_length(1.0) * _allure()


# Un tireur de vague a aussi un coup levé (tir_de_vague.gd), mais il la frappe comme les
# autres : il ne tire que sur le héros.
func _est_une_brute() -> bool:
	return _ennemi.coup_leve is CoupDeBrute


func _allure() -> float:
	return minf(_ennemi.vitesse, 5.0)
