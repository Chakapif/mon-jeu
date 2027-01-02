extends RefCounted
## =============================================================================
## 10_les_dix_vagues.gd — Quête 10 pour le pilote de l'alpha : tenir le château à l'arbalète
## =============================================================================
## Les étapes où l'armée vient (« armee », « premieres », « milieu », « dernieres », « chute » de
## 10_les_dix_vagues.json) : une vague est tenue quand tous ses ennemis sont morts
## (dix_vagues.gd note « passage : vague N sur 6 tenue » ; 10 dans la version pre-alpha-1). Comme un archer qui défend :
##   - il garde son poste dans la cour (« lieu » des étapes : 81, 0, 9) entre deux vagues, et
##     s'y repose (la vie remonte hors combat) ;
##   - une vague là : il prend le plus proche de ceux de la vague (ou celui qui le frappe), à
##     portée d'arbalète, d'un clic droit (le tir simple part seul), se tourne vers lui (A/D) et
##     tape les cases de coup_puissant et coup_rapide (qui tirent) ;
##   - un coup annoncé au sol (la zone de l'infernal, le cercle d'un gros coup) et il est dedans :
##     il en sort vers une place libre, après 0,35 s de réaction, dash si c'est pressé ;
##   - quelqu'un à moins de ECART_M : il s'écarte vers une place où l'on marche, sans mur entre
##     elle et lui, loin d'eux, plutôt vers le poste, en tirant s'il peut rester tourné vers lui ;
##   - personne à portée depuis ATTENTE_S : il va au-devant, jusqu'à portée, puis revient.
## L'étape « mercenaires » (un choix : parler à Thibault) et « noms », « repli » (parler, aller)
## sont celles du pilote de l'alpha. Rien n'est écrit dans le jeu : mains_10_13.gd.
## Interface du pilote de l'alpha : debut(pilote, etape), image(pilote, etape), fin(pilote, etape).
## Bilan : vagues tenues pendant qu'il jouait, ennemis abattus (signal « ennemi_mort »
## n'existe pas partout : il compte ceux de la vague qui meurent), vie au plus bas, morts.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")

const QUETE := "10_les_dix_vagues"
const ETAPES := ["armee", "premieres", "milieu", "dernieres", "chute"]
const POSTE := Vector3(81.0, 0.0, 9.0)
const PORTEE_M := 30.0        # le tir : 40 m (capacites.json) ; un peu moins pour toucher
const ECART_M := 7.0         # plus près, il s'écarte (l'arbalète tire de loin)
const ECART_INFERNAL_M := 10.0
const REACTION := 0.35
const ATTENTE_S := 15.0
const IMMOBILE_S := 60.0      # un ennemi de la vague qui n'a pas bougé d'un mètre depuis : il est peut-être coincé
const ETAPE_MAX_S := 2400.0   # quatre vagues et leurs pauses (90 s) au plus

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _combat: Node
var _mains
var _vivres
var _fouille_a := -100.0
var _fouilles := 0
var _fouilles_de := {}
var _temps := 0.0
var _tenues := 0
var _abattus := 0
var _bas := 1.0
var _reculs := 0
var _dashs := 0
var _sans_cible_depuis := 0.0
var _vus := {}               # ennemi -> vivant à la dernière image
var _derniere_ligne := -100.0
var _places := {}            # ennemi -> [place, depuis quand, déjà dit]
var _frappe_a := -100.0
var _vie_avant := -1
var _zones_vues := {}
var _fuite: Variant = null
var _fuite_a := -100.0
var _ecart: Variant = null
var _ecart_a := -100.0
var _esquives := 0
var _roulades := 0
var _cle := ""
var _depart := 0.0
var _tenues_avant := 0


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


