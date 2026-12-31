extends RefCounted
## =============================================================================
## mains_10_13.gd — Les mains d'un joueur pour les pilotes des quêtes 10 à 13
## =============================================================================
## Ce qu'un joueur fait avec son clavier et sa souris, rien d'autre : les touches des
## actions (celles de project.godot, ou celles que le joueur a changées), le clic droit
## sur un ennemi, les cases de la barre de sorts par leur touche. Rien n'est écrit dans
## le jeu : ni le cap, ni la position, ni la vie, ni la cible.
##   var mains := Mains.new(arbre, heros)
##   à chaque image physique : mains.aller_vers(point) ; mains.tourner_vers(point) ;
##   mains.lancer("coup_puissant") ; mains.cibler(ennemi) ; puis mains.appliquer()
## aller_vers : la combinaison de W, S, Q et E (par rapport au cap du héros) la plus proche
## du chemin voulu, sans tourner ; tourner_vers : A ou D tenue (2,5 rad/s, camera_rig.gd).
## Chaque geste compte (gestes) et peut aller au journal par « noter » (un Callable).

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const MOUVEMENTS := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const ECART_RAD := 0.07   # en dessous, il ne tourne plus (comme pilote_alpha.gd, _orienter)
const CLIC_S := 0.6       # entre deux clics droits sur la même cible

var arbre: SceneTree
var heros: CharacterBody3D
var noter := Callable()
var gestes := {}          # action -> combien de fois enfoncée
var _tenues := {}         # action -> vraie tant qu'elle est tenue
var _voulues := {}        # ce que cette image demande
var _a_lacher: Array[String] = []   # touches tapées, lâchées à l'image suivante
var _clic_a := -100.0
var _temps := 0.0
var _clics: Array = []    # [images à attendre, événement]
var _le_hud: Node = null
var _route := PackedVector3Array()
var _route_vers := Vector3.INF
var _route_a := -100.0


func _init(p_arbre: SceneTree, p_heros: CharacterBody3D) -> void:
	arbre = p_arbre
	heros = p_heros


## Le cap du héros (lu) : W y mène.
func devant() -> Vector3:
	var cap: float = heros.get("cap")
	return Vector3(sin(cap), 0.0, cos(cap))


## Marcher vers [param point] cette image, par W, S, Q, E (les huit directions), sans tourner.
func aller_vers(point: Vector3) -> void:
	var vers := Vector3(point.x - heros.global_position.x, 0.0, point.z - heros.global_position.z)
	if vers.length() < 0.2:
		return
	vers = vers.normalized()
	var meilleur := -2.0
	var choix := Vector2.ZERO
	var avant := devant()
	var cote := avant.cross(Vector3.UP)  # pas_droite (player.gd, direction_demandee)
	for f: int in [-1, 0, 1]:
		for l: int in [-1, 0, 1]:
			if f == 0 and l == 0:
				continue
			var sens: Vector3 = (avant * float(f) + cote * float(l)).normalized()
			var note: float = sens.dot(vers) - (0.12 if f < 0 else 0.0)  # reculer est plus lent
			if note > meilleur:
				meilleur = note
				choix = Vector2(f, l)
	if choix.x > 0:
		_voulues["avancer"] = true
	elif choix.x < 0:
		_voulues["reculer"] = true
	if choix.y > 0:
		_voulues["pas_droite"] = true
	elif choix.y < 0:
		_voulues["pas_gauche"] = true


## Marcher tout droit devant (W), pour les longs trajets : on tourne d'abord.
func avancer() -> void:
	_voulues["avancer"] = true


## Tourner vers [param point] cette image : A ou D. Vrai s'il est déjà dans l'axe.
func tourner_vers(point: Vector3) -> bool:
	var vers := Vector3(point.x - heros.global_position.x, 0.0, point.z - heros.global_position.z)
	if vers.length() < 0.1:
		return true
	var ecart: float = angle_difference(float(heros.get("cap")), atan2(vers.x, vers.z))
	if ecart > ECART_RAD:
		_voulues["pivoter_gauche"] = true
	elif ecart < -ECART_RAD:
		_voulues["pivoter_droite"] = true
	else:
		return true
	return false


