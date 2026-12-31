extends RefCounted
## =============================================================================
## parler.gd — Aller parler à quelqu'un du marché pour continuer sa route (étape « maison »)
## =============================================================================
## Une étape prise en chemin (en_chemin.gd, « parle ») se laisse en parlant à celui que la fiche
## nomme. À pied, F à portée (« parler à … »), puis Échap. Qui l'attaque passe d'abord (defense.gd).
##   var parler := Parler.new(mains, defense, arbre, heros, "pnj_enchanteresse")
##   parler.jouer()    à chaque image ; faux : « echec » dit pourquoi
##   parler.ferme()    vrai quand plus aucune conversation n'est à l'écran

const PRES_M := 2.6
const MAX_S := 200.0

var echec := ""
var detour := Callable()       # (joueur, pas) -> pas : à côté des portes ouvertes de la cour

var _mains
var _defense
var _arbre: SceneTree
var _heros: CharacterBody3D
var _qui := ""
var _temps := 0.0
var _touche_a := -10.0
var _pres := PRES_M
var _bloque_ici := Vector3.INF
var _bloque_a := 0.0
var _le_dialogue: Node = null
var _dit := false


func _init(mains, defense, arbre: SceneTree, heros: CharacterBody3D, qui: String) -> void:
	_mains = mains
	_defense = defense
	_arbre = arbre
	_heros = heros
	_qui = qui


func ferme() -> bool:
	return _dialogue() == null or not _dialogue().est_ouvert()


## Échap, une fois par demi-seconde, tant qu'une conversation est ouverte.
func fermer() -> void:
	_temps += 1.0 / 60.0
	if not ferme() and _temps - _touche_a > 0.5:
		_touche_a = _temps
		_mains.taper("pause")


func jouer() -> bool:
	_temps += 1.0 / 60.0
	if _temps > MAX_S:
		echec = "pas arrivé à parler à %s en %.0f s" % [_qui, MAX_S]
		return false
	if not ferme():  # une autre conversation que la bonne : l'étape n'a pas avancé
		if _temps - _touche_a > 1.5:
			_touche_a = _temps
			_mains.taper("pause")
		return true
	if _defense.jouer():
		return true
	var pnj := _pnj()
	if pnj == null:
		echec = "%s n'est pas sur la carte" % _qui
		return false
	var loin := Vector2(pnj.global_position.x - _heros.global_position.x, pnj.global_position.z - _heros.global_position.z).length()
	if not _dit:
		_dit = true
		_mains.noter.call("q12 : il va parler à %s, à %.0f m" % [_qui, loin])
	if _bloque_ici.distance_to(_heros.global_position) > 0.5:
		_bloque_ici = _heros.global_position
		_bloque_a = _temps
	if loin <= _pres or loin <= 3.8 and _temps - _bloque_a > 1.0:  # un étal entre eux : la parole porte à quatre mètres
		_mains.tourner_vers(pnj.global_position)
		if _temps - _touche_a > 1.5 and _temps - _bloque_a > 0.4:
			_touche_a = _temps
			_mains.taper("fouiller")
		return true
	var pas: Vector3 = _mains.prochain_pas(pnj.global_position)
	if detour.is_valid():
		pas = detour.call(_heros, pas)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)
	if _temps - _bloque_a > 1.5:
		_bloque_a = _temps
		_mains.suivre_de_pres()
		_mains.sauter()
	return true


func _pnj() -> Node3D:
	for n: Node in _arbre.get_nodes_in_group("pnj_amicaux"):
		if n is Node3D and n.is_inside_tree() and str(n.get("id_pnj")) == _qui:
			return n
	return null


func _dialogue() -> Node:
	if is_instance_valid(_le_dialogue) and _le_dialogue.is_inside_tree():
		return _le_dialogue
	_le_dialogue = null
	for n: Node in _arbre.root.find_children("*", "", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path == "res://scripts/dialogue.gd":
			_le_dialogue = n
			break
	return _le_dialogue
