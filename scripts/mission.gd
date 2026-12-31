extends RefCounted
## =============================================================================
## mission.gd — Un ennemi qui vise autre chose que le héros : un coffre, une porte, un allié
## =============================================================================
##     Mission.donner(ennemi, cible)            # il y va et la frappe
##     ennemi.marche.viser(autre_cible)         # il change d'avis
## [param cible] : tout ce qui porte une CibleDeMission (cible_de_mission.gd).
##
## Posée sur l'ennemi comme une route de vague (ennemi.gd, « marche » : même rôle et
## mêmes fonctions que marche_foule.gd). Il va à sa cible par la carte des chemins, enfonce
## la porte qui l'arrête, et la frappe à sa cadence. Un coup du héros, ou le héros tout
## près, le détourne ; il y revient ensuite. Cible détruite : la suivante, sinon le héros.
## Un ennemi au coup lourd (infernal.gd, « lever_le_coup ») se met d'abord bien en face, et
## une fois ses poings levés, rien ne le détourne.
## Réglages : data/missions.json ; "repere_m" et "rancune_s" peuvent changer par ennemi.

const Bulle := preload("res://scripts/bulle_monde.gd")
const Voisinage := preload("res://scripts/voisinage.gd")
const DONNEES := "res://scripts/bdd/data/missions.json"
const PAS := 0.8      # m : sans avoir bougé d'autant, il n'a pas avancé, même sur un chemin plus court
const DETOUR := 3.0   # m de plus à marcher : il a pris un autre chemin
const MARGE := 0.3  # m de plus que sa portée : il ne s'arrête pas juste trop loin

static var _lus := {}

var cible: Node3D
## Où aller quand la cible n'est plus là : Callable(ennemi) -> CibleDeMission ou null.
var suivante := Callable()
## (ennemi) -> bool : faux, il laisse le héros aux autres et reste à sa cible, même tout près.
## Un coup du héros le détourne quand même. Vide : il peut toujours.
var peut_poursuivre := Callable()
## Sa vitesse quand il poursuit le héros (m/s).
var course := 0.0
## Secondes passées sans se rapprocher de sa cible.
var coince := 0.0
## Ce qui l'écarte de ses voisins, en m/s (ennemi.gd) : rien, ils se traversent, sauf si ses
## réglages ont « serre_m », la distance qu'il garde en marchant.
var ecart := Vector3.ZERO
## Arrivé, il frappe sa cible. Un chasseur de vague (marche_foule.gd), lui, attend le héros.
var chasseur := false
var reglages: Dictionary

var _ennemi: CharacterBody3D
var _par_un_autre := false  # le coup en cours ne vient pas du héros
var _abandon_avant := 0.0  # sa distance d'abandon, à lui rendre
var _poursuit := false
var _rancune := 0.0
var _impact_dans := -1.0
var _recharge := 0.0
var _meilleur := INF
var _ici := Vector3.INF  # là où il était quand il a avancé pour la dernière fois


static func donner(ennemi: CharacterBody3D, vers: Node3D, a_lui := {}) -> RefCounted:
	var mission: RefCounted = (load("res://scripts/mission.gd") as GDScript).new()
	mission._ennemi = ennemi
	mission.cible = vers
	mission.course = ennemi.vitesse
	mission.reglages = _donnees().merged(a_lui, true)
	mission._abandon_avant = ennemi.distance_abandon
	ennemi.marche = mission
	ennemi.distance_abandon = 0.0  # il ne rentre pas à son poste : il va où on l'envoie
	return mission


## Fin de mission : il redevient un ennemi ordinaire, qui poursuit le héros.
static func retirer(ennemi: CharacterBody3D) -> void:
	if ennemi.marche == null:
		return
	if ennemi.etat == ennemi.Etat.MARCHE:
		ennemi._changer_etat(ennemi.Etat.POURSUITE)
	ennemi.vitesse = ennemi.marche.course
	ennemi.distance_abandon = ennemi.marche._abandon_avant
	ennemi.marche = null


static func _donnees() -> Dictionary:
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	return _lus


## La seule porte pour un coup donné par un autre que le héros : l'ennemi ne se retourne pas
## contre lui, ni critique ni chiffre à l'écran (coup_donne.gd est pour le héros), et une ligne
## au journal. [param de] : qui frappe ; [param avec] : avec quoi.
static func blesser(ennemi: CharacterBody3D, montant: int, de: String, avec: String) -> void:
	var debug := ennemi.get_node("/root/Debug")
	var avant: int = ennemi.personnage.obtenir_pv()
	var mission: RefCounted = ennemi.marche
	var en_mission := mission != null and "_par_un_autre" in mission
	if en_mission:
		mission._par_un_autre = true
	ennemi.subir_degats(montant)
	if en_mission:
		mission._par_un_autre = false
	debug.noter("combat", "%s blesse %s : %s, %d de vie en moins" % [
		de, debug.id_de(ennemi), avec, avant - ennemi.personnage.obtenir_pv()])


func viser(autre: Node3D) -> void:
	cible = autre
	_laisser_le_coup()
	_meilleur = INF
	coince = 0.0


# --- Ce que l'ennemi demande à sa route (ennemi.gd) ------------------------------------

