extends SceneTree
## =============================================================================
## test_boss_voisins.gd — Tab, et des squelettes collés au boss
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_voisins.gd

const Explosion := preload("res://scripts/explosion.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss : Tab et voisins ===")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(60)
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	var ciblage: Node = joueur.get_node("Ciblage")

	var boss: Node3D = load("res://scenes/boss.tscn").instantiate()
	var camera := root.get_camera_3d()
	var devant := -camera.global_basis.z
	devant.y = 0.0
	boss.position = joueur.global_position + _en_vue(scene, joueur, devant.normalized()) + Vector3.UP * 0.5
	scene.add_child(boss)
	await _images(20)
	_verifier(boss.est_neutre() and not boss in ciblage._candidats(), "calme : Tab l'ignore")
	boss.subir_degats(1)
	await _images(2)
	_verifier(boss in ciblage._candidats(), "en combat : Tab le prend")
	boss.oublier_joueur()

	# Loin du joueur, des squelettes dans son corps.
	var squelettes := get_nodes_in_group("ennemis").filter(func(e): return e != boss)
	_verifier(squelettes.size() >= 3, "des squelettes sur la carte")
	boss.global_position = joueur.global_position + devant.normalized() * 25.0
	boss.poste = boss.global_position
	boss.etat = boss.Etat.REPOS
	await _images(30)
	var depart: Vector3 = boss.global_position
	var trois := squelettes.slice(0, 3)
	for i in 3:
		trois[i].global_position = boss.global_position + boss.avant() * (i - 1) * 2.0 + Vector3(0.1, 0.1, 0.0)
		trois[i].poste = trois[i].global_position
	await _images(90)
	_verifier(Vector2(boss.global_position.x - depart.x, boss.global_position.z - depart.z).length() < 0.05,
		"ils ne le déplacent pas")
	for s in trois:
		_verifier(boss.distance_bord(s.global_position) > 0.2,
			"sorti de son corps (%.2f m)" % boss.distance_bord(s.global_position))

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Une place devant le joueur que ni arbre ni mur ne cache.
func _en_vue(scene: Node3D, joueur: Node3D, devant: Vector3) -> Vector3:
	var cote := devant.cross(Vector3.UP)
	for loin in [9.0, 8.0, 7.0, 6.0]:
		for biais in [0.0, -2.0, 2.0, -4.0, 4.0]:
			var ecart: Vector3 = devant * loin + cote * biais
			var buste := joueur.global_position + Vector3.UP
			if Explosion.voit(scene, buste, buste + ecart):
				return ecart
	return devant * 9.0


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
