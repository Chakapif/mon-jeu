extends SceneTree
## =============================================================================
## test_barriere.gd — La barrière de foudre au pied de l'escalier des îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barriere.gd
##
## Sur la vraie carte d'essai : fermée, elle ne laisse entrer personne, par
## aucun côté ; qui est sur l'escalier peut toujours en sortir. Celles des ponts
## (test_gardiens.gd) ne sont pas concernées.
## Les points sont dans le repère de la barrière : +Z dehors, X en travers.

const Calques := preload("res://scripts/calques.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const Evenement := preload("res://scripts/evenement_manche.gd")
const FICHIER := "user://test_barriere.json"
const LAC := Vector2(100.0, -105.0)
const PENTE := 0.4452      # l'escalier monte de 24 degrés...
const PIED := -1.0         # ... et sort de terre un mètre derrière le rideau
const SAUT := 7.5          # vitesse de départ d'un saut (player.gd)
const GRAVITE := 18.0
## [nom, vitesse, saut] : le dash va à 20 m/s, 30 laisse de la marge.
const ALLURES := [["en marchant", 3.0, 0.0], ["en courant", 10.0, 0.0],
	["en sautant", 10.0, SAUT], ["en dash", 20.0, 0.0],
	["en dash sauté", 20.0, SAUT], ["à 30 m/s", 30.0, SAUT]]

var _echecs := 0
var _joueur: CharacterBody3D
var _barriere: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Barrière de l'escalier ===")
	if not await _preparer():
		_verifier(false, "la barrière se ferme pendant l'évènement")
		quit(1)
		return
	await _de_face()
	await _par_les_cotes()
	await _par_un_detour()
	await _avec_les_touches()
	await _sortir()
	await _fermer_sur_quelqu_un()
	_seulement_le_joueur()
	await _ouverte()
	DirAccess.remove_absolute(FICHIER)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Joue l'évènement en accéléré, puis fige les créatures : seul le joueur bouge.
func _preparer() -> bool:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	Evenement.manche_imposee = 0
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	var ev: Node = scene.get_node("Essais/EvenementManche")
	ev.fichier_memoire = FICHIER
	ev.allure = 0.05
	root.add_child(scene)
	current_scene = scene
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	commandes.executer("/vague 10")
	for i in 1200:
		if ev.est_la_manche():
			break
		await physics_frame
	ev._mise.allure = 0.05
	await _poser_au_lac(ev)
	for i in 3000:
		_personnage().invulnerable = true
		if int(ev.memoire.etat.get("etape", 0)) == 2 and ev._barriere != null:
			break
		await physics_frame
	_barriere = ev._barriere
	if _barriere == null or not _barriere.fermee:
		return false
	for creature: Node in get_nodes_in_group("ennemis") + get_nodes_in_group("boss") \
			+ [scene.get_node("Essais/DragonVolant")]:
		creature.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.set_physics_process(false)
	return true


func _de_face() -> void:
	for allure: Array in ALLURES:
		var passees := 0
		for x: float in [0.0, 1.5, -4.5]:
			passees += int(await _entre([Vector3(x, 0.1, 2.0), Vector3(0.0, 0.0, -3.0)], allure[1], allure[2]))
		_verifier(passees == 0, "de face, %s : %d entrée(s) sur 3" % [allure[0], passees])


# Derrière le rideau, par-dessus chaque rampe, du pied jusqu'où elle est haute.
func _par_les_cotes() -> void:
	for vitesse: float in [10.0, 20.0]:
		for cote: float in [-1.0, 1.0]:
			var passees: Array[float] = []
			for z: float in [-0.3, -0.8, -1.2, -1.7, -2.5, -3.5, -4.3, -5.0]:
				if await _entre([Vector3(cote * 4.0, 0.1, z), Vector3(0.0, 0.0, z)], vitesse, SAUT):
					passees.append(z)
			_verifier(passees.is_empty(), "par le côté %s, saut à %d m/s : %d entrée(s) sur 8 %s" % [
				"gauche" if cote < 0.0 else "droit", vitesse, passees.size(), passees])


# Le tour du rideau, ou le passage sous l'escalier, puis le saut.
func _par_un_detour() -> void:
	for cote: float in [-1.0, 1.0]:
		for vitesse: float in [10.0, 20.0]:
			var tour := await _entre([Vector3(0.0, 0.1, 2.0), Vector3(cote * 6.2, 0.0, 1.5), Vector3(cote * 6.2, 0.0, -1.2),
				Vector3(cote * 2.8, 0.0, -1.2), Vector3(0.0, 0.0, -1.2)], vitesse, SAUT)
			_verifier(not tour, "le tour du rideau à %d m/s, puis un saut (%s)" % [vitesse, cote])
			var dessous := await _entre([Vector3(0.0, 0.3, -9.0), Vector3(cote * 2.6, 0.0, -8.0),
				Vector3(cote * 2.6, 0.0, -1.2), Vector3(0.0, 0.0, -1.2)], vitesse, SAUT)
			_verifier(not dessous, "de sous l'escalier à %d m/s, puis un saut (%s) : %s" % [vitesse, cote, _ici()])


# Le joueur tel qu'on le pilote : la touche avancer, puis le vrai dash.
func _avec_les_touches() -> void:
	await _poser(Vector3(0.0, 0.1, 3.0))
	var vers := -_barriere.global_basis.z
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.get_node("Knight").rotation.y = _joueur.cap
	_personnage().restaurer_tout()
	_joueur.set_physics_process(true)
	Input.action_press("avancer")
	var dash: bool = _joueur.get_node("CombatJoueur").lancer("dash")
	var entre := false
	for i in 90:
		await physics_frame
		entre = entre or _sur_les_marches()
	Input.action_release("avancer")
	await _images(5)
	_joueur.set_physics_process(false)
	_verifier(dash and not entre, "touche avancer et vrai dash : retenu en %s" % _ici())


func _sortir() -> void:
	for vitesse: float in [10.0, 20.0]:
		await _poser(Vector3(0.0, _marche(-7.0) + 0.1, -7.0))
		var images := await _aller([Vector3(0.0, 0.0, 3.0)], vitesse, 0.0)
		_verifier(_ici().z > 2.0 and images <= int(10.0 / vitesse * 60.0) + 8,
			"redescendre à %d m/s : dehors en %d images" % [vitesse, images])
		await _aller([Vector3(0.0, 0.0, -3.0)], vitesse, 0.0)
		_verifier(not _sur_les_marches(), "ressorti, il ne rentre plus (%s)" % _ici())
	for cote: float in [-1.0, 1.0]:
		await _poser(Vector3(0.0, _marche(-2.0) + 0.1, -2.0))
		await _aller([Vector3(cote * 4.0, 0.0, -2.0)], 10.0, SAUT)
		_verifier(absf(_ici().x) > 3.0, "sauter de l'escalier par-dessus la rampe (%s)" % _ici())


func _fermer_sur_quelqu_un() -> void:
	_barriere.ouvrir(true)
	await _poser(Vector3(0.0, 0.05, 0.2))
	var avant := _ici()
	_barriere.fermer()
	for i in 10:
		_joueur.velocity = Vector3.DOWN
		_joueur.move_and_slide()
		await physics_frame
	_verifier(Vector2(_ici().x - avant.x, _ici().z - avant.z).length() < 0.05, "fermée sur le joueur : il n'est pas poussé")
	await _aller([Vector3(0.0, 0.0, 3.0)], 10.0, 0.0)
	_verifier(_ici().z > 2.0, "fermée sur le joueur : il peut sortir")


# Solide presque tout le temps, elle ne doit gêner ni le boss, ni les tirs, ni
# la caméra : seul le joueur la rencontre.
func _seulement_le_joueur() -> void:
	var corps: StaticBody3D = _barriere.find_children("*", "StaticBody3D", true, false)[0]
	_verifier(corps.collision_layer == Calques.FEU and _joueur.collision_mask & Calques.FEU != 0,
		"elle n'arrête que le joueur (calque %d)" % corps.collision_layer)


func _ouverte() -> void:
	_barriere.ouvrir(true)
	_verifier(await _entre([Vector3(0.0, 0.1, 2.0), Vector3(0.0, 0.0, -3.0)], 10.0, 0.0), "ouverte : on monte")


# --- Déplacements ---------------------------------------------------------------

## Part du premier point, passe par les suivants, saute au dernier trajet. Vrai
## s'il s'est retrouvé sur les marches.
func _entre(points: Array, vitesse: float, saut: float) -> bool:
	await _poser(points[0])
	await _aller(points.slice(1), vitesse, saut, true)
	return _sur_les_marches()


## Renvoie le nombre d'images. "guet" : s'arrête dès qu'il est sur les marches.
func _aller(buts: Array, vitesse: float, saut: float, guet := false) -> int:
	var total := 0
	for rang in buts.size():
		var but: Vector3 = buts[rang]
		if rang == buts.size() - 1 and saut > 0.0:
			_joueur.velocity.y = saut
		var limite := int((_a_plat(but).length() / vitesse + 0.7) * 60.0)
		for i in limite:
			var reste := _a_plat(but)
			if reste.length() < 0.35:
				break
			var pas := _barriere.global_basis * reste.normalized() * vitesse
			_joueur.velocity = Vector3(pas.x, _joueur.velocity.y, pas.z)
			_joueur.move_and_slide()
			_joueur.velocity.y = 0.0 if _joueur.is_on_floor() else _joueur.velocity.y - GRAVITE / 60.0
			await physics_frame
			total += 1
			if guet and _sur_les_marches():
				return total
	return total


func _a_plat(but: Vector3) -> Vector3:
	return (but - _ici()) * Vector3(1.0, 0.0, 1.0)


func _poser(point: Vector3) -> void:
	_personnage().invulnerable = true
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = _barriere.to_global(point)
	await _images(3)


func _ici() -> Vector3:
	return _barriere.to_local(_joueur.global_position)


## Hauteur de l'escalier (sous terre : négative) à cette distance du rideau.
func _marche(z: float) -> float:
	return (PIED - z) * PENTE


func _sur_les_marches() -> bool:
	var p := _ici()
	return p.z < -0.1 and absf(p.x) < 1.9 and p.y > _marche(p.z) - 0.2


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _poser_au_lac(ev: Node) -> void:
	for degres in [0, 20, -20, 40, -40, 60, -60, 80, -80, 110, -110, 140, -140, 180]:
		var p := LAC + (-LAC).normalized().rotated(deg_to_rad(degres)) * 65.0
		var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, 8.0, p.y), Vector3(p.x, -12.0, p.y)))
		if sol.is_empty():
			continue
		_joueur.global_position = sol.position + Vector3.UP * 0.2
		var vers := Vector3(LAC.x - p.x, 0.0, LAC.y - p.y).normalized()
		var rig: Node3D = _joueur.camera_rig
		rig.tourner(angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)
		await _images(12)
		if ev._mise.place(_joueur.global_position, LAC, 25.0) != null:
			return


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
