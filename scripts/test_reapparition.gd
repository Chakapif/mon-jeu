extends SceneTree
## =============================================================================
## test_reapparition.gd — Les ennemis reviennent, sans fuite de nœuds
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_reapparition.gd
##
## Les délais sont réduits sur chaque ennemi pour aller vite.

const CHEMIN := "Ennemis/SqueletteDroite2"

var _scene: Node
var _joueur: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


# Les 4 de la porte vivants, chargés ou non : la bulle retire les plus loin.
func _postes_a_la_porte() -> int:
	var porte := _scene.get_node("Ennemis")
	return _scene.get_node("BulleEnnemis")._postes.filter(
		func(p): return p.parent == porte and p.vivant).size()


func _lancer() -> void:
	print("=== Tests de la réapparition ===")
	var p: Personnage = root.get_node("Joueur").personnage
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	await _attendre(0.5)
	var e: Node3D = _scene.get_node(CHEMIN)
	_verifier(e.reapparition == 60.0 and e.niveaux_donnes == 1, "squelette : retour en 60 s, 1 niveau")
	var poste := e.position
	var ancien_id := e.get_instance_id()

	# Le joueur se tient près du poste : on attend.
	_joueur.global_position = e.global_position + Vector3(0.0, 0.0, 6.0)
	_tuer(e)
	await _attendre(0.1)
	_verifier(is_instance_id_valid(ancien_id), "le corps reste un moment au sol")
	await _attendre(1.0)
	_verifier(not is_instance_id_valid(ancien_id) and _scene.get_node_or_null(CHEMIN) == null,
		"corps disparu, pas de retour tant que le joueur est à 6 m")

	_joueur.global_position += Vector3(0.0, 0.0, 30.0)
	await _attendre(0.2)
	var nouveau: Node3D = _scene.get_node_or_null(CHEMIN)
	_verifier(nouveau != null and nouveau.get_instance_id() != ancien_id, "un nouveau revient")
	_verifier(nouveau.position.distance_to(poste) < 0.2 and nouveau.etat == nouveau.Etat.REPOS
		and nouveau.personnage.obtenir_pv() == nouveau.pv_max and nouveau.is_in_group("ennemis")
		and _postes_a_la_porte() == 4,
		"à son poste, au repos, %d PV, 4 à la porte" % nouveau.personnage.obtenir_pv())

	var barre: BarreVieEnnemi = nouveau.get_node("BarreVie")
	_verifier(barre.visible and barre.obtenir_ratio() == 1.0, "sa barre de vie est pleine")

	var navigation: Node = _scene.get_node("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while not navigation.est_prete() and Time.get_ticks_msec() - debut < 60000:
		await physics_frame
	_joueur.global_position = nouveau.global_position + Vector3(0.0, 0.5, 12.0)
	var depart := nouveau.global_position
	await _attendre(1.5)
	_verifier(navigation.est_prete() and nouveau.global_position.distance_to(depart) > 1.0
		and not nouveau._chemin.is_empty(),
		"il poursuit avec un chemin (%.1f m parcourus)" % nouveau.global_position.distance_to(depart))

	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _attendre(5.0)
	var noeuds := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var niveau := p.obtenir_niveau()
	for i in 20:
		_tuer(_scene.get_node(CHEMIN))
		await _attendre(0.6)
	await _attendre(5.0)  # laisse finir l'effet de la dernière montée de niveau
	var apres := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_verifier(p.obtenir_niveau() == niveau + 20,
		"20 retours, chacun redonne 1 niveau : %d -> %d" % [niveau, p.obtenir_niveau()])
	_verifier(apres == noeuds, "nombre de nœuds stable : %d -> %d" % [noeuds, apres])

	# Sans réapparition, le corps reste.
	var reste: Node = _scene.get_node(CHEMIN)
	reste.reapparition = 0.0
	reste.subir_degats(reste.pv_max)
	await _attendre(1.0)
	_verifier(is_instance_valid(reste) and not reste.est_vivant(), "reapparition = 0 : le corps reste")

	_scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tuer(ennemi: Node) -> void:
	ennemi.duree_cadavre = 0.3
	ennemi.reapparition = 0.4
	ennemi.subir_degats(ennemi.pv_max)


func _attendre(secondes: float) -> void:
	for i in int(secondes * Engine.physics_ticks_per_second):
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
