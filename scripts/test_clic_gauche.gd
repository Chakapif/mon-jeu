extends SceneTree
## Le clic gauche désigne et tourne la vue, il n'attaque pas.
##   godot --headless --path . -s res://scripts/test_clic_gauche.gd
## Code de sortie 1 si un test échoue.

const PLAINE := Vector3(30, 0, -20)
const VIDE := Vector2(120, 500)  # loin de tout ennemi et de l'interface

var _scene: Node
var _joueur: CharacterBody3D
var _ciblage: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du clic gauche ===")
	await _tester_carte_essai()
	await _tester_carte_jeu()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _charger(chemin: String) -> Node3D:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_ciblage = _joueur.get_node("Ciblage")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	for coffre in get_nodes_in_group("coffres"):  # l'un d'eux est sur PLAINE
		coffre.queue_free()
	_joueur.global_position = PLAINE + Vector3(0, 0.1, 0)
	_joueur.reset_physics_interpolation()
	await _images(30)
	var ennemi: Node3D = _scene.get_node("Ennemis").get_child(0)
	ennemi.global_position = _joueur.global_position + Vector3(0, 0, -5)
	await _images(5)
	return ennemi


func _bouton(bouton: MouseButton, appuye: bool, ou: Vector2) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = appuye
	clic.position = root.get_final_transform() * ou
	Input.parse_input_event(clic)
	await process_frame


func _cliquer(ou: Vector2) -> void:
	await _bouton(MOUSE_BUTTON_LEFT, true, ou)
	await _bouton(MOUSE_BUTTON_LEFT, false, ou)


func _sur(ennemi: Node3D) -> Vector2:
	return root.get_camera_3d().unproject_position(ennemi.global_position + Vector3(0, 1.0, 0))


## Appuie, glisse de [param pixels], relâche.
func _glisser(ou: Vector2, pixels: float) -> void:
	await _bouton(MOUSE_BUTTON_LEFT, true, ou)
	for i in 10:
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = root.get_final_transform() * ou
		mouvement.relative = root.get_final_transform().basis_xform(Vector2(pixels / 10.0, 0))
		mouvement.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(mouvement)
		await process_frame
	await _bouton(MOUSE_BUTTON_LEFT, false, ou)


## Pose l'ennemi à [param distance] m, sur le sol et en vue, caméra tournée vers lui.
func _placer_au_loin(ennemi: Node3D, distance: float) -> bool:
	var pivot: Node3D = _joueur.get_node("CameraPivot")
	for i in 24:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
		var point := _joueur.global_position + direction * distance
		var rayon := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, 60.0, point.z), Vector3(point.x, -30.0, point.z), 1)
		var sol := root.world_3d.direct_space_state.intersect_ray(rayon)
		if sol.is_empty():
			continue
		ennemi.global_position = sol.position
		pivot.rotation.y = atan2(-direction.x, -direction.z)
		pivot.aligner_le_heros()
		await _images(10)
		if _ciblage.ennemi_sous(_sur(ennemi)) == ennemi:
			return true
	return false


