extends RefCounted
## =============================================================================
## 10_les_dix_vagues.gd — Quête 10 pour le pilote de l'alpha : tenir le château à l'arbalète
## =============================================================================
## Les étapes où l'armée vient (« armee », « premieres », « milieu », « dernieres », « chute » de
## 10_les_dix_vagues.json) : une vague est tenue quand tous ses ennemis sont morts
## (dix_vagues.gd note « passage : vague N sur 10 tenue »). Comme un archer qui défend :
##   - il garde son poste dans la cour (« lieu » des étapes : 81, 0, 9) entre deux vagues, et
##     s'y repose (la vie remonte hors combat) ;
##   - une vague là : il prend le plus proche de ceux de la vague (ou celui qui le frappe), à
##     portée d'arbalète, d'un clic droit (le tir simple part seul), se tourne vers lui (A/D) et
##     tape les cases de coup_puissant et coup_rapide (qui tirent) ;
##   - quelqu'un à moins de RECUL_M : il recule en tirant (W/S/Q/E, sans quitter le château de
##     plus de LAISSE_M), dash s'il est pris de près et blessé ;
##   - personne à portée depuis ATTENTE_S : il va au-devant, jusqu'à portée, puis revient.
## L'étape « mercenaires » (un choix : parler à Thibault) et « noms », « repli » (parler, aller)
## sont celles du pilote de l'alpha. Rien n'est écrit dans le jeu : mains_10_13.gd.
##   var m = load("res://outils/pilote_combats/10_les_dix_vagues.gd").new()
##   if m.sait(cle): var dit: String = await m.jouer(arbre, cle, etape)
## Bilan : vagues tenues pendant qu'il jouait, ennemis abattus (signal « ennemi_mort »
## n'existe pas partout : il compte ceux de la vague qui meurent), vie au plus bas, morts.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")

const QUETE := "10_les_dix_vagues"
const ETAPES := ["armee", "premieres", "milieu", "dernieres", "chute"]
const POSTE := Vector3(81.0, 0.0, 9.0)
const PORTEE_M := 30.0        # le tir : 40 m (capacites.json) ; un peu moins pour toucher
const RECUL_M := 5.0
const LAISSE_M := 28.0
const ATTENTE_S := 15.0
const ETAPE_MAX_S := 2400.0   # quatre vagues et leurs pauses (90 s) au plus

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _combat: Node
var _mains
var _temps := 0.0
var _tenues := 0
var _abattus := 0
var _bas := 1.0
var _reculs := 0
var _dashs := 0
var _sans_cible_depuis := 0.0
var _vus := {}               # ennemi -> vivant à la dernière image
var _derniere_ligne := -100.0
var _frappe_a := -100.0
var _vie_avant := -1


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


func jouer(arbre: SceneTree, cle: String, _etape: Dictionary) -> String:
	_arbre = arbre
	_heros = arbre.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		return "pas de héros sur la carte"
	_combat = _heros.get_node("CombatJoueur")
	_mains = Mains.new(arbre, _heros)
	_mains.noter = noter
	var debug := arbre.root.get_node("Debug")
	debug.ligne_notee.connect(_sur_ligne)
	var depart := _temps
	var stats: Node = _heros.get_node("StatsVitales")
	_noter("étape %s : poste dans la cour %s, arme « %s », vie %d / %d ; barre : %s" % [cle, POSTE, _arme(), stats.pv_courants, stats.pv_max, _barre()])
	while not _etape_passee(cle) and _temps - depart < ETAPE_MAX_S and _vivant():
		_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
		if _vie_avant >= 0 and stats.pv_courants < _vie_avant:
			_frappe_a = _temps
		_vie_avant = stats.pv_courants
		_cerveau()
		if _temps - _derniere_ligne >= 20.0:
			_derniere_ligne = _temps
			var vague := _vague()
			_noter("%.0f s : %d de la vague en vie, vie %d %%, à %.0f m du poste, %d vagues tenues, %d abattus" % [_temps - depart,
				vague.size(), roundi(100.0 * stats.pv_courants / maxf(stats.pv_max, 1.0)), _a_plat(POSTE), _tenues, _abattus])
		_mains.appliquer(1.0 / 60.0)
		await _arbre.physics_frame
		_avancer_l_horloge(1.0 / 60.0)
	_mains.lacher_tout()
	if debug.ligne_notee.is_connected(_sur_ligne):
		debug.ligne_notee.disconnect(_sur_ligne)
	bilan = {"etape": cle, "finie": _etape_passee(cle), "mort": not _vivant(), "duree_s": roundi(_temps - depart), "tenues": _tenues,
		"abattus": _abattus, "vie_au_plus_bas": roundi(_bas * 100.0), "reculs": _reculs, "dashs": _dashs, "gestes": _mains.gestes.duplicate()}
	var dit := "étape %s %s en %d s : %d vagues tenues, %d abattus, vie au plus bas %d %%, %d reculs, %d dashs" % [cle,
		"finie" if bilan["finie"] else ("PAS finie, héros mort" if bilan["mort"] else "PAS finie, temps passé"), bilan["duree_s"],
		_tenues, _abattus, bilan["vie_au_plus_bas"], _reculs, _dashs]
	_noter(dit)
	return dit


func _sur_ligne(texte: String) -> void:
	if texte.contains("passage : vague ") and texte.contains(" tenue"):
		_tenues += 1
		_noter("tenue : " + texte.left(120))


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
	var proches := _proches(RECUL_M)
	var cible := _cible(vague, proches)
	if not proches.is_empty():
		_reculer(proches)
	elif cible == null and not vague.is_empty():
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
		_mains.cibler(cible, 1.0)
		_mains.tourner_vers(cible.global_position)
		_mains.lancer("coup_puissant")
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


# À reculons, loin du milieu de ceux qui sont sur lui, sans s'éloigner du château.
func _reculer(proches: Array) -> void:
	var milieu := Vector3.ZERO
	for e: Node3D in proches:
		milieu += e.global_position
	milieu /= proches.size()
	var fuite := (_heros.global_position - milieu) * Vector3(1, 0, 1)
	fuite = fuite.normalized() if fuite.length() > 0.1 else -_mains.devant()
	if _a_plat(POSTE) > LAISSE_M:
		fuite = (fuite + (POSTE - _heros.global_position).normalized() * Vector3(1, 0, 1)).normalized()
	_mains.aller_vers(_heros.global_position + fuite * 5.0)
	_reculs += 1
	var stats: Node = _heros.get_node("StatsVitales")
	if proches.size() >= 2 and float(stats.pv_courants) / maxf(stats.pv_max, 1.0) < 0.5 \
			and fuite.dot(_combat._devant()) > 0.7 and _mains.lancer("dash"):
		_dashs += 1
		_noter("dash : %d sur lui, vie %d" % [proches.size(), stats.pv_courants])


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
	for id in ["coup_puissant", "coup_rapide", "dash"]:
		ids.append("%s→%s" % [id, str(_mains.case_de(id) + 1) if _mains.case_de(id) >= 0 else "absent"])
	return ", ".join(ids)


func _avancer_l_horloge(secondes: float) -> void:
	_temps += secondes
	if "_temps" in _arbre:
		_arbre.set("_temps", float(_arbre.get("_temps")) + secondes)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q10 : " + texte)
	else:
		print("q10 : " + texte)
