extends RefCounted
## =============================================================================
## 10b_les_sept_feux.gd — Quête 10 bis pour le pilote de l'alpha : les feux d'alarme, à l'arbalète
## =============================================================================
## Les quatre étapes de 10b_les_sept_feux.json :
##   « torche », « colline », « carrefour » : le bûcher de rang « feu » (réglages de l'étape) doit
##     prendre (histoire_acte2b/les_feux.gd regarde le bûcher lui-même). Comme un joueur qui lit
##     l'écran (lieux/feux/feux.gd, lu) :
##       - les mains vides : au feu allumé le plus proche (le brasero de la fourche, ou un bûcher
##         pris), ou à la torche posée au sol si elle est plus près ; F (une source, comme le clic
##         droit) ;
##       - la torche morte (soufflée par un garde) : près d'un feu, elle se ranime ;
##       - le bûcher a des gardes en vie : il pose la torche (F) avant d'être à leur portée, les
##         abat à l'arbalète de loin (clic droit, coup_puissant et coup_rapide), s'écarte quand
##         l'un vient trop près, sort de la bande de la charge et du cône du souffle quand ils
##         s'annoncent (coup_de_garde.gd, touche() : ce que montre le sol), puis reprend la torche ;
##       - torche vive en main : contre le bois, il reste là sans bouger jusqu'à ce qu'il prenne ;
##   « repli » : à pied jusqu'à la porte de guerre (« lieu » de l'étape, « rayon_m »).
## Ses mains : mains_10_13.gd. Rien n'est écrit dans le jeu, rien n'est créé : le porteur du
## héros est lu s'il existe (lieux/porteur.gd), jamais fait.
## Interface du pilote de l'alpha : debut(pilote, etape), image(pilote, etape), fin(pilote, etape).

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")

const QUETE := "10b_les_sept_feux"
const ETAPES := ["torche", "colline", "carrefour", "repli"]
const LIEU := "feux"
const ETAPE_MAX_S := 900.0
const PRENDRE_M := 2.0          # d'une source : le brasero se prend à 3,6 m, un bûcher à 4,4 m
const RAMASSER_M := 1.2         # la torche au sol
const CONTRE_M := 2.4           # le bois prend à 3,2 m (« contre_m ») : un peu plus près
const F_S := 0.7
const REACTION := 0.25
const TIR_M := 26.0             # il tire les gardes de là
const TROP_PRES_M := 10.0       # la charge part de 10 m, le souffle de 7,5 m (« part_a_m »)
const POSER_M := 34.0           # la torche posée avant d'arriver à eux

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _combat: Node
var _mains
var _vivres
var _frappe_a := -100.0
var _lieu: Node3D
var _cle := ""
var _rang := 0
var _but := Vector3.ZERO
var _rayon_but := 10.0
var _temps := 0.0
var _depart := 0.0
var _idee := ""
var _f_a := -100.0
var _coince_ici := Vector3.ZERO
var _coince_t := 0.0
var _sauts := 0
var _zones_vues := {}
var _fuite: Variant = null
var _fuite_a := -100.0
var _ecart: Variant = null
var _ecart_a := -100.0
var _esquives := 0
var _dashs := 0
var _abattus := 0
var _vus := {}
var _coups := 0
var _vie_avant := -1
var _bas := 1.0
var _soufflee := 0
var _derniere_ligne := -100.0
var _echec := ""


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


## Interface du pilote de l'alpha (outils/LISEZMOI.md).
func debut(pilote: SceneTree, etape: Dictionary) -> bool:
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
	_depart = _temps
	_echec = ""
	_idee = ""
	var id := _cle.get_slice("/", 1)
	if id == "repli":
		var lieu: Array = etape.get("lieu", [-75, 0, -203])
		_but = Vector3(float(lieu[0]), float(lieu[1]), float(lieu[2]))
		_rayon_but = maxf(float(etape.get("rayon_m", 15.0)) - 4.0, 3.0)
		_noter("repli : à pied jusqu'à %s (%.0f m)" % [_but, _a_plat(_but)])
		return true
	_rang = int(etape.get("reglages", {}).get("feu", 1))
	var attente := 0
	while _lieu == null or not is_instance_valid(_lieu):
		_lieu = LieuVivant.trouver(pilote, LIEU)
		if _lieu != null or attente > 20 * 60:
			break
		attente += 1
		await _mains.image_suivante()
		_temps += 1.0 / 60.0
	if _lieu == null:
		_echec = "JEU : pas de lieu « %s » sur la carte" % LIEU
		_noter(_echec)
		return true
	var stats: Node = _heros.get_node("StatsVitales")
	_noter("étape %s : le feu %d (%s), à %.0f m, %d gardes en vie ; vie %d / %d, arme « %s », barre : %s" % [_cle, _rang,
		_lieu.fiche["buchers"][_rang - 1].get("nom", "?"), _a_plat(_bucher().global_position), _gardes_du(_bucher()).size(),
		stats.pv_courants, stats.pv_max, _arme(), _barre()])
	return true


