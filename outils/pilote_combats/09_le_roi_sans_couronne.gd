extends RefCounted
## =============================================================================
## 09_le_roi_sans_couronne.gd — Quête 9 pour le pilote de l'alpha : le tumulus, à l'arbalète
## =============================================================================
##   trone, toit, rocher  pris sur le chemin, jamais obligés (en_chemin.gd) : il va au tumulus
##   tumulus              y aller
##   roi                  manger s'il le faut, entrer, prendre la couronne et vaincre le roi
##   armee                manger, sortir, battre ceux qui se lèvent ; mal en point, il fuit à « fuite_m »
##   retour               rentrer dans la cour
## Le roi va où est sa couronne (roi.gd). L'idée est celle du pilote du test
## (scripts/lieux/tumulus/pilote_tumulus.gd), jouée de loin : la couronne sur un tombeau entier (F),
## il s'en écarte et tire dans le dos du roi qui vient l'écraser, puis pendant que l'arme est prise.
## Les gardes passent avant le roi qu'ils protègent. Plus de tombeau : la couronne lancée par-dessus
## lui (la touche du bouclier). « Trancher » se pare, le reste s'évite.
## Interface : debut, image, fin. Touches et souris seulement ; rien n'est écrit dans le jeu.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Defense := preload("res://outils/pilote_combats/defense.gd")
const Roi := preload("res://scripts/lieux/tumulus/roi.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")

const QUETE := "09_le_roi_sans_couronne"
const ETAPES := ["trone", "toit", "rocher", "tumulus", "roi", "armee", "retour"]
const ETAPE_MAX_S := 700.0
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "lancer_poignards", "coup_rapide"]
const MARGE_M := 0.7
const REACTION := 0.25
const PARE_A_S := 0.45       # avant l'impact
const ECART_M := 5.0         # du roi, pour tirer : hors de son coup, à portée de pas
const PRENDRE_M := 2.6
const FUIR_SOUS := 0.3
const CHERCHE_S := 90.0
const BIEN := 0.9            # la vie qu'il lui faut avant de prendre la couronne, ou de ressortir

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _mains
var _vivres
var _defense
var _porteur: Node
var _lieu: Node3D
var _cle := ""
var _id := ""
var _etape := {}
var _temps := 0.0
var _depart := 0.0
var _bas := 1.0
var _f_a := -100.0
var _jetee := false
var _vus := {}               # danger -> depuis quand il se voit
var _dedans := false         # il est entré dans la salle
var _rang := 0               # du couloir
var _coince_ici := Vector3.INF
var _coince_a := 0.0
var _coince := 0
var _fuit := false
var _seul_depuis := 0.0
var _dehors := false
var _dit := ""
var _faits := {}


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


func debut(pilote: SceneTree, etape: Dictionary) -> bool:
	_arbre = pilote
	_etape = etape
	_cle = _cle_de()
	_id = _cle.get_slice("/", 1)
	if not sait(_cle):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	_lieu = _tumulus()
	if _heros == null or _lieu == null:
		_noter("pas de héros ou pas de tumulus sur la carte")
		return false
	_mains = Mains.new(pilote, _heros)
	_mains.noter = noter
	_vivres = Vivres.new(_mains, pilote, _heros)
	_vivres.noter = noter
	_defense = Defense.new(_mains, _vivres, pilote, _heros)
	_depart = _temps
	_bas = 1.0
	_faits = {}
	_fuit = false
	_seul_depuis = _temps
	_rang = 0
	_dedans = _dans_la_salle(0.0)
	_noter("étape %s, à %.0f m du tumulus (« %s »)" % [_id, _a_plat(_lieu.global_position - _heros.global_position).length(), _lieu.etape])
	return true


