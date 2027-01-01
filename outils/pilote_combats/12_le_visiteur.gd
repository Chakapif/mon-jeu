extends RefCounted
## =============================================================================
## 12_le_visiteur.gd — Quête 12 pour le pilote de l'alpha : Morvan dans la cour
## =============================================================================
## L'étape « visiteur » (12_le_visiteur.json, scripts/histoire/acte3/visiteur.gd) n'a pas de
## combat : Morvan paraît quand le héros est dans la cour, parle, puis attend. Pas de menu :
## rester sans rien faire, c'est refuser (« choix:visiteur » : « reste »). La scène dure plus
## d'une minute (phrases, 25 s de silence, le geste, les portails) : le pilote de l'alpha, qui
## dit rouge après 60 s sans rien, la croirait bloquée. Ce module reste, au clavier :
##   - à plus de 25 m de la cour (30 m, « cour_m »), il y marche (W, A/D) ;
##   - puis il lâche tout, se tourne vers Morvan quand il paraît, et attend la fin de l'étape,
##     ATTENTE_MAX_S au plus. Il ne s'éloigne jamais (à 26 m, ce serait « dos »).
## Les étapes « arene », « sabres » et « labyrinthe » (une porte de la cour, un autre monde, un
## duel, le retour) sont jouées par 12_le_visiteur/portes.gd.
## « forge », « breche » et « maison » se prennent en chemin : il continue sa route, comme la fiche le
## permet. Il passe la porte de l'étape suivante (portes.gd), ou parle à Mélusine au marché
## (12_le_visiteur/parler.gd). S'il n'y arrive pas, il attend sur place que l'étape se laisse (tenir.gd).
## « nuit » : il va à la place et y reste en se battant ; elle finit quand tous sont abattus.
## « cour » : il y marche, en se battant s'il le faut (tenir.gd aussi).
## Interface du pilote de l'alpha : debut(pilote, etape), image(pilote, etape), fin(pilote, etape).
## Au journal (« noter ») : chaque temps de la scène (visiteur.gd, « temps »), le choix noté.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")

const MainsDesPortes := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Portes := preload("res://outils/pilote_combats/12_le_visiteur/portes.gd")

