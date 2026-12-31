extends SceneTree
## =============================================================================
## test_marchand.gd — Commerce : achat, vente, refus, renouvellement, sauvegarde
## =============================================================================
##   godot --headless --path . -s res://scripts/test_marchand.gd

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const QUETE := "quete_squelettes"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le marchand ===")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	for ligne in Catalogue.reglages_marchand()["stock"]:
		_verifier(not Catalogue.obtenir_objet(ligne["objet"]).is_empty(), "objet en vente connu : %s" % ligne["objet"])
	_tester_prix()
	_tester_echanges()
	_tester_renouvellement_et_sauvegarde()
	await _tester_en_jeu()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_prix() -> void:
	var fautes := []
	for objet in Catalogue.lister_objets():
		for rarete in Catalogue.lister_raretes():
			var cle: String = objet["id"] + ":" + rarete["id"]
			if Marchand.prix_rachat(cle) >= Marchand.prix_achat(cle):
				fautes.append(cle)
	_verifier(fautes.is_empty(), "rachat toujours inférieur à la vente : %s" % [fautes])
	var base: float = Marchand.parts_de_rarete(0)["peu_commun"]
	_verifier(is_equal_approx(Marchand.parts_de_rarete(5)["peu_commun"], base * 1.5)
		and is_equal_approx(Marchand.parts_de_rarete(10)["peu_commun"], base * 2.0)
		and is_equal_approx(Marchand.parts_de_rarete(10)["rare"], Marchand.parts_de_rarete(0)["rare"]),
		"peu commun : +10 % par palier de réputation")


func _tester_echanges() -> void:
	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	var boutique: Marchand = joueur.marchand
	boutique.stock = {"epee": 1, "potion_vie": 3}
	_verifier(boutique.acheter("epee", sac) == "Pas assez de pièces."
		and sac.compter("epee") == 0 and boutique.stock["epee"] == 1, "refus : pas assez de pièces")
	sac.gagner_pieces(1000)
	_verifier(boutique.acheter("epee", sac) == "" and sac.compter("epee") == 1
		and sac.pieces == 1000 - Marchand.prix_achat("epee"), "achat : %d pièces restantes" % sac.pieces)
	var pieces := sac.pieces
	_verifier(boutique.acheter("epee", sac) != "" and sac.compter("epee") == 1 and sac.pieces == pieces,
		"second achat du même article : épuisé, rien ne change")
	_verifier(boutique.vendre("epee", sac) == "" and sac.compter("epee") == 0
		and sac.pieces == pieces + Marchand.prix_rachat("epee"), "vente : %d pièces" % sac.pieces)
	pieces = sac.pieces
	_verifier(boutique.vendre("epee", sac) != "" and sac.pieces == pieces, "seconde vente : refusée")
	sac.ajouter("dague", int(Catalogue.reglages_butin()["cases_sac"]))
	_verifier(boutique.acheter("potion_vie", sac) == "Sac plein." and sac.pieces == pieces
		and sac.compter("potion_vie") == 0 and boutique.stock["potion_vie"] == 3, "refus : sac plein")
	joueur.free()


func _tester_renouvellement_et_sauvegarde() -> void:
	var joueur := Joueur.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	joueur.marchand.renouveler_si_besoin(joueur.quetes, rng)
	var premier: Dictionary = joueur.marchand.stock.duplicate()
	_verifier(not premier.is_empty(), "stock tiré : %s" % [premier])
	joueur.marchand.renouveler_si_besoin(joueur.quetes, rng)
	_verifier(joueur.marchand.stock == premier, "sans quête rendue, le stock ne change pas")

	joueur.inventaire.gagner_pieces(100000)
	joueur.marchand.acheter(premier.keys()[0], joueur.inventaire)
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = "user://test_marchand.json"
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	var relu := Joueur.new()
	var reussite: bool = sauvegarde.charger(relu)["reussite"]
	relu.marchand.renouveler_si_besoin(relu.quetes, rng)
	_verifier(reussite and relu.marchand.stock == joueur.marchand.stock
		and relu.inventaire.pieces == joueur.inventaire.pieces
		and relu.inventaire.vers_dictionnaire() == joueur.inventaire.vers_dictionnaire(),
		"rechargement : même stock, mêmes pièces, même sac")

	relu.quetes.accepter(QUETE)
	for i in 10:
		relu.quetes.noter_mort("squelette")
	relu.quetes.rendre(QUETE, relu.personnage)
	relu.marchand.renouveler_si_besoin(relu.quetes, rng)
	_verifier(relu.marchand.cycle == 1 and relu.marchand.stock != joueur.marchand.stock,
		"quête rendue : stock renouvelé")
	DirAccess.remove_absolute(sauvegarde.chemin)
	sauvegarde.free()
	joueur.free()
	relu.free()


