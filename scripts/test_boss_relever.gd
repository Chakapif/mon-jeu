extends SceneTree
## =============================================================================
## test_boss_relever.gd — Le boss tué, relevé trois fois, puis achevé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_relever.gd

var _echecs := 0
var _morts := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss relevé ===")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(60)
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	var donnees: Node = root.get_node("Joueur")
	var perso: Personnage = donnees.personnage

	var boss: Node3D = load("res://scenes/boss.tscn").instantiate()
	boss.position = joueur.global_position + Vector3(0.0, 0.5, 12.0)
	scene.add_child(boss)
	boss.retenir_mort = true
	boss.mort.connect(func() -> void: _morts += 1)
	await _images(20)
	_verifier(not boss.relever(0.5), "vivant : rien à relever")
	var niveau := perso.obtenir_niveau()
	var pieces: int = donnees.inventaire.pieces

	var noeuds := 0
	for tour in 3:
		boss.subir_degats(10)
		boss.preparer_coup_de_pied()
		boss.subir_degats(boss.pv_max)
		await _images(240)  # zones et poussières finies
		_verifier(_morts == tour + 1 and not boss.est_vivant(), "tué (%d)" % (tour + 1))
		_verifier(boss.butin.is_empty() and perso.obtenir_niveau() == niveau
			and donnees.inventaire.pieces == pieces, "ni butin, ni niveau, ni argent")
		var compte := _compter(root)
		if tour == 1:
			noeuds = compte
		elif tour == 2:
			_verifier(compte <= noeuds, "aucun nœud qui s'accumule (%d puis %d)" % [noeuds, compte])

		_verifier(boss.relever(0.5, 1.5), "relevé")
		_verifier(not boss.relever(0.5), "pas deux fois")
		await _images(2)
		_verifier(boss.est_vivant() and boss.personnage.obtenir_pv() == roundi(boss.pv_max * 0.5), "à moitié de sa vie")
		_verifier(is_equal_approx(boss.vitesse, boss.donnees["vitesse"] * 1.5), "vitesse réglée")
		_verifier(not boss.collision.disabled and boss.is_physics_processing(), "collisions revenues")
		_verifier(boss.get_node("BarreBoss").visible
			and boss.get_node("BarreBoss").valeur() == boss.personnage.obtenir_pv(), "barre de vie juste")
		boss.subir_degats(10)
		_verifier(boss.personnage.obtenir_pv() == roundi(boss.pv_max * 0.5), "intouchable pendant qu'il se relève")
		await _images(180)
		_verifier(boss.phase != boss.Phase.RELEVE and boss.en_combat(), "debout, il se bat")

	boss.subir_degats(boss.pv_max)
	await _images(10)
	_verifier(boss.achever() and not boss.achever(), "achevé, une seule fois")
	await _images(5)
	_verifier(not boss.butin.is_empty() and perso.obtenir_niveau() == niveau + boss.niveaux_donnes
		and donnees.inventaire.pieces > pieces, "mort finale : butin, niveaux, argent")
	_verifier(not boss.relever(0.5), "achevé : il ne se relève plus")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _compter(noeud: Node) -> int:
	var total := 1
	for enfant in noeud.get_children():
		total += _compter(enfant)
	return total


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
