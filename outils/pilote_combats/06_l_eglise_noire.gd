extends RefCounted
## =============================================================================
## 06_l_eglise_noire.gd — Quête 6 : la messe du prêtre, à l'arbalète, pour le pilote de l'alpha
## =============================================================================
## Sur le parvis, le prêtre (un nécromancien) dit la messe devant six morts en rangs
## (scripts/histoire_acte1b/messe.gd). Tant qu'ils prient, personne ne se vise ; à moins de 6 m
## de l'un d'eux, tous se lèvent ensemble : on ne peut pas les attirer un par un. Sa mort
## suffit à finir l'étape « messe ». Comme un bon joueur :
##   - il fait le tour et rompt la messe dans le dos du prêtre, du côté où il n'y a que lui ;
##   - il le vise tout de suite et ne vise que lui ; le tir puissant coupe ses sorts ;
##   - un fidèle à moins de PRES_M : il court (devant ou de côté, jamais à reculons) vers la
##     place la plus loin d'eux, en tirant : ses tirs partent dans tous les sens ;
##   - un coup annoncé sous lui (le crâne vert, une hache, un bond) : il en sort, au dash si c'est
##     pressé ;
##   - personne à LOIN_M : le temps d'une boule de feu.
## À l'étape « registre » : les fidèles encore debout, de la même façon ; il se remet (manger) ; puis il
## entre dans l'église, lit, et ressort (06_l_eglise_noire/registre.gd). Pas lu en LIRE_MAX_S, ou la vie
## sous REPLI_SOUS : il ressort, se soigne dehors, et recommence.
## Interface du pilote de l'alpha : debut, image, fin. Bilan : « bilan ». Rien n'est écrit dans le jeu.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")

const MainsSouris := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Registre := preload("res://outils/pilote_combats/06_l_eglise_noire/registre.gd")

const SORTIE_MAX_S := 60.0
const LIRE_MAX_S := 30.0
const REPLI_SOUS := 0.45
const REPLI_MAX_S := 25.0
const QUETE := "06_l_eglise_noire"
const PRES_M := 6.0
const LOIN_M := 12.0
const AUTOUR_M := 16.0
const REACTION := 0.35
const ETAPE_MAX_S := 420.0
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "coup_rapide"]

const INTROUVABLE_S := 9.0
const LAISSE_S := 25.0
var _suivis := {}

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _mains
var _vivres
var _messe: Node3D
var _pretre: Node3D
var _cle := ""
var _temps := 0.0
var _depart := 0.0
var _rompue_a := -1.0
var _au_dos := false
var _bas := 1.0
var _vie_avant := -1
var _coups: Array[int] = []        # la vie perdue à chaque coup reçu
var _vies := {}                    # ennemi (numéro) -> sa vie à l'image d'avant
var _infliges := 0                 # ce que le héros a retiré, tous ensemble
var _abattus := 0
var _place: Variant = null
var _place_a := -100.0
var _zones_vues := {}
var _dashs := 0
var _derniere_ligne := -100.0
var _registre = null
var _se_bat := false
var _essai_a := 0.0                # le début de cet essai de lecture
var _replis := 0
var _repli_a := -1.0               # il ressort depuis
var _se_soigne := false