func image(_pilote: SceneTree, _e: Dictionary) -> bool:
	if _cle_de() != _cle or not _vivant() or _temps - _depart > ETAPE_MAX_S or not is_instance_valid(_lieu):
		return false
	_temps += 1.0 / 60.0
	_bas = minf(_bas, _vie())
	match _id:
		"roi":
			_jouer_le_roi()
		"armee":
			_jouer_l_armee()
		"retour":
			if _dans_le_couloir():
				_sortir()
			elif not _defense.jouer():
				_marcher(_point(_etape["lieu"]))
		_:
			if not _defense.jouer():
				_marcher(_devant_la_porte())
	_mains.appliquer(1.0 / 60.0)
	return true


func fin(_pilote: SceneTree, _e: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	bilan = {"etape": _cle, "finie": _cle_de() != _cle, "mort": not _vivant(), "duree_s": roundi(_temps - _depart),
		"vie_au_plus_bas": roundi(_bas * 100.0), "bues": _vivres.bues, "abattus": _defense.abattus, "faits": _faits, "fuite": _fuit}
	if is_instance_valid(_lieu) and is_instance_valid(_lieu.roi):
		bilan["vie_du_roi"] = roundi(100.0 * _lieu.roi.personnage.obtenir_pv() / maxf(_lieu.roi.pv_max, 1.0))
	_noter("étape %s %s : %s" % [_id, "finie" if bilan["finie"] else "PAS finie", JSON.stringify(bilan)])


# --- Le roi ------------------------------------------------------------------------------------

func _jouer_le_roi() -> void:
	if _lieu.etape == "ouvert":
		return
	if not _lieu.engage:
		if _vivres.image(false):
			return
		if not _dans_la_salle(0.0) and _defense.jouer():
			return
		if _vivres.manger_si_il_faut(false, BIEN):
			return
		if not _dedans:
			_entrer()
			return
		_dire("il va prendre la couronne")
		_prendre_la_couronne()
		return
	var roi: Node = _lieu.cerveau
	if roi == null or not is_instance_valid(_lieu.roi):
		return
	if _porteur == null or not is_instance_valid(_porteur):
		_porteur = Porteur.de(_heros)
	_dire("le combat du roi, temps %d" % roi.acte)
	var presse := _esquiver(roi)
	if _vivres.image(true):
		return
	if presse:
		return
	var loin_de_lui := _a_plat(_lieu.roi.global_position - _heros.global_position).length()
	if _vus.is_empty() and _porteur.porte() == null and (roi.temps == Roi.Temps.COINCE and float(roi._reste) > 1.6 or loin_de_lui > 7.0) \
			and _mains.se_soigner():
		return
	_vivres.boire_si_il_faut()
	var ouvert: bool = roi.a_decouvert() or roi.temps == Roi.Temps.COINCE and roi.acte == 1
	var cible: Node3D = _lieu.roi if ouvert else _la_cible(roi)
	if ouvert:
		_tirer(cible, float(roi._reste) > 2.0)
	elif _porteur.porte() != null:
		_appater(cible)
	elif not roi.coiffe and _lieu.couronne.libre() and _lieu.tombeau_sous(_lieu.couronne) != null \
			and _lieu.tombeau_sous(_lieu.couronne).tient():
		_attendre_a_l_ecart(_lieu.couronne.global_position, cible)
	elif not roi.coiffe and _lieu.couronne.libre() and _lieu.couronne.prenable and not _il_y_va(roi) and roi.acte < 4:
		_prendre_la_couronne()
		_tirer_en_marchant(cible)
	else:
		_a_distance(cible)


# Sa garde le protège : elle d'abord.
func _la_cible(roi: Node) -> Node3D:
	if roi.acte != 2:
		return _lieu.roi
	var pres: Node3D = _lieu.roi
	var loin := INF
	for garde: Node3D in _arbre.get_nodes_in_group(Roi.GARDES):
		var ici := garde.global_position.distance_to(_heros.global_position)
		if garde.est_vivant() and ici < loin:
			loin = ici
			pres = garde
	return pres


func _il_y_va(roi: Node) -> bool:
	return roi.acte == 3 and _jetee and roi.temps in [Roi.Temps.CHERCHE, Roi.Temps.RAMASSE]


func _prendre_la_couronne() -> void:
	var ou: Vector3 = _lieu.couronne.global_position
	_mains.tourner_vers(ou)
	if _aller(ou, PRENDRE_M) and _lieu.couronne.prenable and _f("prendre"):
		_jetee = false


func _appater(cible: Node3D) -> void:
	var entiers: Array = _lieu.tombeaux.filter(func(t: Node3D) -> bool: return t.tient())
	if entiers.is_empty():
		_jeter_derriere_lui()
		return
	entiers = entiers.filter(func(t: Node3D) -> bool: return not t.garde_debout())
	if entiers.is_empty():
		_a_distance(cible)
		return
	var ici := _heros.global_position
	entiers.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(ici) < b.global_position.distance_to(ici))
	var ou: Vector3 = entiers[0].global_position
	_mains.tourner_vers(ou)
	if _aller(ou, 2.2) and _porteur.support_a_portee() != null:
		_f("poser sur un tombeau")
	else:
		_tirer_en_marchant(cible)