func _tester_carte_essai() -> void:
	var ennemi := await _charger("res://scenes/essai.tscn")
	var stats = _joueur.get_node("CombatJoueur").stats
	var mana: int = stats.mana_courante
	var pv: int = ennemi.personnage.obtenir_pv()
	await _cliquer(_sur(ennemi))
	await _images(60)
	_verifier(_ciblage.cible_actuelle() == ennemi, "essai, clic sur un ennemi à 5 m : il devient la cible")
	_verifier(stats.mana_courante == mana and ennemi.personnage.obtenir_pv() == pv,
		"et rien n'est lancé (mana %d -> %d, PV %d -> %d)" % [mana, stats.mana_courante, pv, ennemi.personnage.obtenir_pv()])

	await _cliquer(VIDE)
	_verifier(_ciblage.cible_actuelle() == null, "clic dans le vide : plus de cible")

	# En mouvement : il file de côté à 7 m/s pendant qu'on clique.
	var depart := ennemi.global_position
	var sur := _sur(ennemi)
	await _bouton(MOUSE_BUTTON_LEFT, true, sur)
	for i in 4:
		await physics_frame
		ennemi.global_position.x += 7.0 / 60.0
	await _bouton(MOUSE_BUTTON_LEFT, false, sur)
	await _images(3)  # parti d'une image physique : laisser l'évènement arriver
	_verifier(_ciblage.cible_actuelle() == ennemi, "clic sur un ennemi en mouvement (%.2f m parcourus) : cible" % ennemi.global_position.distance_to(depart))

	# Un clic sur une case de la barre lance le sort et garde la cible.
	var case: Control = _scene.get_node("Hud").emplacements_sorts[2]
	mana = stats.mana_courante
	await _cliquer(case.get_global_rect().get_center())  # lu aussitôt : la mana remonte vite
	_verifier(stats.mana_courante < mana and _ciblage.cible_actuelle() == ennemi,
		"clic sur la case 3 de la barre : le sort part (mana %d -> %d), la cible reste" % [mana, stats.mana_courante])

	# Tourner la vue en partant du vide, puis de l'ennemi : la cible ne bouge pas.
	var pivot: Node3D = _joueur.get_node("CameraPivot")
	for ou in [VIDE, _sur(ennemi)]:
		var avant := pivot.rotation.y
		await _glisser(ou, 80.0)
		_verifier(absf(angle_difference(avant, pivot.rotation.y)) > 0.1 and _ciblage.cible_actuelle() == ennemi
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
			"clic gauche maintenu et déplacé : vue tournée de %.0f°, cible gardée, souris rendue" % rad_to_deg(absf(angle_difference(avant, pivot.rotation.y))))
		pivot.rotation.y = avant
		await _images(3)

	# Loin : à la limite de la portée du ciblage.
	_ciblage.perdre()
	var trouve := await _placer_au_loin(ennemi, 39.0)
	_verifier(trouve, "une ligne dégagée de 39 m existe")
	await _cliquer(_sur(ennemi))
	await _images(3)
	_verifier(_ciblage.cible_actuelle() == ennemi, "clic sur un ennemi à %.1f m : cible" % _joueur.global_position.distance_to(ennemi.global_position))
	pivot.rotation.y = 0.0

	# Un PNJ amical n'est pas une cible et n'enlève pas celle qu'on a.
	var pnj: Node3D = _scene.get_node("Pnjs/Maelle")
	_joueur.global_position = pnj.global_position + Vector3(0, 0, 2.5)
	_joueur.reset_physics_interpolation()
	ennemi.global_position = _joueur.global_position + Vector3(6, 0, -6)
	_ciblage.choisir(ennemi)
	await _images(20)
	await _cliquer(root.get_camera_3d().unproject_position(pnj.global_position + Vector3(0, 1.2, 0)))
	_verifier(_ciblage.cible_actuelle() == ennemi and not _scene.get_node("Dialogue").est_ouvert(),
		"clic gauche sur Maëlle : la cible reste, pas de dialogue")


func _tester_carte_jeu() -> void:
	var ennemi := await _charger("res://scenes/main.tscn")
	var stats = _joueur.get_node("CombatJoueur").stats
	var mana: int = stats.mana_courante
	await _cliquer(_sur(ennemi))
	await _images(60)
	_verifier(_ciblage.cible_actuelle() == null and stats.mana_courante == mana,
		"jeu, clic gauche sur un ennemi : ni cible ni attaque")
	var pivot: Node3D = _joueur.get_node("CameraPivot")
	var avant := pivot.rotation.y
	await _glisser(VIDE, 80.0)
	_verifier(absf(angle_difference(avant, pivot.rotation.y)) > 0.1 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
		"jeu, clic gauche maintenu et déplacé : la vue tourne")