## Interface du pilote de l'alpha (outils/LISEZMOI.md) : debut prend les étapes de l'armée,
## image est une image de défense, fin dit le bilan de l'étape.
func debut(pilote: SceneTree, _etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de(pilote)
	if not sait(_cle):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		return false
	_combat = _heros.get_node("CombatJoueur")
	if _mains == null or _mains.heros != _heros:
		_mains = Mains.new(pilote, _heros)
		_mains.noter = noter
		_vivres = Vivres.new(_mains, pilote, _heros)
		_vivres.noter = noter
	# Avant les vagues, ou entre deux étapes : chez Gaspard, s'il a de quoi payer et rien à manger.
	var reserves: Dictionary = _vivres.reserves()
	if _vague().is_empty() and int(pilote.root.get_node("Joueur").inventaire.pieces) > 0 and int(reserves["nourriture"]) < 2:
		var horloge := [_temps]
		_noter(await _vivres.ravitailler(horloge))
		_temps = float(horloge[0])
	var debug := pilote.root.get_node("Debug")
	if not debug.ligne_notee.is_connected(_sur_ligne):
		debug.ligne_notee.connect(_sur_ligne)
	_depart = _temps
	_tenues_avant = _tenues
	var stats: Node = _heros.get_node("StatsVitales")
	_noter("étape %s : poste dans la cour %s, arme « %s », vie %d / %d ; barre : %s" % [_cle, POSTE, _arme(), stats.pv_courants, stats.pv_max, _barre()])
	return true


func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _etape_passee(_cle) or _temps - _depart > ETAPE_MAX_S or not _vivant():
		return false
	var stats: Node = _heros.get_node("StatsVitales")
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	if _vie_avant >= 0 and stats.pv_courants < _vie_avant:
		_frappe_a = _temps
	_vie_avant = stats.pv_courants
	var menace := not _proches(15.0).is_empty() or _temps - _frappe_a < 4.0
	if _vivres.image(menace):
		pass  # au sac ou à table : il ne bouge pas
	elif menace or not _vague().is_empty():
		_vivres.boire_si_il_faut()
		_cerveau()
	else:
		_hors_combat()
	if _temps - _derniere_ligne >= 20.0:
		_derniere_ligne = _temps
		var vague := _vague()
		_noter("%.0f s : %d de la vague en vie, vie %d %%, à %.0f m du poste, %d vagues tenues, %d abattus" % [_temps - _depart,
			vague.size(), roundi(100.0 * stats.pv_courants / maxf(stats.pv_max, 1.0)), _a_plat(POSTE), _tenues, _abattus])
		_guetter_les_coinces(vague)
	_mains.appliquer(1.0 / 60.0)
	_temps += 1.0 / 60.0
	return true


func fin(pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	var debug := pilote.root.get_node("Debug")
	if debug.ligne_notee.is_connected(_sur_ligne):
		debug.ligne_notee.disconnect(_sur_ligne)
	bilan = {"etape": _cle, "finie": _etape_passee(_cle), "mort": not _vivant(), "duree_s": roundi(_temps - _depart), "tenues": _tenues - _tenues_avant,
		"tenues_en_tout": _tenues, "abattus": _abattus, "vie_au_plus_bas": roundi(_bas * 100.0), "reculs": _reculs, "esquives": _esquives,
		"dashs": _dashs, "roulades": _roulades, "fouilles": _fouilles, "mangees": _vivres.mangees, "bues": _vivres.bues,
		"achats": _vivres.achats.duplicate(), "mises": _vivres.mises.duplicate(), "bourse": int(pilote.root.get_node("Joueur").inventaire.pieces), "gestes": _mains.gestes.duplicate() if _mains != null else {}}
	_noter("étape %s %s en %d s : %d vagues tenues (%d en tout), %d abattus, vie au plus bas %d %%, %d reculs, %d esquives, %d dashs" % [_cle,
		"finie" if bilan["finie"] else ("PAS finie, héros mort" if bilan["mort"] else "PAS finie, temps passé"), bilan["duree_s"],
		bilan["tenues"], _tenues, _abattus, bilan["vie_au_plus_bas"], _reculs, _esquives, _dashs])


func _cle_de(pilote: SceneTree) -> String:
	var histoire: Node = pilote.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


func _sur_ligne(texte: String) -> void:
	if texte.contains("passage : vague ") and texte.contains(" tenue"):
		_tenues += 1
		_noter("tenue : " + texte.left(120))


# Un ennemi de la vague qui ne bouge plus, loin du héros : la vague ne finirait pas s'il est hors d'atteinte. Dit, jamais corrigé.
func _guetter_les_coinces(vague: Array) -> void:
	for e in _places.keys():
		if not is_instance_valid(e) or not e in vague:
			_places.erase(e)
	for e: Node3D in vague:
		var ici := e.global_position
		if not _places.has(e) or ici.distance_to(_places[e][0]) > 1.0 or _a_plat(ici) < 6.0:
			_places[e] = [ici, _temps, false]
		elif not _places[e][2] and _temps - float(_places[e][1]) >= IMMOBILE_S:
			_places[e][2] = true
			_noter("IMMOBILE | %s en %s depuis %.0f s, à %.0f m du héros, en vue %s" % [e.name, ici.snappedf(0.1), _temps - float(_places[e][1]), _a_plat(ici), _mains.en_vue(e)])


# --- Une image --------------------------------------------------------------------------

func _cerveau() -> void:
	var vague := _vague()
	for e in _vus.keys():
		if not is_instance_valid(e) or not e.est_vivant():
			if _vus[e]:
				_abattus += 1
			_vus.erase(e)
	for e in vague:
		_vus[e] = true
	var ici := _heros.global_position
	var proches := _proches(ECART_M)
	# L'infernal frappe à 5,8 m devant lui (2,8 + 3 m de zone), 35 % de la vie : plus loin de lui.
	for e: Node in _proches(ECART_INFERNAL_M):
		if not e in proches and e.get("zone") is Dictionary:
			proches.append(e)
	var cible := _cible(vague, proches)
	# 1. Un coup annoncé au sol, et il est dedans : il en sort (après son temps de réaction).
	var zones: Array = _mains.coups_annonces(ici, 25.0).filter(func(z: Array) -> bool:
		if not _zones_vues.has(z[0]):
			_zones_vues[z[0]] = _temps
		return _temps - float(_zones_vues[z[0]]) >= REACTION)
	if zones.any(func(z: Array) -> bool: return z[1].call(ici)):
		if _fuite == null or _temps - _fuite_a > 0.5 or zones.any(func(z: Array) -> bool: return z[1].call(_fuite)):
			_fuite = _mains.sortie(zones, proches, POSTE, 7.0)
			_fuite_a = _temps
			_esquives += 1
			if _esquives <= 5 or _esquives % 10 == 0:
				_noter("coup annoncé (%s) : il en sort, vers %s" % [", ".join(zones.map(func(z: Array) -> String: return z[0])), _fuite])
		# Le coup vient de devant (il tire sur celui qui frappe) : la roulade arrière l'en sort.
		if _mains.bondir_en_arriere(zones):
			_roulades += 1
			if _roulades <= 5 or _roulades % 10 == 0:
				_noter("roulade arrière hors du coup (%s)" % ", ".join(zones.map(func(z: Array) -> String: return z[0])))
			return
		if _fuite != null:
			_courir_vers(_fuite, cible)
			var presse: bool = zones.any(func(z: Array) -> bool: return z[1].call(ici) and float(z[2]) < 0.6)
			var vers: Vector3 = ((_fuite as Vector3) - ici) * Vector3(1, 0, 1)
			if presse and vers.length() > 0.5 and vers.normalized().dot(_combat._devant()) > 0.7 and _mains.lancer("dash"):
				_dashs += 1
			return
	_fuite = null
	# 2. Trop près : il s'écarte vers une place libre, loin d'eux, sans mur derrière lui.
	if not proches.is_empty():
		if _ecart == null or _temps - _ecart_a > 0.6 or _a_plat(_ecart) < 1.0:
			_ecart = _mains.sortie(zones, proches, POSTE, 8.0)
			_ecart_a = _temps
		if _ecart != null:
			_reculs += 1
			_courir_vers(_ecart, cible)
		_tirer(cible)
		return
	_ecart = null
	# 3. Personne de près : il tire, ou va au-devant, ou rentre au poste.
	if cible == null and not vague.is_empty():
		_sans_cible_depuis += 1.0 / 60.0
		if _sans_cible_depuis > ATTENTE_S:
			var loin: Node3D = _plus_proche(vague)
			if loin != null:
				var pas: Vector3 = _mains.prochain_pas(loin.global_position)
				_mains.aller_vers(pas)
				_mains.tourner_vers(pas)
	elif vague.is_empty() and _a_plat(POSTE) > 4.0 and _temps - _frappe_a > 3.0:
		var retour: Vector3 = _mains.prochain_pas(POSTE)  # personne : il rentre au poste, et s'y repose
		_mains.aller_vers(retour)
		_mains.tourner_vers(retour)
	if cible != null:
		_sans_cible_depuis = 0.0
		# Un mur entre eux, ou quelqu'un d'autre qui prend tous les clics : il change de place.
		if not _mains.en_vue(cible) or _mains.sans_viser(cible) > 2.5 or _mains.tire_pour_rien(cible) > 4.0:
			var approche: Vector3 = _mains.prochain_pas(cible.global_position)
			_mains.aller_vers(approche)
			_mains.cibler(cible, 1.0)
			_mains.tourner_vers(cible.global_position)
			return
		# Personne à moins de quinze mètres : le temps d'une boule de feu, son plus gros coup.
		if _proches(15.0).is_empty() and _mains.vise(cible) and _mains.incanter("boule_de_feu"):
			_mains.tourner_vers(cible.global_position)
			return
		_tirer(cible)


# Personne : ce qu'il a de mieux dans le sac, à manger, puis les corps autour du poste (F), puis le poste.
func _hors_combat() -> void:
	if _vivres.s_equiper_si_mieux(false) or _vivres.manger_si_il_faut(false):
		return
	var corps: Array = _vivres.corps_a_fouiller(POSTE, 30.0).filter(func(c: Node) -> bool: return int(_fouilles_de.get(c, 0)) < 3)
	if not corps.is_empty():
		var c: Node3D = corps[0]
		var bord: float = c.distance_bord(_heros.global_position) if c.has_method("distance_bord") else _a_plat(c.global_position)
		if bord > 4.5:
			var pas: Vector3 = _mains.prochain_pas(c.global_position)
			_mains.aller_vers(pas)
			_mains.tourner_vers(pas)
		elif _temps - _fouille_a > 1.0:
			_fouille_a = _temps
			_fouilles += 1
			_fouilles_de[c] = int(_fouilles_de.get(c, 0)) + 1
			_mains.taper("fouiller")
		return
	_cerveau()


# Tourné vers sa cible s'il peut fuir de côté ; dos à elle si la place est derrière lui.
func _courir_vers(point: Vector3, cible: Node3D) -> void:
	_mains.aller_vers(point)
	var vers := (point - _heros.global_position) * Vector3(1, 0, 1)
	if cible == null or vers.length() < 0.3 or absf(_mains.devant().signed_angle_to(vers, Vector3.UP)) > deg_to_rad(110.0):
		_mains.tourner_vers(point)
	else:
		_mains.tourner_vers(cible.global_position)


func _tirer(cible: Node3D) -> void:
	if cible == null:
		return
	_mains.cibler(cible, 1.0)
	_mains.tourner_vers(cible.global_position)
	if not _mains.vise(cible):
		return  # ses tirs iraient sur un autre : un mannequin, le dernier visé
	_mains.lancer("coup_puissant")
	_mains.lancer("fleche_explosive")
	_mains.lancer("tir_en_eventail")
	_mains.lancer("coup_rapide")


# Ceux de la vague en vie, et ceux qui l'attaquent de près (un ennemi d'ailleurs).
func _vague() -> Array:
	var liste := []
	var vagues := _arbre.get_first_node_in_group("vagues")
	if vagues != null and vagues.has_method("ennemis_vivants"):
		for e: Variant in vagues.ennemis_vivants():
			if is_instance_valid(e) and e.est_vivant():
				liste.append(e)
	for e: Node in _proches(8.0):
		if not e in liste:
			liste.append(e)
	return liste


func _proches(rayon: float) -> Array:
	var liste := []
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if e is Node3D and (e as Node3D).is_inside_tree() and e.has_method("est_vivant") and e.est_vivant() \
				and not _mannequin(e) and _a_plat((e as Node3D).global_position) < rayon:
			liste.append(e)
	return liste


# Le plus proche à portée ; s'il est frappé, celui qui est sur lui d'abord.
func _cible(vague: Array, proches: Array) -> Node3D:
	if not proches.is_empty():
		return _plus_proche(proches)
	var dans := vague.filter(func(e: Node3D) -> bool: return _a_plat(e.global_position) < PORTEE_M)
	return _plus_proche(dans)


func _plus_proche(liste: Array) -> Node3D:
	var meilleur: Node3D = null
	for e: Node3D in liste:
		if meilleur == null or _a_plat(e.global_position) < _a_plat(meilleur.global_position):
			meilleur = e
	return meilleur


# --- Outils ------------------------------------------------------------------------------

func _mannequin(e: Node) -> bool:
	var script: Script = e.get_script()
	return script != null and script.resource_path.ends_with("/mannequin.gd")


func _a_plat(point: Vector3) -> float:
	return Vector2(_heros.global_position.x - point.x, _heros.global_position.z - point.z).length()


func _vivant() -> bool:
	if not is_instance_valid(_heros) or not _heros.is_inside_tree():
		return false
	var combat := _heros.get_node_or_null("CombatJoueur")
	return combat != null and combat.est_vivant()


func _etape_passee(cle: String) -> bool:
	var histoire := _arbre.root.get_node_or_null("Histoire")
	if histoire == null or histoire.get("deroulement") == null:
		return false
	return histoire.deroulement.cle_de_l_etape() != cle


func _arme() -> String:
	return str(_arbre.root.get_node("Joueur").personnage.equipement.obtenir("arme"))


func _barre() -> String:
	var ids: PackedStringArray = []
	for id in ["coup_puissant", "coup_rapide", "dash", "roulade", "fleche_explosive", "tir_en_eventail"]:
		ids.append("%s→%s" % [id, str(_mains.case_de(id) + 1) if _mains.case_de(id) >= 0 else "absent"])
	return ", ".join(ids)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q10 : " + texte)
	else:
		print("q10 : " + texte)