func _jeter_derriere_lui() -> void:
	var roi: Vector3 = _lieu.roi.global_position
	if _a_plat(roi - _heros.global_position).length() > 4.2:
		_mains.tourner_vers(roi)
		_aller(roi, 3.8)
		return
	if _mains.tourner_vers(roi) and _mains.lancer("blocage"):
		_jetee = true
		_compter("couronne lancée")


# Le roi vient écraser le tombeau : loin de la pierre, du côté du dos du roi.
func _attendre_a_l_ecart(pierre: Vector3, cible: Node3D) -> void:
	var roi: Vector3 = _lieu.roi.global_position
	var sens := _a_plat(roi - pierre)
	if sens.length() < 1.0:
		sens = _a_plat(_heros.global_position - pierre)
	var mieux := INF
	var place: Variant = null
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		for loin: float in [7.5, 6.0, 5.0]:
			var la: Vector3 = pierre + sens.normalized().rotated(Vector3.UP, angle) * loin
			if not _praticable(la) or _a_plat(la - roi).length() < 3.0:
				continue
			var cout := _a_plat(la - _heros.global_position).length() + absf(angle) * 2.0
			if cout < mieux:
				mieux = cout
				place = la
	if place != null and (_a_plat(_heros.global_position - pierre).length() < 4.6 or mieux > 3.0):
		_aller(place, 0.6)
	_viser_et_tirer(cible)


# À ECART_M de lui, sans courir : un coup à parer ne vient que s'il est tout près.
func _a_distance(cible: Node3D) -> void:
	var de_lui := _a_plat(_heros.global_position - cible.global_position)
	if de_lui.length() < ECART_M - 1.0 and cible != _lieu.roi:
		_reculer_de(cible)
	_viser_et_tirer(cible)


func _reculer_de(cible: Node3D) -> void:
	var de_lui := _a_plat(_heros.global_position - cible.global_position).normalized()
	for angle: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.7, -1.7]:
		var la := _heros.global_position + de_lui.rotated(Vector3.UP, angle) * 2.0
		if _praticable(la):
			_mains.aller_vers(la)
			return


func _tirer(cible: Node3D, long: bool) -> void:
	_mains.tourner_vers(cible.global_position)
	_mains.cibler(cible, 1.5)
	if not _mains.vise(cible):
		return
	if long and _mains.incanter("boule_de_feu"):
		return
	_lancer_les_tirs()


func _viser_et_tirer(cible: Node3D) -> void:
	_mains.tourner_vers(cible.global_position)
	_tirer_en_marchant(cible)


func _tirer_en_marchant(cible: Node3D) -> void:
	_mains.cibler(cible, 1.5)
	if _mains.vise(cible):
		_lancer_les_tirs()