func debut(pilote: SceneTree, etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de()
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	_messe = pilote.get_first_node_in_group(&"histoire_messe") as Node3D
	if _heros == null or _messe == null or not _cle.begins_with(QUETE + "/"):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	if _mains == null or _mains.heros != _heros:
		_mains = Mains.new(pilote, _heros)
		_mains.noter = noter
		_vivres = Vivres.new(_mains, pilote, _heros)
		_vivres.noter = noter
	match str(etape.get("id", "")):
		"messe":
			var horloge := [_temps]
			while not _debout(_messe.get("pretre")) and float(horloge[0]) - _temps < 20.0:
				await _mains.image_suivante()
				horloge[0] = float(horloge[0]) + 1.0 / 60.0
			if not _debout(_messe.get("pretre")):
				_noter("le prêtre n'est pas là : le pilote commun joue l'étape")
				return false
			await _vivres.avant_le_combat(horloge)
			_temps = float(horloge[0])
			if not _vivant():
				return false
			_pretre = _messe.get("pretre")
			_depart = _temps
			var stats: Node = _heros.get_node("StatsVitales")
			_noter("avant : héros niveau %d, %d / %d, arme « %s » ; prêtre %d ; fidèles %s" % [pilote.root.get_node("Joueur").personnage.obtenir_niveau(),
				stats.pv_courants, stats.pv_max, pilote.root.get_node("Joueur").personnage.equipement.obtenir("arme"), _vie(_pretre),
				_fideles().map(func(f: Node3D) -> String: return "%s %d" % [f.name, _vie(f)])])
			return true
		"registre":
			_pretre = null
			_depart = _temps
			while _vivant() and not _fideles().is_empty() and _temps - _depart < 240.0:
				_une_image()
				_mains.appliquer(1.0 / 60.0)
				_temps += 1.0 / 60.0
				await pilote.physics_frame
			_mains.lacher_tout()
			_noter("avant le registre : %d fidèle(s) encore debout, %d s" % [_fideles().size(), roundi(_temps - _depart)])
			if not _vivant():
				return false
			var horloge := [_temps]
			await _vivres.avant_le_combat(horloge)
			_temps = float(horloge[0])
			if not _vivant():
				return false
			_registre = Registre.new(MainsSouris.new(pilote), _messe)
			if not _registre.la():
				_noter("pas d'église sur cette carte : le pilote commun lit le registre")
				_registre = null
				return false
			var stats: Node = _heros.get_node("StatsVitales")
			_noter("vers l'église : vie %d / %d" % [stats.pv_courants, stats.pv_max])
			_depart = _temps
			_essai_a = _temps
			_replis = 0
			_repli_a = -1.0
			_se_soigne = false
			return true
	return false


func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _registre != null:
		_temps += 1.0 / 60.0
		if _cle_de() != _cle or not _vivant() or _temps - _depart > ETAPE_MAX_S:
			return false
		# Attaqué, il se bat d'abord : la lecture s'arrête à chaque coup reçu.
		if not _fideles().is_empty():
			if not _se_bat:
				_se_bat = true
				_registre._mains.lacher_tout()
				_noter("vers l'église, %d ennemi(s) sur lui : il se bat" % _fideles().size())
			_une_image()
			_mains.appliquer(1.0 / 60.0)
			return true
		if _se_bat:
			_se_bat = false
			_mains.lacher_tout()
		_compter()
		if _se_replier():
			return true
		_registre.jouer(1.0 / 60.0)
		_registre._mains.livrer()
		return true
	if _cle_de() != _cle or not _vivant() or _temps - _depart > ETAPE_MAX_S:
		return false
	_une_image()
	_mains.appliquer(1.0 / 60.0)
	_temps += 1.0 / 60.0
	return true


## Pour le pilote de l'alpha : pas de marche d'approche. L'étape « registre » a son lieu dans l'église,
## derrière un mur : y aller tout droit le coince dans l'angle du porche.
func presse(etape: Dictionary) -> bool:
	return str(etape.get("id", "")) == "registre"


# Vrai tant qu'il ressort ou qu'il se soigne.
func _se_replier() -> bool:
	var stats: Node = _heros.get_node("StatsVitales")
	var vie := float(stats.pv_courants) / maxf(stats.pv_max, 1.0)
	if _se_soigne:
		if _vivres.image(false):
			_mains.appliquer(1.0 / 60.0)
			return true
		if _temps - _repli_a < REPLI_MAX_S + 30.0 and vie < 0.9 and (_mains.se_soigner(0.9) or _vivres.manger_si_il_faut(false, 0.9) or _vivres.boire_si_il_faut(0.9)):
			_mains.appliquer(1.0 / 60.0)
			return true
		_se_soigne = false
		_mains.lacher_tout()
		_repli_a = -1.0
		_essai_a = _temps
		_registre.repartir()
		_noter("remis, vie %d %% : il recommence (essai %d)" % [roundi(vie * 100.0), _replis + 1])
		return false
	if _repli_a < 0.0:
		var geste: Variant = _messe.get("registre")
		if is_instance_valid(geste) and bool(geste.get("en_cours")) and vie > REPLI_SOUS:
			return false  # il lit : on ne l'interrompt pas
		if _temps - _essai_a < LIRE_MAX_S and vie > REPLI_SOUS:
			return false
		_replis += 1
		_repli_a = _temps
		_registre.repartir()
		_noter("pas lu en %d s, vie %d %% : il ressort se remettre (%d)" % [roundi(_temps - _essai_a), roundi(vie * 100.0), _replis])
	var dehors: bool = _registre.sortir(1.0 / 60.0)
	_registre._mains.livrer()
	if dehors or _temps - _repli_a > REPLI_MAX_S:
		_registre._mains.lacher_tout()
		_se_soigne = true
	return true


func fin(pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	if _registre != null:
		var lu_en := _temps - _depart
		var sorti := false
		while _vivant() and _temps - _depart - lu_en < SORTIE_MAX_S and not sorti:
			_compter()
			sorti = _registre.sortir(1.0 / 60.0)
			_registre._mains.livrer()
			_temps += 1.0 / 60.0
			await pilote.physics_frame
		if _vivant():
			_registre._mains.lacher_tout()
		bilan = {"etape": _cle, "finie": _cle_de() != _cle, "mort": not _vivant(), "lu": _registre.lu, "replis": _replis, "degagements": _registre.degagements, "duree_s": roundi(lu_en), "sorti": sorti,
			"sortie_s": roundi(_temps - _depart - lu_en), "vie_au_plus_bas": roundi(_bas * 100.0), "coups_recus": _coups.duplicate()}
		_noter("registre %s en %d s, %s ; vie au plus bas depuis la messe %d %%, coups %s" % ["lu" if bilan["finie"] else "PAS lu", bilan["duree_s"],
			"ressorti en %d s" % bilan["sortie_s"] if sorti else "PAS ressorti", bilan["vie_au_plus_bas"], _coups])
		_registre = null
		return
	var combat_s := _temps - _rompue_a if _rompue_a >= 0.0 else 0.0
	bilan = {"etape": _cle, "finie": _cle_de() != _cle, "mort": not _vivant(), "duree_s": roundi(combat_s), "vie_au_plus_bas": roundi(_bas * 100.0),
		"coups_recus": _coups.duplicate(), "infliges": _infliges, "par_minute": roundi(_infliges * 60.0 / maxf(combat_s, 1.0)), "abattus": _abattus,
		"vie_du_pretre": _vie(_pretre), "fideles_debout": _fideles().size(), "dashs": _dashs,
		"bues": _vivres.bues, "gestes": _mains.gestes.duplicate()}
	_noter("messe %s, %.0f s après la rupture : héros au plus bas %d %%, coups reçus %s ; %d infligés, %d par minute ; prêtre %d, %d fidèles debout" % [
		"finie" if bilan["finie"] else "PAS finie", combat_s, bilan["vie_au_plus_bas"], _coups, _infliges, bilan["par_minute"], bilan["vie_du_pretre"], bilan["fideles_debout"]])


# --- Une image ------------------------------------------------------------------------------

func _une_image() -> void:
	_compter()
	if bool(_messe.get("en_messe")) and _debout(_pretre):
		_faire_le_tour()
		return
	if _rompue_a < 0.0:
		_rompue_a = _temps
		_noter("messe rompue à %.1f m du prêtre, le fidèle le plus proche à %.1f m" % [_loin(_pretre) if _debout(_pretre) else -1.0, _plus_proche_m()])
	if _vivres.image(true):
		return
	_vivres.boire_si_il_faut()
	var ici := _heros.global_position
	var fideles := _fideles()
	var cible: Node3D = _pretre if _debout(_pretre) else _le_plus_proche(fideles)
	var pres := _plus_proche_m()
	var zones := _zones()
	var dessous := zones.filter(func(z: Array) -> bool: return z[1].call(ici))
	if not dessous.is_empty() or pres < PRES_M or _place != null and pres < LOIN_M * 0.75:
		if _place == null or _temps - _place_a > 0.5 or ici.distance_to(_place) < 1.0 or zones.any(func(z: Array) -> bool: return z[1].call(_place)):
			_place = _mains.sortie(zones, fideles, cible.global_position if cible != null else ici, 9.0)
			_place_a = _temps
		if _place != null:
			_mains.tourner_vers(_place)
			_mains.aller_vers(_place)
			var vers: Vector3 = ((_place as Vector3) - ici) * Vector3(1, 0, 1)
			var presse := dessous.any(func(z: Array) -> bool: return float(z[2]) < 0.6)
			if (presse or pres < 2.5) and vers.length() > 0.5 and vers.normalized().dot(_mains.devant()) > 0.8 and _mains.lancer("dash"):
				_dashs += 1
		_tirer(cible, false)
		return
	_place = null
	if cible == null:
		return
	if not _mains.en_vue(cible) or _loin(cible) > 24.0 or _mains.tire_pour_rien(cible) > 4.0:
		var pas: Vector3 = _mains.prochain_pas(cible.global_position)
		_mains.tourner_vers(pas)
		_mains.aller_vers(pas)
		_tirer(cible, false)
		return
	_mains.tourner_vers(cible.global_position)
	_tirer(cible, pres > LOIN_M and zones.is_empty())


# Dans le dos du prêtre, au large des fidèles : de côté d'abord, puis derrière, puis sur lui.
func _faire_le_tour() -> void:
	var milieu := Vector3.ZERO
	for f: Node3D in _fideles():
		milieu += f.global_position / maxf(_fideles().size(), 1.0)
	var la := _pretre.global_position
	var dos := ((la - milieu) * Vector3(1, 0, 1)).normalized()
	var ici := (_heros.global_position - la) * Vector3(1, 0, 1)
	var cote := dos.cross(Vector3.UP) * (1.0 if ici.dot(dos.cross(Vector3.UP)) >= 0.0 else -1.0)
	var but := la + dos * 2.0
	if not _au_dos:
		_au_dos = ici.dot(dos) > 3.0 and ici.dot(dos) > absf(ici.dot(cote))
		but = la + cote * 10.0 + dos * 2.0 if ici.dot(dos) < 0.0 else la + dos * 8.0
		if _temps - _depart > 40.0:
			_au_dos = true  # pas de passage derrière : d'où il est
	var pas: Vector3 = _mains.prochain_pas(but)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)


func _tirer(cible: Node3D, tranquille: bool) -> void:
	if cible == null:
		return
	_mains.cibler(cible, 1.2)
	if not _mains.vise(cible):
		return
	if tranquille and _mains.incanter("boule_de_feu"):
		return
	for sort: String in TIRS:
		_mains.lancer(sort)


# Les coups annoncés, vus depuis REACTION : ceux des fidèles, et le crâne vert du prêtre.
func _zones() -> Array:
	var zones: Array = _mains.coups_annonces(_heros.global_position, 18.0)
	if _debout(_pretre) and _pretre.get("sort") != null and int(_pretre.sort) == int(_pretre.Magie.CRANE):
		for lieu: Vector3 in _pretre.lieux:
			zones.append(["crâne %s" % lieu.snappedf(0.1), func(p: Vector3) -> bool:
				return Vector2(p.x - lieu.x, p.z - lieu.z).length() < 3.3, float(_pretre.reste)])
	return zones.filter(func(z: Array) -> bool:
		if not _zones_vues.has(z[0]) or _temps - float(_zones_vues[z[0]][1]) > 0.3:
			_zones_vues[z[0]] = [_temps, _temps]
		_zones_vues[z[0]][1] = _temps
		return _temps - float(_zones_vues[z[0]][0]) >= REACTION)


# --- Ce qui se compte ---------------------------------------------------------------------------

func _compter() -> void:
	var stats: Node = _heros.get_node("StatsVitales")
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	if _vie_avant > stats.pv_courants:
		_coups.append(_vie_avant - stats.pv_courants)
	_vie_avant = stats.pv_courants
	var tous := _fideles()
	if _debout(_pretre):
		tous.append(_pretre)
	var ici := {}
	for e: Node3D in tous:
		ici[e.get_instance_id()] = _vie(e)
	for n: int in _vies:
		var reste: int = ici.get(n, 0)
		_infliges += maxi(_vies[n] - reste, 0)
		_abattus += 0 if ici.has(n) else 1
	_vies = ici
	if _temps - _derniere_ligne >= 5.0 and _rompue_a >= 0.0:
		_derniere_ligne = _temps
		_noter("%.0f s : héros %d / %d, prêtre %s, fidèles debout %d, le plus proche à %.1f m" % [_temps - _rompue_a, stats.pv_courants, stats.pv_max,
			"%d à %.0f m" % [_vie(_pretre), _loin(_pretre)] if _debout(_pretre) else "à terre", _fideles().size(), _plus_proche_m()])


# Ceux qu'il a contre lui : les fidèles ; le prêtre tombé, aussi tout mort éveillé qui rôde autour
# (jamais les Veillés de l'église, qui ne se battent pas comme les autres).
func _fideles() -> Array:
	var liste: Array = (_messe.get("fideles") as Array).filter(func(f: Variant) -> bool: return _debout(f))
	if _pretre != null and _debout(_pretre):
		return liste
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if e in liste or not _debout(e) or e.is_in_group(&"veilles_de_l_eglise") or _loin(e) > AUTOUR_M \
				or absf((e as Node3D).global_position.y - _heros.global_position.y) > 6.0:
			continue
		if e.get("etat") != null and int(e.get("etat")) in [1, 2, 3]:  # ennemi.gd : poursuite, attaque, touché
			liste.append(e)
	return _sans_les_introuvables(liste)


# Le prêtre à terre, un dernier ennemi qu'il n'arrive pas à blesser (derrière un mur, la cible prise par un
# Veillé plus proche) : au bout de INTROUVABLE_S il va lire quand même, et ne revient à lui que plus tard.
# En 049229 il a tourné une minute dans l'église, sous les ombres, sans potion, et il en est mort.
func _sans_les_introuvables(liste: Array) -> Array:
	if liste.size() != 1:  # à plusieurs, celui qu'il ne vise pas n'est pas introuvable
		_suivis.clear()
		return liste
	return liste.filter(func(e: Node3D) -> bool:
		var n := e.get_instance_id()
		var vie: int = _vie(e)
		var su: Array = _suivis.get(n, [vie, _temps, -1.0])  # [vie, depuis quand elle ne baisse plus, laissé jusqu'à]
		if vie < int(su[0]) or _temps - float(su[3] if su.size() > 3 else _temps) > 3.0:
			su = [vie, _temps, -1.0]
		if float(su[2]) < _temps and _temps - float(su[1]) > INTROUVABLE_S:
			su = [vie, _temps + LAISSE_S, _temps + LAISSE_S]
			_noter("%s : pas une blessure en %d s, il le laisse %d s" % [e.name, roundi(INTROUVABLE_S), roundi(LAISSE_S)])
		if su.size() < 4:
			su.append(_temps)
		su[3] = _temps
		_suivis[n] = su
		return float(su[2]) <= _temps)


func _debout(e: Variant) -> bool:
	return is_instance_valid(e) and e is Node3D and e.is_inside_tree() and e.est_vivant()


func _vie(e: Variant) -> int:
	return e.personnage.obtenir_pv() if _debout(e) else 0


func _loin(e: Node3D) -> float:
	return Vector2(e.global_position.x - _heros.global_position.x, e.global_position.z - _heros.global_position.z).length()


func _le_plus_proche(liste: Array) -> Node3D:
	var choisi: Node3D = null
	for e: Node3D in liste:
		if choisi == null or _loin(e) < _loin(choisi):
			choisi = e
	return choisi


func _plus_proche_m() -> float:
	var e := _le_plus_proche(_fideles())
	return _loin(e) if e != null else 999.0


func _cle_de() -> String:
	var histoire: Node = _arbre.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


func _vivant() -> bool:
	return is_instance_valid(_heros) and _heros.is_inside_tree() and _heros.get_node("CombatJoueur").est_vivant()


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q6 : " + texte)
	else:
		print("q6 : " + texte)