func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _echec != "" or _etape_passee() or not _vivant() or _temps - _depart > ETAPE_MAX_S:
		return false
	var stats: Node = _heros.get_node("StatsVitales")
	if _vie_avant >= 0 and stats.pv_courants < _vie_avant:
		_coups += 1
		_frappe_a = _temps
	_vie_avant = stats.pv_courants
	var menace := _temps - _frappe_a < 4.0 or (_lieu != null and _gardes().any(func(g: Node3D) -> bool: return _a_plat(g.global_position) < 20.0))
	if _vivres.image(menace) or _vivres.manger_si_il_faut(menace) or _vivres.boire_si_il_faut():
		_mains.appliquer(1.0 / 60.0)
		_temps += 1.0 / 60.0
		return true
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	if _cle.ends_with("/repli"):
		if _a_plat(_but) > _rayon_but:
			_penser("au repli")
			_marcher(_but)
	else:
		_compter_les_morts()
		_cerveau()
	if _temps - _derniere_ligne >= 20.0:
		_derniere_ligne = _temps
		_noter("%.0f s : « %s », vie %d %%, %s, %d gardes en vie, %d abattus, %d coups reçus" % [_temps - _depart, _idee,
			roundi(100.0 * stats.pv_courants / maxf(stats.pv_max, 1.0)), _en_main(), _gardes().size(), _abattus, _coups])
	_mains.appliquer(1.0 / 60.0)
	_temps += 1.0 / 60.0
	return true