func _lancer_les_tirs() -> void:
	for sort: String in TIRS:
		_mains.lancer(sort)


func _f(pourquoi: String) -> bool:
	if _temps - _f_a < 0.8:
		return false
	_f_a = _temps
	_compter(pourquoi)
	_mains.taper("fouiller")
	return true


# --- Éviter --------------------------------------------------------------------------------------

func _dangers(roi: Node) -> Array:
	var tous := [roi, roi.voute]
	for garde: Node3D in _arbre.get_nodes_in_group(Roi.GARDES):
		if garde.est_vivant() and garde.has_node("CoupDeGarde"):
			tous.append(garde.get_node("CoupDeGarde"))
	return tous


# Vrai s'il ne pense qu'à cela.
func _esquiver(roi: Node) -> bool:
	var vus := []
	var reste := INF
	for danger: Node in _dangers(roi):
		var dans: float = danger.tombe_dans()
		if dans == INF:
			_vus.erase(danger)
			continue
		if not _vus.has(danger):
			_vus[danger] = _temps
		if _temps - float(_vus[danger]) >= REACTION:
			vus.append(danger)
			reste = minf(reste, dans)
	if vus.is_empty():
		return false
	var combat: Node = _heros.get_node("CombatJoueur")
	if roi in vus and roi.se_pare() and _porteur.porte() == null and _dessous([roi], _heros.global_position):
		var peut: bool = combat.bouclier_leve() or _mains.pret("blocage")
		if peut:
			# Le bouclier pare de tous les côtés : attendre d'être tourné faisait manquer la parade, et le
			# coup d'après, étourdi, prenait la moitié de la vie (045800).
			_mains.tourner_vers(_lieu.roi.global_position)
			if roi.tombe_dans() <= PARE_A_S and not combat.bouclier_leve() and _mains.lancer("blocage"):
				_compter("parade")
			return true
	if not _dessous(vus, _heros.global_position):
		return false
	_compter_une("esquive", roi.coup)
	var sens := _sortie(vus)
	var la := _heros.global_position + sens * 4.0
	_mains.aller_vers(la)
	if reste > 0.5 or sens.dot(_mains.devant()) > 0.3:
		_mains.tourner_vers(la)
	if reste < 0.4 and sens.dot(_mains.devant()) > 0.75:
		_mains.lancer("dash")
	elif reste < 0.4 and sens.dot(_mains.devant()) < -0.75:
		_mains.lancer("roulade")
	return true


func _dessous(vus: Array, point: Vector3) -> bool:
	for sens: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		if vus.any(func(d: Node) -> bool: return d.touche(point + sens * MARGE_M)):
			return true
	return false


# La direction où il est le plus vite dehors, sans finir dans le mur ni sur un tombeau.
func _sortie(vus: Array) -> Vector3:
	var choix: Vector3 = _mains.devant()
	var mieux := INF
	var libre_des := 1 if _praticable(_heros.global_position) else 4
	for i in 16:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)
		for pas in range(1, 14):
			var la: Vector3 = _heros.global_position + sens * (pas * 0.5)
			if not _praticable(la):
				if pas >= libre_des:
					break
				continue
			if not _dessous(vus, la):
				if pas < mieux:
					mieux = pas
					choix = sens
				break
	return choix


func _praticable(point: Vector3) -> bool:
	var ici: Vector3 = _lieu.to_local(point)
	if Vector2(ici.x, ici.z).length() > float(_lieu.fiche["butte"]["salle_m"]) - 1.2 or ici.z < -5.6 and absf(ici.x) < 1.6:
		return false
	return _lieu.tombeaux.all(func(t: Node3D) -> bool:
		return Vector2(t.global_position.x - point.x, t.global_position.z - point.z).length() > 1.7)


# --- L'armée --------------------------------------------------------------------------------------

