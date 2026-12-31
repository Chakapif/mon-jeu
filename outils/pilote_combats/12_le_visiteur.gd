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
## L'étape « cour » est un « aller » : le pilote de l'alpha la sait.
##   var m = load("res://outils/pilote_combats/12_le_visiteur.gd").new()
##   if m.sait(cle): var dit: String = await m.jouer(arbre, cle, etape)
## Au journal (« noter ») : chaque temps de la scène (visiteur.gd, « temps »), le choix noté.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")

const QUETE := "12_le_visiteur"
const COUR := Vector3(66.5, 0.0, -8.0)   # acte3/scenes.json « visiteur », « cour »
const DANS_LA_COUR_M := 22.0
const MARCHE_MAX_S := 180.0
const ATTENTE_MAX_S := 240.0
const TEMPS := ["paraît", "parle", "attend", "geste", "portails", "parti"]

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _mains
var _temps := 0.0
var _la_scene: Node = null
var _cherche_a := -100.0


func sait(cle: String) -> bool:
	return cle == QUETE + "/visiteur"


func jouer(arbre: SceneTree, cle: String, _etape: Dictionary) -> String:
	_arbre = arbre
	_heros = arbre.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		return "pas de héros sur la carte"
	_mains = Mains.new(arbre, _heros)
	_mains.noter = noter
	var depart := _temps
	if _a_plat(COUR) > DANS_LA_COUR_M:
		var horloge := [_temps]
		var arreter := func() -> bool: return _etape_passee(cle) or _scene() != null and _scene().get("morvan") != null
		var dit: String = await _mains.marcher(COUR, DANS_LA_COUR_M, MARCHE_MAX_S, arreter, horloge)
		_avancer_l_horloge(float(horloge[0]) - _temps)
		if dit != "" and not _etape_passee(cle) and _a_plat(COUR) > 30.0:
			return "PILOTE : vers la cour, " + dit
	_mains.lacher_tout()
	_noter("dans la cour, à %.0f m du milieu : il attend sans bouger" % _a_plat(COUR))
	var vu := -1
	var paru_a := -1.0
	while not _etape_passee(cle) and _temps - depart < ATTENTE_MAX_S:
		var scene := _scene()
		var morvan: Node3D = scene.get("morvan") if scene != null else null
		if is_instance_valid(morvan) and morvan.visible:
			if paru_a < 0.0:
				paru_a = _temps
			_mains.tourner_vers(morvan.global_position)
		var temps := int(scene.get("temps")) if scene != null and scene.get("temps") != null else -1
		if temps != vu:
			vu = temps
			_noter("scène : %s, %.0f s après le début de l'attente%s" % [TEMPS[temps] if temps >= 0 and temps < TEMPS.size() else "pas de scène",
				_temps - depart, (", Morvan à %.0f m" % _a_plat(morvan.global_position)) if is_instance_valid(morvan) else ""])
		_mains.appliquer(1.0 / 60.0)
		await _arbre.physics_frame
		_avancer_l_horloge(1.0 / 60.0)
	_mains.lacher_tout()
	var memoire = _arbre.root.get_node("Joueur").histoire
	var choix := str(memoire.valeur("choix:visiteur")) if memoire != null else "?"
	bilan = {"fini": _etape_passee(cle), "duree_s": roundi(_temps - depart), "choix": choix, "morvan_paru": paru_a >= 0.0}
	if not _etape_passee(cle):
		var pourquoi := "Morvan n'a pas paru" if paru_a < 0.0 else "la scène n'a pas fini (dernier temps : %s)" % (TEMPS[vu] if vu >= 0 and vu < TEMPS.size() else "?")
		return "étape PAS finie en %.0f s : %s" % [ATTENTE_MAX_S, pourquoi]
	return "resté dans la cour : refus « %s », étape finie en %.0f s" % [choix, _temps - depart]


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


func _avancer_l_horloge(secondes: float) -> void:
	_temps += secondes
	if "_temps" in _arbre:
		_arbre.set("_temps", float(_arbre.get("_temps")) + secondes)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q12 : " + texte)
	else:
		print("q12 : " + texte)