func _tester_en_jeu() -> void:
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images(20)
	var donnees := root.get_node("Joueur")
	donnees.inventaire.retirer("longue_vue", donnees.inventaire.compter("longue_vue"))  # avant d'ouvrir : la vente vise la première case
	var corps: CharacterBody3D = scene.get_node("Player")
	var pnj: Node3D = scene.get_node("Pnjs/Gaspard")
	var boutique: CanvasLayer = scene.get_node("Boutique")
	var dialogue: CanvasLayer = scene.get_node("Dialogue")

	var plus_proche := INF
	for poste in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/postes_ennemis.json")):
		plus_proche = minf(plus_proche, Vector2(poste["x"], poste["z"]).distance_to(Vector2(65, -6)))
	for ennemi in scene.get_node("Ennemis").get_children():
		plus_proche = minf(plus_proche, ennemi.global_position.distance_to(pnj.global_position))
	_verifier(plus_proche > 15.0, "aucun squelette à moins de 15 m : %.1f m" % plus_proche)
	_verifier(pnj.is_in_group("pnj_amicaux") and pnj.etat_quete() == "", "PNJ amical sans quête")

	var vue: Control = scene.get_node("Carte").find_children("*", "Control", true, false).filter(
		func(n): return n.has_method("reperes"))[0]
	_verifier(vue.reperes().filter(func(r): return r.genre == "marchand").size() == 1,
		"son propre repère sur la grande carte")

	corps.global_position = pnj.global_position + Vector3(-2.5, 0.5, 0.0)
	var pivot: Node3D = corps.get_node("CameraPivot")
	pivot.rotation.y = -PI / 2.0
	await _images(30)
	var camera := root.get_camera_3d()
	var point := camera.unproject_position(pnj.global_position + Vector3(0.0, 1.2, 0.0))
	await _clic(point, MOUSE_BUTTON_RIGHT)
	_verifier(boutique.est_ouvert() and not dialogue.est_ouvert(), "clic droit bref : la boutique s'ouvre")

	donnees.inventaire.gagner_pieces(100000)
	await _images(2)
	_verifier(root.get_visible_rect().encloses(boutique.panneau.get_global_rect()),
		"la fenêtre tient dans l'écran")
	var article: Button = boutique.liste_stock.get_child(0)
	var cle: String = article.get_meta("cle")
	_verifier(boutique.get_script().resource_path.ends_with("/fenetre_marchand.gd")
		and article.tooltip_text.contains("Dégâts %d, armure %d" % [
			Catalogue.obtenir_objet(cle)["degats"], Catalogue.obtenir_objet(cle)["armure"]]),
		"carte de jeu : la fenêtre et l'info-bulle d'avant")
	var pieces: int = donnees.inventaire.pieces
	await _clic(article.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_verifier(donnees.inventaire.compter(cle) == 1
		and donnees.inventaire.pieces == pieces - Marchand.prix_achat(cle),
		"achat à la souris : %s, « %s »" % [cle, boutique.message.text])

	var reste: int = donnees.marchand.stock[cle]
	for i in 20:  # clics en rafale
		await _clic(boutique.liste_stock.get_child(0).get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_verifier(donnees.marchand.stock[cle] == 0 and donnees.inventaire.compter(cle) == 1 + reste
		and donnees.inventaire.pieces == pieces - (1 + reste) * Marchand.prix_achat(cle),
		"clics en rafale : ni doublon ni perte, puis « %s »" % boutique.message.text)

	_verifier(boutique.grille_sac.get_child_count() == 24, "les 24 cases du sac sont montrées")
	var occupee: Control = boutique.grille_sac.get_child(0)
	pieces = donnees.inventaire.pieces
	var tenus: int = donnees.inventaire.compter(cle)
	await _clic(occupee.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_verifier(donnees.inventaire.compter(cle) == tenus - 1
		and donnees.inventaire.pieces == pieces + Marchand.prix_rachat(cle),
		"vente à la souris : « %s »" % boutique.message.text)
	# La place d'un objet vendu reste vide : le clic suivant ne vend pas le voisin.
	donnees.inventaire.ajouter("dague", 1)
	donnees.inventaire.ajouter("hache", 1)
	await _images(2)
	var rang := -1
	for i in boutique.grille_sac.get_child_count():
		if boutique.grille_sac.get_child(i).get("cle") == "dague":
			rang = i
	var ou: Vector2 = boutique.grille_sac.get_child(rang).get_global_rect().get_center()
	# Le stock est tiré au hasard : une dague ou une hache a pu être achetée plus haut.
	var dagues: int = donnees.inventaire.compter("dague")
	var haches: int = donnees.inventaire.compter("hache")
	await _clic(ou, MOUSE_BUTTON_RIGHT)
	await _clic(ou, MOUSE_BUTTON_RIGHT)
	_verifier(donnees.inventaire.compter("dague") == dagues - 1 and donnees.inventaire.compter("hache") == haches,
		"double clic sur une case : un seul objet vendu")
	await _touche(KEY_ESCAPE)
	_verifier(not boutique.est_ouvert(), "Échap ferme")
	await _clic(point, MOUSE_BUTTON_RIGHT)
	await _touche(KEY_J)
	_verifier(not boutique.est_ouvert(), "ouvrir le journal ferme la boutique")
	await _touche(KEY_J)
	await _clic(point, MOUSE_BUTTON_RIGHT)
	corps.global_position += Vector3(-6.0, 0.0, 0.0)
	await _images(3)
	_verifier(not boutique.est_ouvert(), "s'éloigner ferme la boutique")
	scene.free()


func _clic(ou: Vector2, bouton: MouseButton) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)
	await _images(2)
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await _images(2)


func _touche(code: Key) -> void:
	for enfonce in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = enfonce
		root.push_input(evenement, true)
		await process_frame
	await _images(2)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