## Un saut (Espace), tapé.
func sauter() -> void:
	_taper("sauter")


## La case de la barre qui porte [param id_sort] : sa touche (sort_1…), tapée. Faux si
## aucune case ne la porte, ou si elle recharge encore (ce que montre son voile).
func lancer(id_sort: String) -> bool:
	var case_ := case_de(id_sort)
	if case_ < 0 or not pret(id_sort):
		return false
	_taper("sort_%d" % (case_ + 1))
	return true


## Le rang de la case de la barre qui porte [param id_sort], -1 sinon (la barre, lue).
func case_de(id_sort: String) -> int:
	var hud := _hud()
	if hud == null:
		return -1
	var cases: Array = hud.get("emplacements_sorts")
	for i in mini(cases.size(), 9):
		if str(cases[i].sort_actuel.get("id", "")) == id_sort:
			return i
	return -1


## La capacité ne recharge pas (ce que montre la case).
func pret(id_sort: String) -> bool:
	var combat := heros.get_node_or_null("CombatJoueur")
	if combat == null:
		return false
	var recharges: Dictionary = combat.get("_recharges") if combat.get("_recharges") is Dictionary else {}
	return float(recharges.get(id_sort, 0.0)) <= 0.0


## Clic droit bref sur [param ennemi], s'il est à l'écran et n'est pas déjà la cible
## engagée ; au plus un clic toutes les CLIC_S secondes. Vrai si un clic est parti.
func cibler(ennemi: Node3D, hauteur := 1.5) -> bool:
	if not is_instance_valid(ennemi) or _temps - _clic_a < CLIC_S:
		return false
	var ciblage := heros.get_node_or_null("Ciblage")
	if ciblage != null and ciblage.cible_actuelle() == ennemi:
		return false
	var camera := heros.get_viewport().get_camera_3d()
	if camera == null:
		return false
	var point := ennemi.global_position + Vector3.UP * hauteur
	if camera.is_position_behind(point):
		return false
	var ecran := camera.unproject_position(point)
	if not heros.get_viewport().get_visible_rect().has_point(ecran):
		return false
	_clic_a = _temps
	_souris(ecran)
	_clics.append([1, _bouton(ecran, true)])
	_clics.append([2, _bouton(ecran, false)])
	_compter("clic droit")
	return true


## Le prochain point où marcher vers [param vers] : la carte des chemins du jeu
## (navigation_ennemis.gd, lue), refaite chaque seconde ; tout droit si elle n'est pas prête.
func prochain_pas(vers: Vector3) -> Vector3:
	if _route_vers.distance_to(vers) > 1.0 or _temps - _route_a > 1.0:
		_route_a = _temps
		_route_vers = vers
		_route = PackedVector3Array()
		var carte: Node = Navigation.pour(heros)
		if carte != null and carte.est_prete():
			_route = carte.chemin(heros.global_position, vers)
	for point: Vector3 in _route:
		if Vector2(point.x - heros.global_position.x, point.z - heros.global_position.z).length() > 1.2:
			return point
	return vers