func _jouer_l_armee() -> void:
	if not _fuit and _vie() < FUIR_SOUS and not _dans_la_salle(0.0):
		_fuit = true
		_noter("armée : vie à %d %%, il fuit" % roundi(_vie() * 100.0))
	if _fuit:
		var sens := _a_plat(_heros.global_position - _lieu.global_position)
		sens = sens.normalized() if sens.length() > 1.0 else _lieu.global_basis.z
		_vivres.image(true)
		_marcher(_lieu.global_position + sens * (float(_etape.get("fuite_m", 95.0)) + 15.0))
		return
	# Une fois dehors, le devant de la porte n'est plus « le couloir » : il en repartait, y revenait,
	# sept cents secondes de suite (046065).
	if _dans_le_couloir() and (not _dehors or _dans_la_salle(0.0)):
		_dehors = false
		if _vivres.image(false) or _vivres.manger_si_il_faut(false, BIEN):
			return
		_sortir()
		return
	_dehors = true
	if _defense.jouer():
		_seul_depuis = _temps
		return
	var reste := _un_mort_debout()
	if reste == null or _temps - _seul_depuis < 3.0:
		_marcher(_point(_etape["lieu"]))
		return
	# Il en reste, qui ne viennent pas : il va les chercher ; introuvables, il s'en va comme on le lui dit.
	if _temps - _seul_depuis > CHERCHE_S:
		_fuit = true
		_noter("armée : il reste des morts qu'il n'atteint pas (%s en %s) : il s'éloigne" % [reste.name, reste.global_position.snappedf(0.1)])
		return
	_dire("il va chercher ceux qui restent")
	if _a_plat(reste.global_position - _heros.global_position).length() < 24.0 and _mains.en_vue(reste):
		_viser_et_tirer(reste)
	else:
		_marcher(_autour_de_la_butte(reste.global_position))


# La butte est entre eux : il en fait le tour par le pied, du côté le plus court.
func _autour_de_la_butte(la: Vector3) -> Vector3:
	var ici := _a_plat(_heros.global_position - _lieu.global_position)
	var but := _a_plat(la - _lieu.global_position)
	var a := Vector2(ici.x, ici.z)
	var b := Vector2(but.x, but.z)
	var butte: Dictionary = _lieu.fiche["butte"]
	var pied := float(butte["rayon_m"]) + float(butte["evase_m"]) + 1.0
	if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() >= pied:
		return la
	var pas := a.rotated(clampf(a.angle_to(b), -0.5, 0.5)).normalized() * (pied + 2.0)
	return _lieu.global_position + Vector3(pas.x, 0.0, pas.y)


func _un_mort_debout() -> Node3D:
	var choisi: Node3D = null
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if e is Node3D and e.is_inside_tree() and str(e.get("id_pnj")).begins_with("garde_du_tumulus") and e.est_vivant() \
				and (choisi == null or e.global_position.distance_to(_heros.global_position) < choisi.global_position.distance_to(_heros.global_position)):
			choisi = e
	return choisi


# --- Marcher ---------------------------------------------------------------------------------------

func _devant_la_porte() -> Vector3:
	return _lieu.to_global(Vector3(0.0, 0.0, 21.0))


# Le couloir part vers +z du lieu : devant, au seuil, puis dans la salle.
func _entrer() -> void:
	var points := [Vector3(0.0, 0.0, 20.0), Vector3(0.0, 0.0, 14.0), Vector3(0.0, 0.0, 3.0)]
	_dire("il entre par le couloir")
	var la := _lieu.to_global(points[_rang])
	var loin := _a_plat(la - _heros.global_position).length()
	if loin < (2.0 if _rang == 0 else 1.0):
		_rang += 1
		if _rang == points.size():
			_dedans = true
			_noter("dans la salle, en %.0f s ; roi « %s », vie %d %%" % [_temps - _depart, _lieu.etape, roundi(_vie() * 100.0)])
		return
	if _rang == 0 and loin > 6.0:
		_marcher(la)
	else:
		_droit(la)


