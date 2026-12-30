extends Node
## =============================================================================
## foule_qui_presse.gd — La foule agrippe le héros, le renverse et devient féroce
## =============================================================================
## Système « foule_qui_presse », créé par vagues_chateau.gd. Seuls comptent les ennemis de
## la vague qui en veulent au héros, debout, à sa hauteur. Ni ceux qui marchent vers la
## porte, ni les sonnés, ni les trolls. Un archer fait nombre, sans tenir ni encercler.
##   3 collés l'agrippent : il est deux fois plus lent ;
##   6 en cercle, sans ouverture, le renversent, après une alerte ;
##   8 autour de lui deviennent féroces : ils courent et frappent plus vite.
## Un sort des touches 2 à 6 le libère, sans les écarter : à lui de sortir. La touche 5 le
## relève. Rien ici ne se voit ni ne s'entend : les signaux disent chaque moment, et
## foule_signes.gd les montre. Réglages : assauts.json, « foule_qui_presse ».

## Ceux-là le collent : agrippé dans [param dans_s], sauf si agrippement_evite vient avant.
signal bientot_agrippe(ennemis: Array, dans_s: float)
signal agrippement_evite
signal agrippe(ennemis: Array)
## [param par_un_sort] : faux s'ils ne sont plus assez, ou si autre chose le protège.
signal libere(par_un_sort: bool)
## Le cercle est fermé : renversé dans [param dans_s], sauf si alerte_finie vient avant.
signal alerte(ennemis: Array, dans_s: float)
signal alerte_finie
signal renverse(combien: int, a_terre_s: float)
## [param ennemis] : ceux qui reculent. Vide s'il est mort au sol ou si la vague est finie.
signal releve(ennemis: Array)
signal feroce(combien: int)
signal calme

