extends SceneTree
## =============================================================================
## test_abandon.gd — Un ennemi abandonne à 50 m de son poste, puis y retourne
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_abandon.gd

const IMAGE := 1.0 / 60.0

var _scene: Node
var _joueur: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'abandon de poursuite ===")
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	var combat: Node = _joueur.get_node("CombatJoueur")
	for autre in _scene.get_node("Ennemis").get_children():
		if autre.name != "SqueletteDroite2":
			autre.process_mode = Node.PROCESS_MODE_DISABLED
	var e: Node3D = _scene.get_node("Ennemis/SqueletteDroite2")
	await physics_frame
	var navigation: Node = _scene.get_node("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while not navigation.est_prete() and Time.get_ticks_msec() - debut < 60000:
		await physics_frame
	_verifier(e.distance_abandon == 50.0, "squelette : abandon à 50 m du poste")
	var poste: Vector3 = e.poste

	# Le joueur fuit vers l'ouest, toujours 8 m devant lui.
	var maxi_poste := 0.0
	var temps := 0.0
	_joueur.global_position = e.global_position + Vector3(-8.0, 0.5, 0.0)
	while e.etat != e.Etat.RETOUR and temps < 40.0:
		await physics_frame
		temps += IMAGE
		_joueur.global_position = e.global_position + Vector3(-8.0, 0.5, 0.0)
		combat.stats.pv_courants = combat.stats.pv_max
		maxi_poste = maxf(maxi_poste, _du_poste(e))
	_verifier(e.etat == e.Etat.RETOUR and maxi_poste > 50.0 and maxi_poste < 50.2,
		"abandon après %.1f s, éloignement maximal %.2f m" % [temps, maxi_poste])

	# Frappé pendant le retour : il encaisse sans répondre.
	_joueur.global_position = e.global_position + Vector3(0.0, 0.5, 1.2)
	e.subir_degats(10)
	await physics_frame
	_verifier(e.etat == e.Etat.RETOUR and e.personnage.obtenir_pv() == e.pv_max - 10,
		"frappé à 50 m : toujours sur le retour, %d PV" % e.personnage.obtenir_pv())
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)

	temps = 0.0
	while e.etat == e.Etat.RETOUR and temps < 40.0:
		await physics_frame
		temps += IMAGE
	_verifier(e.etat == e.Etat.REPOS and _du_poste(e) <= 0.6
		and e.personnage.obtenir_pv() == e.pv_max,
		"rentré en %.1f s, à %.2f m du poste, %d PV" % [temps, _du_poste(e), e.personnage.obtenir_pv()])

	_joueur.global_position = poste + Vector3(-10.0, 0.5, 0.0)
	await _attendre(0.3)
	_verifier(e.etat == e.Etat.POURSUITE, "il repère de nouveau le joueur")
	await _attendre(1.5)

	# Mort du joueur : il rentre au lieu de rester sur place.
	var loin := _du_poste(e)
	combat.recevoir_degats(100000)
	await physics_frame
	_verifier(loin > 1.0 and e.etat == e.Etat.RETOUR, "joueur mort à %.1f m du poste : retour" % loin)
	await _attendre(8.0)
	_verifier(e.etat == e.Etat.REPOS and _du_poste(e) <= 0.6, "de retour à %.2f m" % _du_poste(e))

	_scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _du_poste(e: Node3D) -> float:
	return Vector2(e.global_position.x - e.poste.x, e.global_position.z - e.poste.z).length()


func _attendre(secondes: float) -> void:
	for i in int(secondes * Engine.physics_ticks_per_second):
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