## À pied jusqu'à [param rayon] m de [param point] (à plat), au plus [param limite_s] s de
## jeu, par la carte des chemins : il tourne (A/D), avance (W) quand il est à peu près dans
## l'axe du prochain pas, saute quand il n'avance plus. [param arreter] : un Callable sans argument, vrai pour s'arrêter avant.
## Rend "" arrivé, sinon pourquoi. [param secondes] : un Array [0.0], où il ajoute son temps.
func marcher(point: Vector3, rayon: float, limite_s: float, arreter: Callable, secondes: Array) -> String:
	var depart: float = secondes[0]
	var coince_ici := heros.global_position
	var coince_t: float = secondes[0]
	var sauts := 0
	var a_plat := func() -> float:
		return Vector2(heros.global_position.x - point.x, heros.global_position.z - point.z).length()
	if noter.is_valid():
		noter.call("à pied de %s vers %s (%.0f m)" % [heros.global_position.snappedf(0.1), point.snappedf(0.1), a_plat.call()])
	while a_plat.call() > rayon:
		if float(secondes[0]) - depart > limite_s:
			lacher_tout()
			return "pas arrivé en %.0f s : à %.0f m, en %s, %d sauts" % [limite_s, a_plat.call(), heros.global_position.snappedf(0.1), sauts]
		if arreter.is_valid() and arreter.call():
			lacher_tout()
			return "arrêté en chemin"
		var pas := prochain_pas(point)
		var vers: Vector3 = pas - heros.global_position
		if tourner_vers(pas) or absf(angle_difference(float(heros.get("cap")), atan2(vers.x, vers.z))) < 0.6:
			avancer()
		if float(secondes[0]) - coince_t > 1.5:
			if heros.global_position.distance_to(coince_ici) < 0.8:
				sauts += 1
				sauter()
				_route_a = -100.0  # bloqué : le chemin est refait
				if sauts <= 3 or sauts % 10 == 0:
					if noter.is_valid():
						noter.call("bloqué en %s (%d fois) : un saut" % [heros.global_position.snappedf(0.1), sauts])
			coince_ici = heros.global_position
			coince_t = secondes[0]
		appliquer(1.0 / 60.0)
		await arbre.physics_frame
		secondes[0] = float(secondes[0]) + 1.0 / 60.0
	lacher_tout()
	if noter.is_valid():
		noter.call("arrivé à %.0f m de %s en %.0f s, %d sauts" % [a_plat.call(), point.snappedf(0.1), float(secondes[0]) - depart, sauts])
	return ""


## Lâche tout, tout de suite.
func lacher_tout() -> void:
	_voulues.clear()
	for action: String in _tenues.keys():
		if _tenues[action]:
			_evenement(action, false)
	_tenues.clear()
	for action in _a_lacher:
		_evenement(action, false)
	_a_lacher.clear()


## À la fin de chaque image : ce qui n'est plus voulu est lâché, ce qui l'est est enfoncé,
## et les touches tapées à l'image d'avant sont relâchées.
func appliquer(delta: float) -> void:
	_temps += delta
	for action in _a_lacher:
		_evenement(action, false)
	_a_lacher.clear()
	for action: String in MOUVEMENTS + ["pivoter_gauche", "pivoter_droite"]:
		var voulue := bool(_voulues.get(action, false))
		if voulue != bool(_tenues.get(action, false)):
			_evenement(action, voulue)
			_tenues[action] = voulue
			if voulue:
				_compter(action)
	_voulues.clear()
	for i in range(_clics.size() - 1, -1, -1):
		_clics[i][0] -= 1
		if _clics[i][0] <= 0:
			arbre.root.push_input(_clics[i][1], true)
			_clics.remove_at(i)


func _taper(action: String) -> void:
	if action in _a_lacher:
		return
	_evenement(action, true)
	_a_lacher.append(action)
	_compter(action)


func _compter(geste: String) -> void:
	gestes[geste] = int(gestes.get(geste, 0)) + 1


# La première touche que le joueur a pour [param action] (celle qu'il a peut-être changée).
func _evenement(action: String, enfoncee: bool) -> void:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			var touche := InputEventKey.new()
			touche.physical_keycode = (e as InputEventKey).physical_keycode
			touche.keycode = touche.physical_keycode
			touche.pressed = enfoncee
			Input.parse_input_event(touche)
			return
		if e is InputEventMouseButton:
			var bouton := InputEventMouseButton.new()
			bouton.button_index = (e as InputEventMouseButton).button_index
			bouton.pressed = enfoncee
			Input.parse_input_event(bouton)
			return
	if noter.is_valid():
		noter.call("aucune touche pour « %s »" % action)


func _souris(ou: Vector2) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	arbre.root.push_input(mouvement, true)


func _bouton(ou: Vector2, enfonce: bool) -> InputEventMouseButton:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.position = ou
	clic.pressed = enfonce
	return clic


func _hud() -> Node:
	if is_instance_valid(_le_hud) and _le_hud.is_inside_tree():
		return _le_hud
	_le_hud = null
	var scene := arbre.current_scene
	if scene == null:
		return null
	for n: Node in scene.find_children("*", "", true, false):
		if n.get("emplacements_sorts") is Array:
			_le_hud = n
			break
	return _le_hud