const Assaut := preload("res://scripts/assaut.gd")
const Danger := preload("res://scripts/danger_des_vagues.gd")
const CoupDeBrute := preload("res://scripts/coup_de_brute.gd")
const Elephant := preload("res://scripts/elephant.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const COMPTE_TOUTES_LES_S := 0.1

var _vagues: Node3D
var _heros: CharacterBody3D
var _combat: Node

var _compte_dans := 0.0
var _autour := 0
var _cercle: Array[Node3D] = []
var _trou := TAU
var _colles: Array[Node3D] = []
var _a_une_sortie := false
var _gros_coup := false       # une masse levée sur lui, ou un grand troll qui charge

var _tenu := false
var _colle_depuis := 0.0
var _lache_depuis := 0.0
var _encercle_depuis := 0.0
var _en_alerte := false
var _chute_dans := 0.0
var _au_sol := false
var _enrages := false
var _calmes := {}             # ennemi féroce -> sa course et sa cadence d'avant

var _sans_prise := 0.0        # secondes où ni l'agrippement ni le cercle ne comptent
var _sans_agripper := 0.0
var _sans_renverser := 0.0
var _souffle := 0.0           # secondes où personne ne frappe
var _sommet := 0.0            # le plus haut depuis qu'il a quitté le sol
var _en_elan := false


func _init(vagues: Node3D, heros: CharacterBody3D) -> void:
	name = "FouleQuiPresse"
	_vagues = vagues
	_heros = heros


func _ready() -> void:
	_combat = _heros.get_node("CombatJoueur")
	_combat.capacite_lancee.connect(_sur_capacite)
	Etourdissement.preparer.call_deferred(_heros)


static func reglages() -> Dictionary:
	return Assaut.reglages()["foule_qui_presse"]


# --- Ce que les vagues demandent -------------------------------------------------------

## Vrai si ses coups suivent la force de la foule : ni archer, ni troll, ni un ennemi venu
## d'ailleurs que de la vague.
func compte(ennemi: Node3D) -> bool:
	return ennemi in _vagues._vivants and ennemi.attaque.is_empty() and not _trop_gros(ennemi)


func au_contact() -> int:
	return _colles.size()


func autour() -> int:
	return _autour


## Par combien ils frappent plus souvent.
func rythme() -> float:
	return float(reglages()["feroce"]["rythme"]) if _enrages else 1.0


## Secondes entre deux coups de la foule : chacun à son rythme, jamais deux au même instant.
func espacement() -> float:
	return Danger.CADENCE / rythme() / maxi(au_contact(), int(Danger.reglages()["attaquants"])) * 0.9


func laisse_frapper() -> bool:
	if _souffle > 0.0:
		return false
	var garde := float(reglages()["renverse"]["vie_gardee"])
	return not _au_sol or garde == 0.0 or _combat.stats.pv_courants > garde * _combat.stats.pv_max


## Un héros à terre ne pourrait pas sortir de la zone rouge, ni s'écarter d'une charge.
func laisse_lever_une_masse() -> bool:
	return not _au_sol


func est_agrippe() -> bool:
	return _tenu


func en_alerte() -> bool:
	return _en_alerte


## Encore vrai au moment où il meurt au sol : la cause de sa mort peut le dire.
func a_terre() -> bool:
	return _au_sol


func est_feroce() -> bool:
	return _enrages


## Ceux dont la course et les coups sont plus vifs en ce moment : ce sont les clés.
func feroces() -> Dictionary:
	return _calmes


## Ceux qui l'attrapent ou le tiennent. Personne quand il est libre.
func qui_le_tient() -> Array:
	return _colles if _tenu or _colle_depuis > 0.0 else []


## Ceux qui lui en veulent, à moins de « autour_m ».
func presents() -> Array:
	return _vagues._vivants.filter(func(ennemi: Node3D) -> bool:
		return not _trop_gros(ennemi) and _en_veut_au_heros(ennemi) \
			and ennemi.global_position.distance_to(_heros.global_position) < float(reglages()["autour_m"]))


## Il est mort, ou la vague est finie : plus rien ne presse, et tout est rendu.
func oublier() -> void:
	_autour = 0
	_cercle.clear()
	_colles.clear()
	_trou = TAU
	_gros_coup = false
	_desserrer()
	if _au_sol:
		_au_sol = false
		releve.emit([])
	_se_calmer()
	_sans_prise = 0.0
	_sans_agripper = 0.0
	_sans_renverser = 0.0
	_souffle = 0.0
	_sommet = _heros.global_position.y


# --- À chaque image ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _vagues.en_cours() or not _combat.est_vivant():
		oublier()
		return
	_sans_prise = maxf(_sans_prise - delta, 0.0)
	_sans_agripper = maxf(_sans_agripper - delta, 0.0)
	_sans_renverser = maxf(_sans_renverser - delta, 0.0)
	_souffle = maxf(_souffle - delta, 0.0)
	_compte_dans -= delta
	if _compte_dans <= 0.0:
		_compte_dans += COMPTE_TOUTES_LES_S
		_compter()
		_suivre_la_ferocite()
	_suivre_ses_elans()
	if _au_sol:
		if not Etourdissement.est_etourdi(_heros):
			_se_relever()
		return
	if _insaisissable():
		_sans_prise = maxf(_sans_prise, float(reglages()["apres_une_protection_s"]))
	if _sans_prise > 0.0 or not _a_une_sortie:
		_desserrer()
	elif _gros_coup:
		_oublier_les_colles()
		_liberer(false)
		_finir_l_alerte()  # elle reprendra en entier, une fois le coup passé
	else:
		_suivre_l_agrippement(delta)
		_suivre_le_cercle(delta)


func _compter() -> void:
	var fiche := reglages()
	var ici := _heros.global_position
	var angles: Array[float] = []
	_autour = 0
	_gros_coup = false
	_cercle.clear()
	_colles.clear()
	for ennemi: Node3D in _vagues._vivants:
		if _trop_gros(ennemi):
			_gros_coup = _gros_coup or _menace(ennemi, ici)
			continue
		var vers := ennemi.global_position - ici
		if not _en_veut_au_heros(ennemi) or absf(vers.y) >= float(fiche["hauteur_m"]):
			continue
		var a_plat := Vector2(vers.x, vers.z)
		var distance := a_plat.length()
		if distance < float(fiche["autour_m"]):
			_autour += 1
		if not ennemi.attaque.is_empty():
			continue
		if distance < float(fiche["cercle_m"]):
			_cercle.append(ennemi)
			angles.append(a_plat.angle())
		if distance < float(fiche["contact_m"]):
			_colles.append(ennemi)
	_trou = plus_grand_trou(angles)
	var barre: Array = _combat._barre()
	_a_une_sortie = fiche["sorties"].any(func(case: float) -> bool: return int(case) < barre.size() and barre[int(case)] != "")


## Le plus grand trou dans le cercle, en radians : un tour entier s'ils sont moins de deux.
static func plus_grand_trou(angles: Array[float]) -> float:
	if angles.size() < 2:
		return TAU
	angles.sort()
	var trou: float = angles[0] + TAU - angles[-1]
	for i in range(1, angles.size()):
		trou = maxf(trou, angles[i] - angles[i - 1])
	return trou


static func _en_veut_au_heros(ennemi: Node3D) -> bool:
	return ennemi.etat == ennemi.Etat.POURSUITE or ennemi.etat == ennemi.Etat.ATTAQUE


static func _trop_gros(ennemi: Node3D) -> bool:
	return ennemi.marche.chasseur or not ennemi.repoussable()


# Un coup qu'il faut pouvoir éviter : la foule ne le tient pas dessous.
static func _menace(gros: Node3D, ici: Vector3) -> bool:
	if gros is Elephant:
		return gros.charge == Elephant.Charge.ANNONCE or gros.charge == Elephant.Charge.COURSE
	return gros.coup_leve is CoupDeBrute and gros.coup_leve.leve() and gros.coup_leve.touche(ici)


# Bouclier, bulle, esquive, charge, coup ultime, ou déjà étourdi par autre chose.
func _insaisissable() -> bool:
	var pouvoirs: Node = _combat.pouvoirs
	return _combat.bouclier_leve() or _combat.protege() or Etourdissement.est_etourdi(_heros) \
		or pouvoirs != null and (pouvoirs.en_charge() or pouvoirs.ultime_en_cours() != "")


# Retombé de haut, ou au bout d'une charge : un moment pour s'y retrouver.
func _suivre_ses_elans() -> void:
	var haut := _heros.global_position.y
	var en_elan: bool = _combat.pouvoirs != null and _combat.pouvoirs.en_elan()
	if _en_elan and not en_elan or _heros.is_on_floor() and _sommet - haut >= float(reglages()["saut_des_m"]):
		_arriver()
	_en_elan = en_elan
	_sommet = haut if _heros.is_on_floor() else maxf(_sommet, haut)


func _arriver() -> void:
	_sans_prise = maxf(_sans_prise, float(reglages()["apres_un_saut_s"]))


# --- Agrippé -----------------------------------------------------------------------------

func _suivre_l_agrippement(delta: float) -> void:
	var fiche: Dictionary = reglages()["agrippe"]
	var assez := _colles.size() >= int(fiche["nombre"])
	if _tenu:
		_lache_depuis = 0.0 if assez else _lache_depuis + delta
		if _lache_depuis >= float(fiche["lache_s"]):
			_liberer(false)
	elif not assez or _sans_agripper > 0.0:
		_oublier_les_colles()
	else:
		if _colle_depuis == 0.0:
			bientot_agrippe.emit(_colles.duplicate(), float(fiche["apres_s"]))
		_colle_depuis += delta
		if _colle_depuis >= float(fiche["apres_s"]):
			_agripper()


func _agripper() -> void:
	_tenu = true
	_colle_depuis = 0.0
	_lache_depuis = 0.0
	_combat.allure_dans_la_foule = float(reglages()["agrippe"]["vitesse"])
	agrippe.emit(_colles.duplicate())


func _liberer(par_un_sort: bool) -> void:
	if not _tenu:
		return
	var fiche: Dictionary = reglages()["agrippe"]
	_sans_agripper = float(fiche["repit_s"])
	# À 0, rien ne les touche : leurs coups déjà partis arrivent quand même.
	var recul := float(fiche["recul_par_un_sort_m" if par_un_sort else "recul_m"])
	if recul > 0.0:
		for ennemi in _colles:
			_faire_reculer(ennemi, recul)
	_lacher(par_un_sort)


func _lacher(par_un_sort: bool) -> void:
	if not _tenu:
		return
	_tenu = false
	_combat.allure_dans_la_foule = 1.0
	libere.emit(par_un_sort)


func _oublier_les_colles() -> void:
	if _colle_depuis > 0.0:
		_colle_depuis = 0.0
		agrippement_evite.emit()


# Rien ne le tient ni ne l'encercle, et personne ne recule pour autant.
func _desserrer() -> void:
	_oublier_les_colles()
	_lacher(false)
	_finir_l_alerte()
	_encercle_depuis = 0.0


# Son coup parti est perdu, pas son tour : il revient frapper aussitôt, et ne l'oublie pas en
# chemin. Sans type, car une vague relancée a pu retirer cet ennemi depuis le dernier compte.
func _faire_reculer(ennemi: Variant, distance: float) -> void:
	if not is_instance_valid(ennemi) or not ennemi.est_vivant():
		return
	var vers: Vector3 = (ennemi.global_position - _heros.global_position) * Vector3(1, 0, 1)
	ennemi.repousser(vers if vers.length() > 0.01 else Vector3.FORWARD, distance)
	if ennemi._impact_dans >= 0.0:
		ennemi._impact_dans = -1.0
		ennemi._recharge = 0.0
	if _en_veut_au_heros(ennemi):
		ennemi.marche.frappe()


# --- Encerclé, renversé --------------------------------------------------------------------

func _suivre_le_cercle(delta: float) -> void:
	var fiche: Dictionary = reglages()["renverse"]
	if _cercle.size() < int(fiche["nombre"]) or _trou >= deg_to_rad(float(fiche["trou_max_degres"])):
		_encercle_depuis = maxf(_encercle_depuis - 2.0 * delta, 0.0)
		_finir_l_alerte()
		return
	if _en_alerte:
		_chute_dans -= delta
		if _chute_dans <= 0.0 and _heros.is_on_floor():
			_compter()  # une masse a pu se lever depuis le dernier compte
			if not _gros_coup:
				_renverser()
		return
	var apres := float(fiche["apres_s"][clampi(_vagues.numero, 1, fiche["apres_s"].size()) - 1])
	_encercle_depuis = minf(_encercle_depuis + delta, apres)
	if _encercle_depuis >= apres and _sans_renverser <= 0.0:
		_en_alerte = true
		_chute_dans = float(fiche["alerte_s"])
		alerte.emit(_cercle.duplicate(), _chute_dans)


func _finir_l_alerte() -> void:
	if _en_alerte:
		_en_alerte = false
		alerte_finie.emit()


func _renverser() -> void:
	var duree := float(reglages()["renverse"]["a_terre_s"])
	_en_alerte = false
	_encercle_depuis = 0.0
	_oublier_les_colles()
	_lacher(false)
	_au_sol = true
	Etourdissement.appliquer(_heros, duree, "Renversé")
	renverse.emit(_autour, duree)


# Le cercle s'ouvre : il a un moment pour partir.
func _se_relever() -> void:
	var fiche: Dictionary = reglages()["renverse"]
	_au_sol = false
	_souffle = float(fiche["releve_souffle_s"])
	_sans_prise = maxf(_sans_prise, _souffle)
	_sans_renverser = float(fiche["repit_s"])
	var pres: Array = _vagues._vivants.filter(func(ennemi: Node3D) -> bool:
		var vers := ennemi.global_position - _heros.global_position
		return not _trop_gros(ennemi) and Vector2(vers.x, vers.z).length() < float(fiche["releve_autour_m"]))
	for ennemi: Node3D in pres:
		_faire_reculer(ennemi, float(fiche["releve_recul_m"]))
	releve.emit(pres)


# --- Ses sorts -------------------------------------------------------------------------------

# Émis juste avant l'effet : un bond part donc à pleine vitesse.
func _sur_capacite(capacite: Dictionary) -> void:
	if _au_sol and not Etourdissement.est_etourdi(_heros):
		_se_relever()
	var barre: Array = _combat._barre()
	var case := barre.find(capacite["id"])
	if case < 0:
		case = barre.find(_combat._case_en_cours)  # une arme à distance change le sort de sa case
	if not reglages()["libere"].any(func(une: float) -> bool: return int(une) == case):
		return
	_oublier_les_colles()
	_finir_l_alerte()
	_encercle_depuis = 0.0
	_liberer(true)
	if capacite.get("effet", "") == "teleportation":
		_arriver()


# --- Féroces -----------------------------------------------------------------------------------

func _suivre_la_ferocite() -> void:
	var fiche: Dictionary = reglages()["feroce"]
	if _enrages and _autour <= int(fiche["calme_a"]):
		_se_calmer()
	elif not _enrages and _autour >= int(fiche["des"]):
		_enrages = true
		feroce.emit(_autour)
	if not _enrages:
		return
	for ennemi: Node3D in _vagues._vivants:
		if _en_veut_au_heros(ennemi) and not _calmes.has(ennemi) and not _trop_gros(ennemi):
			_calmes[ennemi] = [ennemi.marche.course, ennemi.cadence_attaque]
			var course: float = ennemi.marche.course
			_regler(ennemi, maxf(course, minf(course * float(fiche["vitesse"]), float(fiche["vitesse_max"]))),
				ennemi.cadence_attaque / float(fiche["rythme"]))


func _se_calmer() -> void:
	for ennemi in _calmes:
		if is_instance_valid(ennemi):
			_regler(ennemi, _calmes[ennemi][0], _calmes[ennemi][1])
	_calmes.clear()
	if _enrages:
		_enrages = false
		calme.emit()


# Sa foulée suit : sinon, ses pieds glisseraient.
static func _regler(ennemi: Node3D, course: float, cadence: float) -> void:
	ennemi.marche.course = course
	ennemi.cadence_attaque = cadence
	if _en_veut_au_heros(ennemi):
		ennemi.vitesse = course
	if ennemi.etat == ennemi.Etat.POURSUITE:
		ennemi._jouer(ennemi.anim_poursuite)
