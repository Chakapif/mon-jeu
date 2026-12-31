extends SceneTree
## =============================================================================
## test_duels_et_histoire.gd — Un duel d'essai ne compte jamais, un duel de l'histoire toujours
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_duels_et_histoire.gd
## Sur la carte d'essai, Benkei, Talos, Garm et Garlon, chacun gagné deux fois pendant l'étape qui
## l'attend : par une commande (/monde, /garm, comme les boutons « À tester »), l'histoire ne bouge
## pas ; par la porte du jeu, l'étape finit et sa victoire reste. Garlon n'a pas d'étape à lui :
## ni l'une ni l'autre ne font bouger l'histoire. Le combat final a les siens :
## test_etapes_qui_attendent.gd. N'écrit que dans un fichier à lui.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_duels_et_histoire.json"

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	if not ok:
		_echecs += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _passage() -> Node:
	return PassageMonde.de(_heros())


func _d():
	return root.get_node("Histoire").deroulement


func _cle() -> String:
	return str(_d().cle_de_l_etape())


func _lancer() -> void:
	print("=== Les duels et l'histoire ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _secondes(3.0)
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	root.get_node("Joueur").personnage.immortel = true
	await _garm()
	await _derriere_une_porte("sabres", "pont_des_sabres", "benkei", _gagner_benkei)
	await _derriere_une_porte("labyrinthe", "labyrinthe", "talos", _gagner_talos)
	await _garlon()
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	quit(1 if _echecs > 0 else 0)


# L'histoire à cette étape, son script posé.
func _a_l_etape(numero: String, etape: String) -> void:
	root.get_node("Histoire")._commande({"numero": numero})
	for i in 20:
		if _cle().get_slice("/", 1) == etape:
			break
		_d().finir_etape(_cle().get_slice("/", 1))
	await _secondes(1.0)
	_verifier(_cle().get_slice("/", 1) == etape, "l'histoire attend « %s » (%s)" % [etape, _cle()])


func _par_la_commande(texte: String, monde: String) -> void:
	Commandes.executer(texte)
	_verifier(await _jusqu_a(func() -> bool: return _passage().nom == monde and not _passage()._en_route, 30.0), "%s : dans « %s »" % [texte, monde])


# Comme la porte du jeu : elle appelle partir(), sans rien d'autre.
func _par_la_porte(monde: String) -> void:
	_verifier(_passage().partir(_heros(), monde), "la porte du jeu mène à « %s »" % monde)
	await _jusqu_a(func() -> bool: return _passage().nom == monde and not _passage()._en_route, 30.0)


func _rentrer() -> void:
	await _secondes(1.0)
	_passage().revenir(_heros())
	await _jusqu_a(func() -> bool: return not _passage().ailleurs() and not _passage()._en_route, 20.0)
	await _secondes(1.0)


func _su(monde: String) -> bool:
	return root.get_node("Joueur").histoire.sait("fait:vaincu_" + monde)


# --- Gagner, comme le jeu le fait : la vraie fin de chaque duel -------------------------------

func _gagner_benkei() -> void:
	_passage().monde.combat.commencer()
	await _secondes(0.5)
	_passage().monde.combat._mourir()


func _gagner_talos() -> void:
	_passage().monde.combat._commencer()
	await _secondes(0.5)
	_passage().monde.combat._mourir()


func _derriere_une_porte(etape: String, monde: String, qui: String, gagner: Callable) -> void:
	print("\n-- %s --" % qui)
	await _a_l_etape("12", etape)
	var avant := _cle()
	await _par_la_commande("/monde " + monde, monde)
	await gagner.call()
	await _rentrer()
	_verifier(_cle() == avant and not _su(monde), "%s gagné par une commande : l'histoire n'a pas bougé (%s)" % [qui, _cle()])
	# Entré par la porte, puis relancé sur place par une commande : c'est redevenu un essai.
	if qui == "benkei":
		await _par_la_porte(monde)
		Commandes.executer("/benkei")
		await gagner.call()
		await _rentrer()
		_verifier(_cle() == avant and not _su(monde), "relancé sur place par /benkei : il ne compte pas (%s)" % _cle())
	await _par_la_porte(monde)
	await gagner.call()
	_verifier(_cle() == avant, "%s gagné par la porte : il reste à revenir" % qui)
	await _rentrer()
	_verifier(_cle() != avant and _su(monde), "%s gagné par la porte : l'étape finit, la victoire reste (%s)" % [qui, _cle()])


func _garm() -> void:
	print("\n-- garm --")
	await _a_l_etape("8", "garm")
	var avant := _cle()
	await _par_la_commande("/garm", "cour_de_garm")
	_passage().monde.combat.garm._mourir()
	await _secondes(0.5)
	_verifier(_cle() == avant, "Garm vaincu par /garm : l'histoire n'a pas bougé (%s)" % _cle())
	await _rentrer()
	_verifier(_cle() == avant, "ni au retour (%s)" % _cle())
	await _par_la_porte("cour_de_garm")
	_passage().monde.combat.garm._mourir()
	await _secondes(0.5)
	_verifier(_cle() != avant, "Garm vaincu par l'arche des ruines : l'étape finit (%s)" % _cle())
	await _rentrer()
	_verifier(_cle() != avant, "et elle le reste au retour (%s)" % _cle())


func _garlon() -> void:
	print("\n-- garlon --")
	await _a_l_etape("12", "sabres")
	var avant := _cle()
	for par: String in ["commande", "porte"]:
		if par == "commande":
			await _par_la_commande("/garlon", "clairiere")
		else:
			await _par_la_porte("clairiere")
		_passage().monde.combat._mourir()
		await _rentrer()
		_verifier(_cle() == avant, "Garlon vaincu par la %s : aucune étape ne l'attend, l'histoire n'a pas bougé (%s)" % [par, _cle()])