func fin(_pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	bilan = {"etape": _cle, "finie": _etape_passee(), "mort": not _vivant(), "duree_s": roundi(_temps - _depart),
		"abattus": _abattus, "coups_recus": _coups, "vie_au_plus_bas": roundi(_bas * 100.0), "esquives": _esquives,
		"dashs": _dashs, "torche_soufflee": _soufflee, "echec": _echec, "gestes": _mains.gestes.duplicate() if _mains != null else {}}
	_noter("étape %s %s en %d s : %d gardes abattus, %d coups reçus, vie au plus bas %d %%, %d esquives, %d dashs%s" % [_cle,
		"finie" if bilan["finie"] else ("PAS finie, héros mort" if bilan["mort"] else "PAS finie"), bilan["duree_s"], _abattus,
		_coups, bilan["vie_au_plus_bas"], _esquives, _dashs, (" ; " + _echec) if _echec != "" else ""])


func _cle_de(pilote: SceneTree) -> String:
	var histoire: Node = pilote.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


# --- Une image ---------------------------------------------------------------------------

func _cerveau() -> void:
	var bucher := _bucher()
	if bucher.allume:
		_penser("le feu %d a pris" % _rang)
		return
	var ici := _heros.global_position
	var gardes := _gardes()
	var proches := gardes.filter(func(g: Node3D) -> bool: return _a_plat(g.global_position) < TROP_PRES_M)
	var cible := _plus_proche(gardes.filter(func(g: Node3D) -> bool: return _a_plat(g.global_position) < TIR_M + 4.0))
	# 1. Un coup de garde annoncé, et il est dessous : il en sort.
	var zones: Array = _mains.coups_annonces(ici, 25.0).filter(func(z: Array) -> bool:
		if not _zones_vues.has(z[0]):
			_zones_vues[z[0]] = _temps
		return _temps - float(_zones_vues[z[0]]) >= REACTION)
	for nom: String in _zones_vues.keys():
		if not zones.any(func(z: Array) -> bool: return z[0] == nom) and _temps - float(_zones_vues[nom]) > 3.0:
			_zones_vues.erase(nom)
	if zones.any(func(z: Array) -> bool: return z[1].call(ici)):
		if _fuite == null or _temps - _fuite_a > 0.4 or zones.any(func(z: Array) -> bool: return z[1].call(_fuite)):
			_fuite = _mains.sortie(zones, gardes, ici, 6.0)
			_fuite_a = _temps
			_esquives += 1
			if _esquives <= 5 or _esquives % 10 == 0:
				_noter("coup annoncé (%s) : il en sort, vers %s" % [", ".join(zones.map(func(z: Array) -> String: return z[0])), _fuite])
		if _mains.bondir_en_arriere(zones):
			_noter("roulade arrière hors du coup (%s)" % ", ".join(zones.map(func(z: Array) -> String: return z[0])))
			return
		if _fuite != null:
			_penser("sortir du coup")
			_mains.aller_vers(_fuite)
			_mains.tourner_vers(_fuite)
			var presse: bool = zones.any(func(z: Array) -> bool: return z[1].call(ici) and float(z[2]) < 0.5)
			var vers: Vector3 = ((_fuite as Vector3) - ici) * Vector3(1, 0, 1)
			if presse and vers.length() > 0.5 and vers.normalized().dot(_mains.devant()) > 0.7 and _mains.lancer("dash"):
				_dashs += 1
			return
	_fuite = null
	var porteur := _heros.get_node_or_null("Porteur")
	var tenue: Node3D = porteur.porte() if porteur != null else null
	var gardes_du_feu := _gardes_du(bucher)
	# 2 bis. Sur la route, ceux qui l'attaquent (les squelettes du château, du tumulus) : il les
	# tire en s'écartant, la torche en main.
	var assaillants := _assaillants(14.0).filter(func(e: Node3D) -> bool: return not e in gardes)
	if not assaillants.is_empty():
		var lui := _plus_proche(assaillants)
		if _a_plat(lui.global_position) < 7.0:
			if _ecart == null or _temps - _ecart_a > 0.6 or _a_plat(_ecart) < 1.0:
				_ecart = _mains.sortie(zones, assaillants, bucher.global_position, 8.0)
				_ecart_a = _temps
			if _ecart != null:
				_mains.aller_vers(_ecart)
		_penser("tirer ceux qui l'attaquent en route")
		_tirer(lui)
		return
	# 2. Des gardes : la torche posée avant eux, puis il les tire de loin.
	if not gardes.is_empty() and (not gardes_du_feu.is_empty() or cible != null):
		var visee: Node3D = cible if cible != null else _plus_proche(gardes_du_feu)
		if tenue != null and _a_plat(visee.global_position) < POSER_M:
			_penser("poser la torche avant les gardes")
			_taper_f()
			return
		if not proches.is_empty():
			if _ecart == null or _temps - _ecart_a > 0.6 or _a_plat(_ecart) < 1.0:
				_ecart = _mains.sortie(zones, proches, ici - (visee.global_position - ici), 9.0)
				_ecart_a = _temps
			if _ecart != null:
				_penser("s'écarter des gardes")
				_mains.aller_vers(_ecart)
			_tirer(visee)
			return
		_ecart = null
		if _a_plat(visee.global_position) > TIR_M:
			_penser("aller à portée des gardes")
			_marcher(visee.global_position)
			return
		# La colline entre eux (le jeu dit « pas de vue ») : il monte jusqu'à le voir.
		if not _en_vue(visee):
			_penser("monter jusqu'à voir le garde")
			_marcher(visee.global_position)
			return
		_penser("tirer les gardes")
		_tirer(visee)
		return
	# 3. Les mains vides : du feu, au plus près.
	if tenue == null:
		var torche: Node3D = _lieu.torche
		var source := _feu_le_plus_proche()
		if torche.visible and torche.libre() and _lieu.vive and _a_plat(torche.global_position) < _a_plat(source):
			_penser("reprendre la torche au sol")
			if _a_plat(torche.global_position) > RAMASSER_M:
				_marcher(torche.global_position)
			else:
				_taper_f()
			return
		_penser("prendre une torche au feu")
		if _a_plat(source) > PRENDRE_M:
			_marcher(source)
		else:
			_taper_f()
		return
	# 4. La torche morte : un feu la ranime.
	if not _lieu.vive:
		_penser("ranimer la torche")
		var feu := _feu_le_plus_proche()
		if _a_plat(feu) > float(_lieu.fiche.get("ranime_m", 4.5)) - 1.5:
			_marcher(feu)
		return
	# 5. Contre le bois, et ne plus bouger.
	if _a_plat(bucher.global_position) > CONTRE_M or absf(bucher.global_position.y - ici.y) > 3.5:
		_penser("porter le feu au bûcher %d" % _rang)
		_marcher(bucher.global_position)
		return
	_penser("contre le bois du feu %d (%.0f %%)" % [_rang, 100.0 * float(bucher.prise)])
	_mains.tourner_vers(bucher.global_position)


func _taper_f() -> void:
	if _temps - _f_a < F_S:
		return
	_f_a = _temps
	_mains.taper("fouiller")


func _marcher(ou: Vector3) -> void:
	var pas: Vector3 = _mains.prochain_pas(ou)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)
	if _temps - _coince_t > 1.5:
		if _heros.global_position.distance_to(_coince_ici) < 0.6:
			_sauts += 1
			_mains.sauter()
			if _sauts <= 3 or _sauts % 20 == 0:
				_noter("bloqué en %s vers %s (%d fois) : un saut" % [_heros.global_position.snappedf(0.1), ou.snappedf(0.1), _sauts])
		_coince_ici = _heros.global_position
		_coince_t = _temps


