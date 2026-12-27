extends SceneTree
## Des squelettes en groupe attaquent tous, même arrivés du même côté (#71) :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_groupe.gd

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 5:
		await physics_frame
	var navigation: Node = scene.get_node("NavigationEnnemis")
	while not navigation.est_prete():
		await physics_frame
	# Seuls les squelettes du test restent : la bulle n'en ajoute plus.
	var bulle := get_first_node_in_group("postes_ennemis")
	if bulle != null:
		bulle.process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	for nombre in [4, 8]:
		await _tester(scene, nombre)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester(scene: Node, nombre: int) -> void:
	var joueur: Node3D = scene.get_node("Player")
	var vie: Node = joueur.get_node("CombatJoueur").stats
	var ici := Vector3(30.0, 0.2, 0.0)
	joueur.global_position = ici
	var groupe: Array = []
	for i in nombre:
		var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.reapparition = 0.0
		@warning_ignore("integer_division")
		ennemi.position = ici + Vector3(10.0 + i / 4, 0.0, -1.5 + i % 4)
		scene.get_node("Ennemis").add_child(ennemi)
		groupe.append(ennemi)
	var attaquants := {}
	var images := 0
	while images < 20 * 60 and attaquants.size() < nombre:
		await physics_frame
		images += 1
		vie.pv_courants = vie.pv_max
		joueur.global_position = ici
		for ennemi in groupe:
			if ennemi.etat == ennemi.Etat.ATTAQUE:
				attaquants[ennemi] = true
	_nb += 1
	if attaquants.size() < nombre:
		_echecs += 1
	print("%s à %d : %d ont attaqué en %.1f s" % [
		"[OK]   " if attaquants.size() == nombre else "[ECHEC]", nombre, attaquants.size(), images / 60.0])
	# Ils ne s'empilent pas les uns sur les autres.
	for i in 120:
		await physics_frame
		vie.pv_courants = vie.pv_max
		joueur.global_position = ici
	var plus_pres := INF
	for i in nombre:
		for j in range(i + 1, nombre):
			plus_pres = minf(plus_pres, groupe[i].global_position.distance_to(groupe[j].global_position))
	_nb += 1
	if plus_pres < 0.4:
		_echecs += 1
	print("%s les deux plus proches sont à %.2f m" % ["[OK]   " if plus_pres >= 0.4 else "[ECHEC]", plus_pres])
	for ennemi in groupe:
		ennemi.free()
