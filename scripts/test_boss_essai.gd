extends SceneTree
## =============================================================================
## test_boss_essai.gd — Le dragon dans la vraie carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_essai.gd
##
## Charge scenes/essai.tscn telle quelle : le boss doit y trouver le joueur où
## qu'il soit posé, marcher, rester calme, puis se battre quand on le frappe.

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss dragon sur la carte d'essai ===")
	# On pose le joueur en l'air à côté du boss : sa chute ne doit pas passer pour un coup.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("degats_de_chute", false)
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	# La carte s'ouvre sans lui (évènement de manche) : on le pose en liberté.
	# S'il tue le joueur, la carte ne doit pas se remettre à neuf : le boss mesuré
	# serait remplacé (voir test_carte_vierge).
	var evenement: Node = scene.find_child("EvenementManche", true, false)
	evenement.reprise_imposee = true
	evenement._rendre("boss")
	for i in 5:
		await physics_frame
	var poses := get_nodes_in_group("boss")
	_verifier(poses.size() == 1, "un seul boss sur la carte d'essai")
	if poses.is_empty():
		quit(1)
		return
	var boss: Node3D = poses[0]
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	# Les tireurs portent à 25 m : leurs coups feraient croire que le boss attaque.
	for nom in ["Ennemis", "BulleEnnemis"]:
		scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED

	var depart: Vector3 = boss.global_position
	await _attendre(3.0)
	_verifier(depart.distance_to(boss.global_position) > 8.0, "loin du joueur, il marche (%.1f m en 3 s)" % depart.distance_to(boss.global_position))

	# Le joueur à côté de lui : il continue, avec les collisions, sans réagir.
	var cote: Vector3 = boss.avant().cross(Vector3.UP)
	joueur.global_position = boss.global_position + cote * 9.0 + Vector3.UP
	depart = boss.global_position
	var pv: int = root.get_node("Joueur").personnage.obtenir_pv()
	await _attendre(2.0)
	_verifier(depart.distance_to(boss.global_position) > 4.0, "près du joueur, il marche (%.1f m en 2 s)" % depart.distance_to(boss.global_position))
	_verifier(boss.est_neutre(), "il reste neutre")
	_verifier(root.get_node("Joueur").personnage.obtenir_pv() == pv, "et le joueur n'a rien perdu")

	joueur.global_position = boss.global_position + boss.avant().cross(Vector3.UP) * 8.0 + Vector3.UP
	boss.subir_degats(10)
	_verifier(boss.en_combat() and boss.get_node("BarreBoss").visible, "frappé : il se bat")
	var attaques := {}
	for i in 60 * 6:
		await physics_frame
		attaques[boss.phase] = true
		if boss.est_neutre():
			break
	_verifier(attaques.size() >= 2, "il attaque le joueur")
	_verifier(boss.global_position.y > -0.55, "sans entrer dans l'eau")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
