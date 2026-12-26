extends SceneTree
## =============================================================================
## test_effet_niveau.gd — Effet visuel de montée de niveau
## =============================================================================
##   godot --headless --path . -s res://scripts/test_effet_niveau.gd

const CHEMIN_EFFET := "res://scenes/effets/montee_niveau.tscn"

var _nb_tests := 0
var _nb_echecs := 0
var _joueur: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'effet de montée de niveau ===")
	var p: Personnage = root.get_node("Joueur").personnage
	_joueur = load("res://scenes/player.tscn").instantiate()
	root.add_child(_joueur)
	await _images()
	_verifier(_effets().is_empty(), "aucun effet au départ")

	p.charger_dictionnaire({"niveau": 5, "experience": 10})
	await _images()
	_verifier(p.obtenir_niveau() == 5 and _effets().is_empty(), "aucun effet au chargement d'une partie")
	var noeuds_au_repos := _nb_noeuds()

	_monter(p, 1)
	await _images()
	_verifier(_effets().size() == 1, "un effet à la montée de niveau")

	var premier: Node3D = _effets()[0]
	_joueur.position += Vector3(3.0, 0.0, 0.0)
	_verifier(premier.global_position.is_equal_approx(_joueur.global_position), "l'effet suit le joueur")

	await create_timer(0.5).timeout
	_monter(p, 1)
	await _images()
	_verifier(_effets().size() == 1 and _effets()[0] != premier and not is_instance_valid(premier),
		"nouvelle montée pendant l'effet : relancé, sans empilement")

	await create_timer(2.0).timeout
	_verifier(_effets().is_empty() and _nb_noeuds() == noeuds_au_repos, "effet supprimé à la fin")

	var avant := p.obtenir_niveau()
	_monter(p, 3)
	await _images()
	_verifier(p.obtenir_niveau() == avant + 3 and _effets().size() == 1,
		"3 niveaux d'un coup : un seul effet")

	for i in 20:
		_monter(p, 1)
		await _images()
	_verifier(_effets().size() == 1, "20 montées : un seul effet")
	await create_timer(2.0).timeout
	_verifier(_nb_noeuds() == noeuds_au_repos,
		"20 montées : %d nœuds, comme au repos (%d)" % [_nb_noeuds(), noeuds_au_repos])

	_joueur.free()
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


# Gagne juste assez d'expérience pour monter de [param niveaux] niveaux.
func _monter(p: Personnage, niveaux: int) -> void:
	var montant := -p.obtenir_experience()
	for i in niveaux:
		montant += Catalogue.experience_requise(p.obtenir_niveau() + i)
	p.ajouter_experience(montant)


func _effets() -> Array:
	return _joueur.get_children().filter(func(n): return n.scene_file_path == CHEMIN_EFFET)


func _nb_noeuds() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _images() -> void:
	for i in 3:
		await process_frame
