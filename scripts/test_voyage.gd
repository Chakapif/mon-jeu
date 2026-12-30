extends SceneTree
## =============================================================================
## test_voyage.gd — Le train de la carte d'essai à la carte de jeu : deux parties, jamais mélangées
## =============================================================================
##   godot --headless --path . -s res://scripts/test_voyage.gd
## La gare elle-même : test_gare.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Accueil := preload("res://scripts/accueil.gd")
const Gare := preload("res://scripts/gare.gd")

const CHEMIN := "user://test_voyage.json"  # carte d'essai
const CHEMIN_JEU := "user://test_voyage_jeu.json"
const CHOIX := "user://test_voyage.cfg"

var _echecs := 0
var _sauvegarde: Node
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n := 5) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000.0)
	while Time.get_ticks_msec() < fin:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _effacer() -> void:
	for chemin in [CHEMIN, CHEMIN_JEU, CHOIX]:
		for fichier in [chemin, chemin + ".precedent"]:
			if FileAccess.file_exists(fichier):
				DirAccess.remove_absolute(fichier)


func _partie(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu["partie"] if lu is Dictionary and lu.has("partie") else {}


func _gare() -> Node3D:
	return get_first_node_in_group("gare") as Node3D


func _cartes_ouvertes() -> int:
	return root.get_children().filter(func(n: Node) -> bool: return n.has_node("Player")).size()


func _lancer() -> void:
	_effacer()
	_sauvegarde = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_sauvegarde._automatique = true  # comme en jeu
	_sauvegarde._autre_chemin = CHEMIN
	Accueil.chemin_choix = CHOIX

	print("\n-- La partie de la carte de jeu --")
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await scene_changed
	await _images(20)
	_verifier(_gare() == null, "la carte de jeu n'a pas de gare")
	var racine := root.get_children().map(func(n: Node) -> String: return n.name)  # sur la carte de jeu, où l'on finit
	_joueur.inventaire.gagner_pieces(7)
	var ici := Vector3(80.0, 0.5, 0.0)
	current_scene.get_node("Player").global_position = ici
	await _images()
	_verifier(_sauvegarde.ecrire_maintenant(), "elle s'écrit")
	unload_current_scene()
	await process_frame
	Cartes.quitter(self)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await scene_changed
	await _images(20)

	print("\n-- De la carte d'essai à la carte de jeu --")
	_verifier(_joueur.inventaire.pieces == 0, "la carte d'essai a sa partie à elle")
	_joueur.inventaire.gagner_pieces(500)
	var quai: Vector3 = _gare().descente
	await _voyager("essai", "jeu", CHEMIN)
	_verifier(int(_partie(CHEMIN)["joueur"]["pieces"]) == 500, "la partie de la carte d'essai est écrite")
	_verifier(_ou(CHEMIN).distance_to(quai) < 0.1, "elle reprendra au quai %s" % _ou(CHEMIN))
	_verifier(_joueur.inventaire.pieces == 7, "la carte de jeu a retrouvé sa partie")
	var heros: Node3D = current_scene.get_node("Player")
	_verifier(Vector2(heros.global_position.x, heros.global_position.z).distance_to(Vector2(ici.x, ici.z)) < 1.0,
		"le héros est là où il l'avait laissée %s" % heros.global_position)
	_verifier(not Catalogue.systeme_actif("terminal"), "les réglages sont ceux de la carte de jeu")
	var choix := ConfigFile.new()
	choix.load(CHOIX)
	_verifier(choix.get_value("accueil", "carte", "") == "jeu", "l'accueil proposera la carte de jeu")
	# PasserLaScene (passer_la_scene.gd) : posé par les scènes de la carte d'essai, il reste exprès.
	var restes := root.get_children().map(func(n: Node) -> String: return n.name).filter(func(n: String) -> bool:
		return n not in racine and n != "PasserLaScene")
	_verifier(restes.is_empty(), "rien du train n'est resté à la racine %s" % [restes])

	unload_current_scene()
	await process_frame
	Cartes.quitter(self)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await scene_changed
	await _images(20)
	_verifier(_joueur.inventaire.pieces == 500, "de retour par l'accueil, la carte d'essai retrouve la sienne")
	await _tester_la_voie_bloquee()
	_effacer()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ou(chemin: String) -> Vector3:
	var lu: Dictionary = _partie(chemin)["position"]
	return Vector3(lu["x"], lu["y"], lu["z"])


func _voyager(de: String, vers: String, chemin: String) -> void:
	var gare := _gare()
	_verifier(current_scene.carte == de and gare != null, "au départ : carte %s" % de)
	gare.partir(gare.reglages["destinations"][0])
	var plus_d_une := [false]
	var compter := func() -> void: plus_d_une[0] = plus_d_une[0] or _cartes_ouvertes() > 1
	process_frame.connect(compter)
	var dans_le_tunnel := await _jusqu_a(func() -> bool:
		return get_first_node_in_group("voyage") != null, 40.0)
	_verifier(dans_le_tunnel and current_scene.carte == de, "le train entre dans la galerie avant que la carte change")
	var change := await _jusqu_a(func() -> bool:
		return current_scene != null and current_scene.carte == vers, 90.0)
	_verifier(change, "la carte a changé : %s" % vers)
	if not change:
		return
	if _gare() == null:  # la carte de jeu : il reprend là où il était
		var fini := await _jusqu_a(func() -> bool: return get_nodes_in_group("voyage").is_empty(), 40.0)
		process_frame.disconnect(compter)
		await _images(60)
		var arrive: CharacterBody3D = current_scene.get_node("Player")
		_verifier(fini and not paused and arrive.is_physics_processing() and not arrive.get_node("CombatJoueur").intouchable,
			"pas de gare ici : le tunnel disparaît, le héros a la main")
		_verifier(not plus_d_une[0], "jamais deux cartes à la fois")
		_verifier(FileAccess.file_exists(chemin), "partie écrite : %s" % chemin.get_file())
		return
	var vu := await _jusqu_a(func() -> bool:
		return _gare() != null and _gare().etat == Gare.Etat.ARRIVEE, 40.0)
	gare = _gare()
	var heros: CharacterBody3D = current_scene.get_node("Player")
	_verifier(vu and heros.global_position.distance_to(gare.train.place_du_voyageur()) < 0.6
		and heros.global_position.z > Gare.ENTREE, "le héros arrive dans le wagon, du fond de la galerie")
	_verifier(heros.get_node("CombatJoueur").intouchable, "encore à l'abri")
	_verifier(gare.train._voitures[0]["noeud"].global_position.z < heros.global_position.z, "la locomotive sort la première")
	var arrive := await _jusqu_a(func() -> bool: return gare.etat == Gare.Etat.A_QUAI, 40.0)
	process_frame.disconnect(compter)
	await _images(60)
	_verifier(arrive and heros.global_position.distance_to(gare.descente) < 0.5 and heros.is_on_floor(),
		"il descend sur le quai %s" % heros.global_position)
	_verifier(not heros.get_node("CombatJoueur").intouchable and heros.is_physics_processing(), "et reprend la main")
	_verifier(get_nodes_in_group("voyage").is_empty() and not paused, "le tunnel a disparu")
	_verifier(not plus_d_une[0], "jamais deux cartes à la fois")
	_verifier(FileAccess.file_exists(chemin), "partie écrite : %s" % chemin.get_file())


func _tester_la_voie_bloquee() -> void:
	print("\n-- L'autre carte ne s'ouvre pas --")
	var gare := _gare()
	var carte := current_scene
	var messages: Array[String] = []
	gare.message.connect(func(texte: String) -> void: messages.append(texte))
	gare.partir({"carte": "essai", "nom": "", "texte": "", "scene": "res://scenes/n_existe_pas.tscn"})
	var parti := await _jusqu_a(func() -> bool: return get_first_node_in_group("voyage") != null, 40.0)
	var rentre := await _jusqu_a(func() -> bool: return gare.etat == Gare.Etat.A_QUAI, 60.0)
	await _images(60)
	var heros: CharacterBody3D = carte.get_node("Player")
	_verifier(parti and rentre and current_scene == carte, "le train revient, la carte n'a pas changé")
	_verifier("La voie est bloquée, retour à la gare." in messages, "et le dit")
	_verifier(heros.global_position.distance_to(gare.descente) < 0.5 and not heros.get_node("CombatJoueur").intouchable,
		"le héros est sur le quai, comme avant")
	_verifier(_joueur.inventaire.pieces == 500 and _sauvegarde.actif, "sa partie continue")