func _sortir() -> void:
	_dire("il sort par le couloir")
	var ici: Vector3 = _lieu.to_local(_heros.global_position)
	if ici.z < 7.0 or absf(ici.x) > 1.0:
		if not _aller(_lieu.to_global(Vector3(0.0, 0.0, 7.2)), 0.4) and ici.z < 6.6:
			_mains.tourner_vers(_lieu.to_global(Vector3(0.0, 0.0, 7.2)))
			_debloquer()
			return
	_droit(_lieu.to_global(Vector3(0.0, 0.0, 24.0)))


func _droit(la: Vector3) -> void:
	_mains.tourner_vers(la)
	_mains.aller_vers(la)
	_debloquer()


func _marcher(la: Vector3) -> void:
	if _a_plat(la - _heros.global_position).length() < 1.5:
		return
	_droit(_mains.prochain_pas(la))


## Dans la salle, un tombeau en travers contourné ; vrai s'il y est.
func _aller(point: Vector3, pres: float) -> bool:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() <= pres:
		return true
	var sens := vers.normalized()
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var essai := sens.rotated(Vector3.UP, angle)
		if vers.length() < 1.6 or _praticable(_heros.global_position + essai * 1.4):
			sens = essai
			break
	_mains.aller_vers(_heros.global_position + sens * 3.0)
	_debloquer()
	return false


# Il n'avance plus, touche tenue : un saut, puis un pas vers le milieu de la salle.
func _debloquer() -> void:
	var ici := _heros.global_position
	if ici.distance_to(_coince_ici) > 0.6:
		_coince_ici = ici
		_coince_a = _temps
		_coince = 0
		return
	if _temps - _coince_a < 0.9:
		return
	if _temps - _coince_a > 1.6:
		_coince_a = _temps
		_coince += 1
		_mains.sauter()
		_mains.suivre_de_pres()
	elif _coince % 2 == 1 and _dans_la_salle(0.0):
		_mains.aller_vers(_lieu.global_position)


func _dans_la_salle(marge: float) -> bool:
	var ici: Vector3 = _lieu.to_local(_heros.global_position)
	return Vector2(ici.x, ici.z).length() < float(_lieu.fiche["butte"]["salle_m"]) - marge


func _dans_le_couloir() -> bool:
	var ici: Vector3 = _lieu.to_local(_heros.global_position)
	return _dans_la_salle(0.0) or absf(ici.x) < 2.0 and ici.z > 0.0 and ici.z < 18.0


# --- Lire -------------------------------------------------------------------------------------------

func _tumulus() -> Node3D:
	for n: Node in _arbre.get_nodes_in_group(&"lieux_vivants"):
		if str(n.get("id")) == "tumulus" and n is Node3D and n.is_inside_tree():
			return n
	return null


static func _point(la: Array) -> Vector3:
	return Vector3(float(la[0]), float(la[1]), float(la[2]))


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _vie() -> float:
	var stats: Node = _heros.get_node("StatsVitales")
	return float(stats.pv_courants) / maxf(stats.pv_max, 1.0)


func _cle_de() -> String:
	var histoire: Node = _arbre.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


func _vivant() -> bool:
	return is_instance_valid(_heros) and _heros.is_inside_tree() and _heros.get_node("CombatJoueur").est_vivant()


func _compter(quoi: String) -> void:
	_faits[quoi] = int(_faits.get(quoi, 0)) + 1
	_noter("%s (%d), vie %d %%" % [quoi, _faits[quoi], roundi(_vie() * 100.0)])


# Une fois par coup annoncé, pas à chaque image.
var _dernier_coup := ""
func _compter_une(quoi: String, coup: String) -> void:
	if coup != _dernier_coup:
		_dernier_coup = coup
		_faits[quoi] = int(_faits.get(quoi, 0)) + 1


func _dire(texte: String) -> void:
	if texte != _dit:
		_dit = texte
		_noter(texte)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q9 : " + texte)
	else:
		print("q9 : " + texte)
