extends SceneTree
## Tests headless des vagues (/vague), sur les vraies cartes :
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_vagues.gd

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0
var _signaux: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	for i in 5:
		await physics_frame
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("geants_vague", false)  # au hasard : voir test_geants_vague.gd
	Catalogue.forcer_systeme("vagues_solides", false)  # les vagues ordinaires, encore celles des autres cartes


func _secondes(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame


func _tuer(vagues: Node) -> void:
	for ennemi in vagues.ennemis_vivants():
		ennemi.subir_degats(100000)
	await _secondes(0.2)


func _lancer() -> void:
	var joueur: Node = root.get_node("Joueur")

	print("\n-- Carte de jeu : éteint --")
	await _ouvrir("jeu")
	_verifier(current_scene.get_node_or_null("Vagues") == null, "pas de vagues")
	_verifier(float(Catalogue.reglages_vagues().get("part_tireurs", 0.0)) == 0.0, "aucun tireur prévu dans les vagues")

	print("\n-- Carte d'essai : à la demande seulement --")
	joueur.reinitialiser()
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	var vagues: Node = current_scene.get_node("Vagues")
	var moi: CharacterBody3D = current_scene.get_node("Player")
	var personnage = joueur.personnage
	personnage.definir_pv_max(1000000)
	personnage.definir_pv(1000000)
	await _secondes(5.0)
	_verifier(not vagues.en_cours() and vagues.restants() == 0, "aucune vague ne part toute seule")
	var du_monde := get_nodes_in_group("ennemis").size()

	vagues.vague_commencee.connect(func(n): _signaux.append("debut %d" % n))
	vagues.vague_finie.connect(func(n): _signaux.append("fin %d" % n))
	vagues.serie_arretee.connect(func(n): _signaux.append("arret %d" % n))
	var camera := root.get_camera_3d()
	var vus := []
	var arrivees := []  # à quelle distance du joueur chacun arrive
	vagues.child_entered_tree.connect(func(n):
		if n is CharacterBody3D:
			arrivees.append(n.position.distance_to(moi.global_position))
			vus.append(camera.is_position_in_frustum(n.position + Vector3.UP)))
	_verifier(vagues.commande(PackedStringArray()).begins_with("Vagues lancées"), "/vague")
	await _secondes(2.0)
	_verifier(vagues.numero == 1 and vagues.restants() == 3 and _signaux == ["debut 1"], "vague 1 : 3 squelettes, signal")
	_verifier(vus.size() == 3 and not vus.has(true), "placés hors de la vue %s" % [vus])
	_verifier(joueur.vague == 1, "le numéro est dans le joueur sauvegardé")
	var niveau: int = personnage.obtenir_niveau()
	var premier: Node3D = vagues.ennemis_vivants()[0]
	var avant := premier.global_position.distance_to(moi.global_position)
	await _secondes(1.0)
	var distance := premier.global_position.distance_to(moi.global_position)
	# Depuis son arrivée : une seconde après, il est parfois déjà au contact.
	_verifier(distance < arrivees[0] - 1.0, "ils viennent vers le joueur (%.1f m, puis %.1f m, puis %.1f m)" % [
		arrivees[0], avant, distance])
	# Plus loin que la limite (vagues.json, « distance_semee », et la place laissée par les îles) :
	# en deçà, il revient en courant.
	premier.global_position = moi.global_position + Vector3(90, 0, 0)
	await _secondes(0.5)
	_verifier(premier.global_position.distance_to(moi.global_position) < 20.0, "semé : il revient")
	await _tuer(vagues)
	_verifier(_signaux == ["debut 1", "fin 1"] and vagues.numero == 2, "vague finie, la 2 suit")
	_verifier(personnage.obtenir_niveau() > niveau, "ce sont des squelettes ordinaires : ils donnent des niveaux")
	await _secondes(3.5)
	_verifier(vagues.restants() == 4 and vagues.ennemis_vivants().any(
		func(e): return e.id_pnj == "squelette_bretteur" and e.vitesse > e.donnees["vitesse"]), "vague 2 : 4, avec un rapide")

	var reponse: String = vagues.commande(PackedStringArray(["9"]))
	_verifier(reponse.ends_with("9.") and vagues.numero == 9, "/vague 9")
	await _secondes(2.5)
	_verifier(vagues.restants() == 11, "vague 9 : 11 squelettes")
	_verifier(vagues.commande(PackedStringArray(["abc"])).begins_with("Usage") and vagues.numero == 9, "argument inconnu : usage")

	print("\n-- Joueur en haut d'une tour : ils renoncent, et reviennent quand il descend --")
	vagues.lancer(2)
	await _secondes(2.0)
	var en_bas := moi.global_position
	moi.global_position = Vector3(100.0, 12.0, -30.0)
	await _secondes(5.0)  # le temps d'être ramenés près de lui, puis de renoncer
	var ramenes := 0
	var places := {}
	var deja := {}
	for i in 60 * 30:
		for e: Node3D in vagues.ennemis_vivants():
			if places.has(e) and e.global_position.distance_to(places[e]) > 3.0:
				# Le dernier apparu est amené près du héros une fois, puis renonce comme les autres.
				ramenes += int(deja.has(e))
				deja[e] = true
				print("    ramené %.1f s après : de %s en %s" % [i / 60.0, places[e].snappedf(0.1), e.global_position.snappedf(0.1)])
			places[e] = e.global_position
		await physics_frame
	_verifier(moi.global_position.y > 8.0 and ramenes == 0, "en haut (%.0f m), personne n'est ramené sans cesse sous lui (%d fois de trop en 30 s)" % [
		moi.global_position.y, ramenes])
	_verifier(vagues.ennemis_vivants().all(func(e): return e.etat != e.Etat.POURSUITE), "aucun ne court contre le mur")
	moi.global_position = en_bas
	await _secondes(8.0)
	_verifier(vagues.ennemis_vivants().all(func(e): return e.global_position.distance_to(en_bas) < 6.0), "il redescend : ils sont là")

	print("\n-- Des arbalétriers à partir de la vague 3 --")
	var tireurs := {}
	var compter := func(n: int, composition: Array):
		tireurs[n] = [composition.count("squelette_arbaletrier"), composition.size()]
	vagues.vague_preparee.connect(compter)
	for n in [2, 3, 13]:
		vagues.lancer(n)
		await _secondes(1.3)
	vagues.vague_preparee.disconnect(compter)
	_verifier(tireurs == {2: [0, 4], 3: [1, 5], 13: [3, 15]}, "un sur cinq dès la vague 3 : %s" % [tireurs])

	print("\n-- Vague spéciale : remplacer et retenir --")
	var speciale := func(n: int, composition: Array):
		if n == 3:
			composition.clear()
			composition.append("squelette_hache")
			vagues.retenir_fin(&"exemple")
	vagues.vague_preparee.connect(speciale)
	_signaux.clear()
	vagues.lancer(3)
	await _secondes(2.0)
	_verifier(vagues.restants() == 1 and vagues.ennemis_vivants()[0].id_pnj == "squelette_hache", "les ennemis sont remplacés")
	await _tuer(vagues)
	await _secondes(1.0)
	_verifier(vagues.numero == 3 and not _signaux.has("fin 3"), "la fin est retenue")
	vagues.liberer_fin(&"exemple")
	await _secondes(0.2)
	_verifier(_signaux.has("fin 3") and vagues.numero == 4, "libérée : la vague finit")
	vagues.vague_preparee.disconnect(speciale)

	print("\n-- Reprise, arrêt, mort --")
	vagues.lancer(5)
	await _secondes(2.0)
	await _ouvrir("jeu")
	await _ouvrir("essai")
	vagues = current_scene.get_node("Vagues")
	_verifier(vagues.numero == 5, "en revenant : début de la même vague")
	await _secondes(2.0)
	var monde: int = get_nodes_in_group("ennemis").size() - vagues.restants()
	vagues.commande(PackedStringArray(["stop"]))
	await _secondes(0.2)
	_verifier(not vagues.en_cours() and joueur.vague == 0 and vagues.get_children().all(func(n): return not n is CharacterBody3D),
		"/vague stop : plus de squelettes de vague")
	_verifier(get_nodes_in_group("ennemis").size() == monde and monde > 0 and du_monde > 0, "ceux du monde restent (%d)" % monde)
	vagues.lancer(2)
	await _secondes(2.0)
	joueur.inventaire.gagner_pieces(77)
	_signaux.clear()
	vagues.serie_arretee.connect(func(n): _signaux.append("arret %d" % n))
	joueur.personnage.definir_pv(0)
	await _fin_de_la_mort()
	_verifier(not vagues.en_cours() and vagues.restants() == 0 and _signaux == ["arret 2"], "mort : les vagues s'arrêtent")
	_verifier(joueur.inventaire.pieces >= 77, "rien d'autre n'est perdu")

	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Après un coup mortel : la remise à neuf a lieu quand l'écran est noir, puis
# l'image revient (voir retour_au_spawn.gd).
func _fin_de_la_mort() -> void:
	var retour := get_first_node_in_group("retour_au_spawn")
	for i in 900:
		if retour == null or not retour.en_cours():
			break
		await physics_frame
	for i in 5:
		await physics_frame
