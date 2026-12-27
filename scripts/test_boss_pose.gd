extends SceneTree
## =============================================================================
## test_boss_pose.gd — Le boss posé en cours de partie, et son signal de mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_pose.gd

var _echecs := 0
var _morts := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss posé pendant la partie ===")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(60)
	_verifier(get_nodes_in_group("boss").is_empty(), "aucun boss au chargement")
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	var perso: Personnage = root.get_node("Joueur").personnage
	var niveau := perso.obtenir_niveau()

	var boss: Node3D = load("res://scenes/boss.tscn").instantiate()
	boss.position = joueur.global_position + Vector3(0.0, 0.5, 12.0)
	scene.add_child(boss)
	boss.reapparition = 0.0
	boss.mort.connect(func() -> void: _morts += 1)
	await _images(20)
	_verifier(boss.est_neutre() and boss.get_node("Modele").get_child_count() > 0, "il apparaît, avec son corps, calme")
	var vue: Control = scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	_verifier(vue.reperes().any(func(r): return r.genre == "boss"), "son crâne apparaît sur la minimap")

	boss.subir_degats(10)
	_verifier(boss.en_combat() and boss.get_node("BarreBoss").visible and _morts == 0, "frappé : il se bat")
	boss.subir_degats(boss.pv_max)
	boss.subir_degats(10)
	await _images(10)
	_verifier(_morts == 1, "le signal « mort » prévient une fois")
	_verifier(perso.obtenir_niveau() == niveau + boss.niveaux_donnes and not boss.butin.is_empty(),
		"récompense donnée comme pour un boss posé dès le départ")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