const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Tenir := preload("res://outils/pilote_combats/tenir.gd")
const Parler := preload("res://outils/pilote_combats/12_le_visiteur/parler.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const PLACES := ["cour", "breche", "maison", "nuit"]
const EN_CHEMIN := ["forge", "breche"]
const PLACE_MAX_S := 1000.0
const PORTES := ["arene", "sabres", "labyrinthe", "clairiere"]
const PORTE_MAX_S := 880.0
const QUETE := "12_le_visiteur"
const COUR := Vector3(66.5, 0.0, -8.0)   # acte3/scenes.json « visiteur », « cour »
const DANS_LA_COUR_M := 22.0
const MARCHE_MAX_S := 180.0
const ATTENTE_MAX_S := 240.0
const TEMPS := ["paraît", "parle", "attend", "geste", "portails", "parti"]

var noter := Callable()
var bilan := {}
var a_l_oeil := false          # le labyrinthe sans son plan : pour un essai, « oeil »

var _arbre: SceneTree
var _heros: CharacterBody3D
var _mains
var _temps := 0.0
var _la_scene: Node = null
var _cherche_a := -100.0
var _cle := ""
var _echec := ""
var _depart := 0.0
var _paru_a := -1.0
var _vu := -1
var _portes = null
var _tenir = null
var _parler = null
var _emporte := false
var _retour = null             # emporté par une porte ouverte de la cour : portes.gd le ramène
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")


func sait(cle: String) -> bool:
	return cle == QUETE + "/visiteur" or cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in PORTES + PLACES + EN_CHEMIN


## Interface du pilote de l'alpha (outils/LISEZMOI.md). debut : à pied jusqu'à la cour s'il
## en est loin (l'appel attend) ; image : il reste, tourné vers Morvan ; fin : le bilan.
func debut(pilote: SceneTree, _etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de(pilote)
	if not sait(_cle):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		_echec = "pas de héros sur la carte"
		return true
	_mains = Mains.new(pilote, _heros)
	_mains.noter = noter
	_depart = _temps
	_portes = null
	_tenir = null
	_parler = null
	var suite: Dictionary = _etape["en_chemin"] if _etape.get("en_chemin") is Dictionary else {}
	# Elles ne se laissent plus (le soir du 31 décembre) : les faire est au pilote commun.
	if _cle.get_slice("/", 1) in ["forge", "breche", "maison"] and not suite.has("porte") and not suite.has("parle") \
			and not suite.has("laisse_apres_s"):
		return false
	if _cle.get_slice("/", 1) in EN_CHEMIN and suite.has("porte"):
		_noter("étape %s : laissée en chemin, il va à la porte suivante" % _cle)
		_portes = Portes.new(MainsDesPortes.new(pilote), {"monde": suite["porte"]})
		return true
	if _cle.get_slice("/", 1) in PLACES:
		var la: Array = _etape["lieu"]
		var vivres := Vivres.new(_mains, pilote, _heros)
		vivres.noter = noter
		_tenir = Tenir.new(_mains, vivres, pilote, _heros, Vector3(float(la[0]), float(la[1]), float(la[2])))
		_tenir.noms = "NuitAuToit"
		_retour = Portes.new(MainsDesPortes.new(pilote), {})
		_tenir.detour = _retour.a_cote_des_portes
		if suite.has("parle"):
			_parler = Parler.new(_mains, _tenir.defense, pilote, _heros, Recit.pnj_de(str(suite["parle"])))
			_parler.detour = _retour.a_cote_des_portes
			return true
		_noter("étape %s : il va à sa place, à %.0f m, et la tient" % [_cle, _a_plat(Vector3(float(la[0]), 0.0, float(la[2])))])
		return true
	if _cle.get_slice("/", 1) in PORTES or str(_etape.get("script", "")).ends_with("derriere_la_porte.gd"):
		_portes = Portes.new(MainsDesPortes.new(pilote), _etape)
		_portes.a_l_oeil = a_l_oeil
		return true
	if _a_plat(COUR) > DANS_LA_COUR_M:
		var horloge := [_temps]
		var arreter := func() -> bool: return _etape_passee(_cle) or _scene() != null and _scene().get("morvan") != null
		var dit: String = await _mains.marcher(COUR, DANS_LA_COUR_M, MARCHE_MAX_S, arreter, horloge)
		_temps = float(horloge[0])
		if dit != "" and not _etape_passee(_cle) and _a_plat(COUR) > 30.0:
			_echec = "PILOTE : vers la cour, " + dit
			_noter(_echec)
			return true
	_mains.lacher_tout()
	_noter("dans la cour, à %.0f m du milieu : il attend sans bouger" % _a_plat(COUR))
	return true


func image(pilote: SceneTree, _etape: Dictionary) -> bool:
	if (_parler != null or _tenir != null) and _joueur_la(pilote) and _revenir(pilote):
		_temps += 1.0 / 60.0
		return true
	if _parler != null:
		_temps += 1.0 / 60.0
		if not _joueur_la(pilote):
			return false
		if _etape_passee(_cle):
			if _parler.ferme():
				return false
			_parler.fermer()  # la conversation se ferme avant la suite
		elif not _parler.jouer():
			_noter("%s : il attend que l'étape se laisse" % _parler.echec)
			_parler = null
		_mains.appliquer(1.0 / 60.0)
		return true
	if _tenir != null:
		_temps += 1.0 / 60.0
		if _etape_passee(_cle) or _temps - _depart > PLACE_MAX_S or not _joueur_la(pilote):
			return false
		_tenir.jouer()
		_mains.appliquer(1.0 / 60.0)
		return true
	if _portes != null:
		_temps += 1.0 / 60.0
		if _etape_passee(_cle) or _temps - _depart > PORTE_MAX_S or not _joueur_la(pilote):
			return false
		if not _portes.jouer(1.0 / 60.0):
			_echec = _portes.echec
			if _cle.get_slice("/", 1) == "breche":  # elle se laisse aussi en restant là
				_noter("%s : il attend sur place" % _echec)
				_portes._mains.lacher_tout()
				_portes = null
				var la: Array = _etape["lieu"]
				var vivres := Vivres.new(_mains, pilote, _heros)
				vivres.noter = noter
				_tenir = Tenir.new(_mains, vivres, pilote, _heros, Vector3(float(la[0]), float(la[1]), float(la[2])))
				return true
			return false
		_portes._mains.livrer()
		return true
	if _echec != "" or _etape_passee(_cle) or _temps - _depart > ATTENTE_MAX_S:
		return false
	var scene := _scene()
	var morvan: Node3D = scene.get("morvan") if scene != null else null
	if is_instance_valid(morvan) and morvan.visible:
		if _paru_a < 0.0:
			_paru_a = _temps
		_mains.tourner_vers(morvan.global_position)
	var temps := int(scene.get("temps")) if scene != null and scene.get("temps") != null else -1
	if temps != _vu:
		_vu = temps
		_noter("scène : %s, %.0f s après le début de l'attente%s" % [TEMPS[temps] if temps >= 0 and temps < TEMPS.size() else "pas de scène",
			_temps - _depart, (", Morvan à %.0f m" % _a_plat(morvan.global_position)) if is_instance_valid(morvan) else ""])
	_mains.appliquer(1.0 / 60.0)
	_temps += 1.0 / 60.0
	return true


# Une porte de la cour l'a pris au passage : il ressort par le portail du retour, puis reprend.
func _revenir(pilote: SceneTree) -> bool:
	var passage: Node = PassageMonde.de(pilote._joueur)
	if _retour == null or passage == null or not passage.ailleurs() or _temps - _depart > PLACE_MAX_S:
		if _emporte:
			_emporte = false
			_retour.lacher()
			_retour._mains.lacher_tout()
		return false
	if not _emporte:
		_emporte = true
		_mains.lacher_tout()
		_noter("pris par la porte de « %s » : il en revient" % passage.nom)
	_retour.jouer(1.0 / 60.0)
	_retour._mains.livrer()
	return true


func fin(_pilote: SceneTree, _etape: Dictionary) -> void:
	if _mains != null:
		_mains.lacher_tout()
	if _tenir != null:
		bilan = {"etape": _cle, "finie": _etape_passee(_cle), "duree_s": roundi(_temps - _depart), "abattus": _tenir.defense.abattus, "echec": _echec}
		_noter("étape %s %s en %d s, %d abattus" % [_cle, "finie" if bilan["finie"] else "PAS finie", bilan["duree_s"], bilan["abattus"]])
		return
	if _portes != null:
		if _joueur_la(_pilote):
			_portes._mains.lacher_tout()
			_portes.lacher()
		bilan = {"etape": _cle, "finie": _etape_passee(_cle), "duree_s": roundi(_temps - _depart), "vie_au_plus_bas": _portes.vie_au_plus_bas(), "echec": _echec}
		_noter("étape %s %s en %d s, vie au plus bas %d %%%s" % [_cle, "finie" if bilan["finie"] else "PAS finie", bilan["duree_s"], bilan["vie_au_plus_bas"], " ; " + _echec if _echec != "" else ""])
		return
	var memoire = _arbre.root.get_node("Joueur").histoire
	var choix := str(memoire.valeur("choix:visiteur")) if memoire != null else "?"
	bilan = {"fini": _etape_passee(_cle), "duree_s": roundi(_temps - _depart), "choix": choix, "morvan_paru": _paru_a >= 0.0, "echec": _echec}
	if not _etape_passee(_cle):
		var pourquoi := "Morvan n'a pas paru" if _paru_a < 0.0 else "la scène n'a pas fini (dernier temps : %s)" % (TEMPS[_vu] if _vu >= 0 and _vu < TEMPS.size() else "?")
		_noter("étape PAS finie en %.0f s : %s" % [_temps - _depart, pourquoi])
	else:
		_noter("resté dans la cour : refus « %s », étape finie en %.0f s" % [choix, _temps - _depart])


func _joueur_la(pilote: SceneTree) -> bool:
	return is_instance_valid(pilote._joueur) and pilote._joueur.is_inside_tree()


func _cle_de(pilote: SceneTree) -> String:
	var histoire: Node = pilote.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


# Le nœud de la scène (visiteur.gd), s'il est posé ; cherché au plus deux fois par seconde.
func _scene() -> Node:
	if is_instance_valid(_la_scene) and _la_scene.is_inside_tree():
		return _la_scene
	if _temps - _cherche_a < 0.5:
		return null
	_cherche_a = _temps
	for n: Node in _arbre.root.find_children("*", "Node", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with("acte3/visiteur.gd"):
			_la_scene = n
			return n
	return null


func _a_plat(point: Vector3) -> float:
	return Vector2(_heros.global_position.x - point.x, _heros.global_position.z - point.z).length()


func _etape_passee(cle: String) -> bool:
	var histoire := _arbre.root.get_node_or_null("Histoire")
	if histoire == null or histoire.get("deroulement") == null:
		return false
	return histoire.deroulement.cle_de_l_etape() != cle


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q12 : " + texte)
	else:
		print("q12 : " + texte)