## Vrai s'il s'occupe de sa cible, faux s'il s'occupe du héros. [param heros] : null quand
## il est mort ou hors d'atteinte. À appeler une fois par image.
func doit_marcher(heros: Node3D, delta: float) -> bool:
	_rancune = maxf(_rancune - delta, 0.0)
	_recharge = maxf(_recharge - delta, 0.0)
	if not tient(cible):
		viser(suivante.call(_ennemi) if suivante.is_valid() else null)
	if cible == null:
		_poursuit = true
		return false
	if heros == null:
		_poursuit = false
	else:
		var distance := Bulle.distance_a_plat(_ennemi.global_position, heros.global_position)
		var pres := distance <= float(reglages["repere_m"])
		if pres and not _poursuit and peut_poursuivre.is_valid() and not peut_poursuivre.call(_ennemi):
			pres = false
		_poursuit = pres or _rancune > 0.0 or _poursuit and distance <= float(reglages["lache_m"])
	if _poursuit and not (_lourd() and _impact_dans >= 0.0):
		_laisser_le_coup()
		coince = 0.0
		return false
	_compter_l_arret(delta)
	_frapper(delta)
	if reglages.has("serre_m"):
		ecart = Voisinage.poussee(_ennemi, minf(float(reglages["serre_m"]), Voisinage.CASE)).limit_length(1.0) * course * 0.4
	return cible != null  # son propre coup a pu détruire la dernière


func but() -> Vector3:
	return cible.bord(_ennemi.global_position)


func arrive() -> bool:
	if cible.has_method("en_place"):  # un mur se frappe d'une place précise
		return cible.en_place(_ennemi)
	return Bulle.distance_a_plat(_ennemi.global_position, but()) <= float(_ennemi.portee_attaque) + MARGE \
		and absf(but().y - _ennemi.global_position.y) < 2.0


func regard() -> Vector3:
	var vers := cible.global_position - _ennemi.global_position
	vers.y = 0.0
	return vers if vers.length() > 0.1 else Vector3.FORWARD


func allure() -> float:
	return course * float(reglages["part_d_allure"])


func restant() -> float:
	return Bulle.distance_a_plat(_ennemi.global_position, but())


## Un coup reçu : il se retourne contre le héros, même de loin.
func frappe() -> void:
	if _par_un_autre:
		return
	_rancune = float(reglages["rancune_s"])


## Le héros est mort : il reprend sa mission.
func oublier() -> void:
	_poursuit = false
	_rancune = 0.0


func en_poursuite() -> bool:
	return _poursuit


# --- Frapper ---------------------------------------------------------------------------

## Vrai si on peut encore la frapper. Sans type : une cible retirée du jeu ne passerait pas.
static func tient(vers) -> bool:
	return is_instance_valid(vers) and vers.is_inside_tree() and vers.est_debout()


# L'animation est jouée par l'ennemi, arrivé ; ici, la cadence et le coup.
func _frapper(delta: float) -> void:
	if not arrive():
		_laisser_le_coup()
		return
	if _impact_dans >= 0.0:
		_impact_dans -= delta
		if _impact_dans < 0.0:
			_porter_le_coup()
	elif _recharge <= 0.0 and (not _lourd() or _ennemi.fait_face(regard())):
		_recharge = float(_ennemi.cadence_attaque)
		_impact_dans = float(_ennemi.delai_impact)
		if _lourd():
			_ennemi.lever_le_coup()
		if cible.has_method("prevenir"):
			cible.prevenir(_ennemi, _impact_dans)


func _porter_le_coup() -> void:
	if _lourd():
		_ennemi.abattre_le_coup()
	else:
		_ennemi.coup_donne.emit()
	# Celui de l'infernal se compte en part de vie du héros : contre un coffre, c'est "degats".
	cible.recevoir(roundi(float(reglages["degats"]) * _ennemi.force) if reglages.has("degats") else int(_ennemi.degats), _ennemi)


func _lourd() -> bool:
	return _ennemi.has_method("lever_le_coup")


func _laisser_le_coup() -> void:
	if _impact_dans >= 0.0 and _lourd():
		_ennemi.laisser_le_coup()
	_impact_dans = -1.0


# Par son chemin : en faisant le tour du château vers une porte, il ne s'approche pas de sa
# cible à vol d'oiseau, et il avance pourtant.
func _reste_a_marcher() -> float:
	var route: PackedVector3Array = _ennemi._chemin
	var reste := 0.0
	var ici := _ennemi.global_position
	for i in range(_ennemi._point, route.size()):
		reste += Bulle.distance_a_plat(ici, route[i])
		ici = route[i]
	return maxf(reste, restant())


func _compter_l_arret(delta: float) -> void:
	var reste := _reste_a_marcher()
	var bouge := Bulle.distance_a_plat(_ennemi.global_position, _ici) > PAS
	if arrive() or reste < _meilleur - 1.0 and bouge or _ennemi._force_la_porte:  # elle finira par céder
		_meilleur = reste
		_ici = _ennemi.global_position
		coince = 0.0
		return
	coince += delta
	if reste > _meilleur + DETOUR:
		_meilleur = reste  # il a changé de chemin : c'est sur celui-là qu'il doit avancer