func _tirer(cible: Node3D) -> void:
	if cible == null:
		return
	_mains.cibler(cible, 1.0)
	_mains.tourner_vers(cible.global_position)
	_mains.lancer("coup_puissant")
	_mains.lancer("fleche_explosive")
	_mains.lancer("tir_en_eventail")
	_mains.lancer("coup_rapide")


func _penser(idee: String) -> void:
	if idee.get_slice(" (", 0) != _idee.get_slice(" (", 0):
		_noter("idée : %s, en %s, %s" % [idee, _heros.global_position.snappedf(0.1), _en_main()])
	_idee = idee


# --- Ce qu'il voit ---------------------------------------------------------------------------

func _bucher() -> Node3D:
	return _lieu.buchers[_rang - 1]


func _gardes_du(bucher: Node3D) -> Array:
	return bucher.gardes.filter(func(g: Variant) -> bool: return is_instance_valid(g) and g.est_vivant())


func _gardes() -> Array:
	var debout := []
	for b: Node3D in _lieu.buchers:
		debout.append_array(_gardes_du(b))
	return debout


func _en_vue(e: Node3D) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(_heros.global_position + Vector3.UP * 1.4, e.global_position + Vector3.UP * 1.0)
	rayon.exclude = [_heros.get_rid()]
	var choc := _heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	return choc.is_empty() or choc["collider"] == e or choc["collider"] is CharacterBody3D


func _assaillants(rayon: float) -> Array:
	var liste := []
	for e: Node in _arbre.get_nodes_in_group("ennemis"):
		if e is Node3D and (e as Node3D).is_inside_tree() and e.has_method("est_vivant") and e.est_vivant() \
				and _a_plat((e as Node3D).global_position) < rayon and not str(e.get_script().resource_path if e.get_script() else "").ends_with("/mannequin.gd"):
			liste.append(e)
	return liste


func _compter_les_morts() -> void:
	for g in _vus.keys():
		if not is_instance_valid(g) or not g.est_vivant():
			_abattus += 1
			_noter("garde abattu (%d)" % _abattus)
			_vus.erase(g)
	for g in _gardes():
		_vus[g] = true


# Le brasero, ou un bûcher pris à moins de 14 m de haut d'écart : le plus près à plat.
func _feu_le_plus_proche() -> Vector3:
	var mieux: Vector3 = _lieu.source.global_position
	for b: Node3D in _lieu.buchers:
		if b.allume and absf(b.global_position.y - _heros.global_position.y) < 14.0 and _a_plat(b.global_position) < _a_plat(mieux):
			mieux = b.global_position
	return mieux


func _en_main() -> String:
	var porteur := _heros.get_node_or_null("Porteur")
	if porteur == null or porteur.porte() == null:
		return "mains vides"
	return "torche %s" % ("vive" if _lieu != null and _lieu.vive else "morte")


func _plus_proche(liste: Array) -> Node3D:
	var meilleur: Node3D = null
	for e: Node3D in liste:
		if meilleur == null or _a_plat(e.global_position) < _a_plat(meilleur.global_position):
			meilleur = e
	return meilleur


func _a_plat(point: Vector3) -> float:
	return Vector2(_heros.global_position.x - point.x, _heros.global_position.z - point.z).length()


func _vivant() -> bool:
	return is_instance_valid(_heros) and _heros.is_inside_tree() and _combat != null and _combat.est_vivant()


func _etape_passee() -> bool:
	return _cle_de(_arbre) != _cle


func _arme() -> String:
	return str(_arbre.root.get_node("Joueur").personnage.equipement.obtenir("arme"))


func _barre() -> String:
	var ids: PackedStringArray = []
	for id in ["coup_puissant", "coup_rapide", "dash", "roulade", "fleche_explosive", "tir_en_eventail"]:
		ids.append("%s→%s" % [id, str(_mains.case_de(id) + 1) if _mains.case_de(id) >= 0 else "absent"])
	return ", ".join(ids)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q10b : " + texte)
	else:
		print("q10b : " + texte)
