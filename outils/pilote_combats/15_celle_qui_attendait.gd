extends RefCounted
## =============================================================================
## 15_celle_qui_attendait.gd — Quête 15 pour le pilote de l'alpha : le chemin du retour
## =============================================================================
## Aucun combat imposé. « oeuf », « sorcier » et « tour » se prennent sur le chemin et ne
## retiennent rien : resté assez longtemps près du lieu, l'étape passe seule (en_chemin.gd,
## « laisse_apres_s »). Il marche donc jusqu'au bord de chaque lieu et y attend, à ECART_M de
## lui : un portail ouvert l'emporterait. Attaqué, tireurs compris, il se bat (defense.gd).
## « route » (parler à quelqu'un) est au pilote de l'alpha.
## Interface : debut, image, fin. Rien n'est écrit dans le jeu.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Defense := preload("res://outils/pilote_combats/defense.gd")

const QUETE := "15_celle_qui_attendait"
const ETAPES := ["oeuf", "sorcier", "tour"]
const ECART_M := 16.0
const ETAPE_MAX_S := 420.0

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _mains
var _vivres
var _defense
var _cle := ""
var _lieu := Vector3.ZERO
var _temps := 0.0
var _depart := 0.0
var _arrive := -1.0
var _bas := 1.0
var _coince_ici := Vector3.ZERO
var _coince_t := 0.0
var _sauts := 0


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


func debut(pilote: SceneTree, etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de()
	var lieu: Array = etape.get("lieu", [])
	if not sait(_cle) or lieu.size() != 3:
		return false
	# Ce module ne sait que passer à côté : une étape qui ne se laisse plus (l'œuf à couver, le haut de la
	# tour, depuis le soir du 31 décembre) est au pilote commun. Le sorcier, lui, passe en y allant.
	var regle: Dictionary = etape["en_chemin"] if etape.get("en_chemin") is Dictionary else {}
	if not regle.has("laisse_apres_s") and not regle.has("depasse") and not _cle.ends_with("/sorcier"):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		return false
	_mains = Mains.new(pilote, _heros)
	_mains.noter = noter
	_vivres = Vivres.new(_mains, pilote, _heros)
	_vivres.noter = noter
	_defense = Defense.new(_mains, _vivres, pilote, _heros)
	_lieu = Vector3(float(lieu[0]), float(lieu[1]), float(lieu[2]))
	_depart = _temps
	_arrive = -1.0
	_noter("étape %s : vers %s, à %.0f m" % [_cle, _lieu, _loin()])
	return true


func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _cle_de() != _cle or not _vivant() or _temps - _depart > ETAPE_MAX_S:
		return false
	_temps += 1.0 / 60.0
	var stats: Node = _heros.get_node("StatsVitales")
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	if not _defense.jouer():
		if _loin() > ECART_M:
			_marcher(_lieu)
		else:
			if _arrive < 0.0:
				_arrive = _temps
				_noter("arrivé près du lieu, en %.0f s ; il attend" % (_temps - _depart))
			_vivres.manger_si_il_faut(false, 0.9)
	_mains.appliquer(1.0 / 60.0)
	return true


func fin(_pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	bilan = {"etape": _cle, "finie": _cle_de() != _cle, "mort": not _vivant(), "duree_s": roundi(_temps - _depart),
		"vie_au_plus_bas": roundi(_bas * 100.0), "sauts": _sauts, "abattus": _defense.abattus, "bues": _vivres.bues}
	_noter("étape %s %s en %d s, vie au plus bas %d %%" % [_cle, "finie" if bilan["finie"] else "PAS finie", bilan["duree_s"], bilan["vie_au_plus_bas"]])


func _marcher(ou: Vector3) -> void:
	var pas: Vector3 = _mains.prochain_pas(ou)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)
	if _temps - _coince_t > 1.5:
		if _heros.global_position.distance_to(_coince_ici) < 0.6:
			_sauts += 1
			_mains.sauter()
			_mains.suivre_de_pres()
		_coince_ici = _heros.global_position
		_coince_t = _temps


func _loin() -> float:
	return Vector2(_heros.global_position.x - _lieu.x, _heros.global_position.z - _lieu.z).length()


func _cle_de() -> String:
	var histoire: Node = _arbre.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


func _vivant() -> bool:
	return is_instance_valid(_heros) and _heros.is_inside_tree() and _heros.get_node("CombatJoueur").est_vivant()


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q15 : " + texte)
	else:
		print("q15 : " + texte)
