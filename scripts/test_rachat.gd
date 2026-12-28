extends SceneTree
## =============================================================================
## test_rachat.gd — La partie « Rachat » de la boutique
## =============================================================================
##   godot --headless --path . -s res://scripts/test_rachat.gd
## Après « -- --dessin=CHEMIN » : écrit aussi la disposition de la fenêtre
## (rectangles et textes), pour la dessiner sans ouvrir de fenêtre.

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const Butin := preload("res://scripts/butin.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _allumer(oui: bool) -> void:
	Catalogue.systeme_actif("rachat_marchand")  # charge les données d'abord
	Catalogue._systemes["rachat_marchand"] = oui


func _lancer() -> void:
	print("=== Rachat ===")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(not Catalogue.systeme_actif("rachat_marchand"), "éteint sur la carte de jeu")
	_tester_eteint()
	_allumer(true)
	_tester_echanges()
	_tester_liste()
	_tester_sauvegarde()
	await _tester_en_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_eteint() -> void:
	var joueur := Joueur.new()
	joueur.inventaire.ajouter("epee")
	joueur.marchand.vendre("epee", joueur.inventaire)
	_verifier(joueur.marchand.rachats.is_empty(), "éteint : rien n'est noté")
	joueur.free()


func _tester_echanges() -> void:
	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	var boutique: Marchand = joueur.marchand
	sac.ajouter("epee:rare")
	sac.ajouter("epee")
	sac.gagner_pieces(500)
	var avant := sac.vers_dictionnaire()
	var pieces := sac.pieces
	boutique.vendre("epee:rare", sac)
	var recu := sac.pieces - pieces
	_verifier(boutique.rachats == [{"cle": "epee:rare", "quantite": 1, "prix": recu}] and recu > 0,
		"la vente est notée au prix reçu (%d)" % recu)
	_verifier(boutique.reprendre(0, sac) == "" and sac.vers_dictionnaire() == avant
		and sac.pieces == pieces and boutique.rachats.is_empty(),
		"racheté : même objet, même rareté, même bourse, la ligne s'en va")

	boutique.vendre("epee", sac)
	sac.payer(sac.pieces)
	_verifier(boutique.reprendre(0, sac) == "Pas assez de pièces." and sac.compter("epee") == 0
		and boutique.rachats.size() == 1, "refus : pas assez de pièces")
	sac.gagner_pieces(100000)
	sac.ajouter("dague", int(Catalogue.reglages_butin()["cases_sac"]) - sac.places_prises())
	pieces = sac.pieces
	_verifier(boutique.reprendre(0, sac) == "Sac plein." and sac.pieces == pieces
		and boutique.rachats.size() == 1, "refus : sac plein")

	# Une pile vendue d'affilée reste une ligne, rachetée d'un coup.
	sac.vider()
	boutique.rachats.clear()
	sac.ajouter("potion_vie", 20)
	pieces = sac.pieces
	for i in 20:
		boutique.vendre("potion_vie", sac)
	_verifier(boutique.rachats.size() == 1 and boutique.rachats[0]["quantite"] == 20
		and boutique.rachats[0]["prix"] == sac.pieces - pieces, "pile de 20 : une ligne")
	_verifier(boutique.reprendre(0, sac) == "" and sac.compter("potion_vie") == 20 and sac.pieces == pieces,
		"pile rachetée en entier, au prix reçu")

	sac.vider()
	sac.ajouter("epee:rare")
	sac.ajouter("potion_vie", 5)
	pieces = sac.pieces
	for i in 100:
		for cle in ["epee:rare", "potion_vie"]:
			boutique.vendre(cle, sac)
			boutique.reprendre(0, sac)
	_verifier(sac.pieces == pieces and sac.compter("epee:rare") == 1 and sac.compter("potion_vie") == 5
		and boutique.rachats.is_empty(), "100 ventes et rachats : ni or ni objet créé")
	joueur.free()


func _tester_liste() -> void:
	var joueur := Joueur.new()
	var cles := []
	for objet in ["epee", "hache", "dague", "baton"]:
		for rarete in ["commun", "peu_commun", "rare", "epique"]:
			cles.append(Butin.cle(objet, rarete))
	for i in 13:
		joueur.inventaire.ajouter(cles[i])
		joueur.marchand.vendre(cles[i], joueur.inventaire)
	var notees: Array = joueur.marchand.rachats.map(func(v): return v["cle"])
	_verifier(notees.size() == 12 and notees[0] == cles[12] and not cles[0] in notees,
		"13 ventes : les 12 dernières, la plus récente d'abord")
	joueur.free()


func _tester_sauvegarde() -> void:
	var joueur := Joueur.new()
	joueur.inventaire.ajouter("epee:rare")
	joueur.inventaire.ajouter("potion_vie", 3)
	joueur.marchand.vendre("epee:rare", joueur.inventaire)
	joueur.marchand.vendre("potion_vie", joueur.inventaire)
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = "user://test_rachat.json"
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.marchand.rachats == joueur.marchand.rachats,
		"sauvegarde : la liste revient identique")
	var ancien: Dictionary = joueur.vers_dictionnaire()
	ancien["marchand"].erase("rachats")
	relu.charger_dictionnaire(ancien)
	_verifier(relu.marchand.rachats.is_empty(), "sauvegarde ancienne : liste vide")
	DirAccess.remove_absolute(sauvegarde.chemin)
	sauvegarde.free()
	joueur.free()
	relu.free()


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _clic(ou: Vector2, bouton: MouseButton, double := false) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)
	await _images(2)
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.pressed = enfonce
		clic.double_click = double and enfonce
		root.push_input(clic, true)
		await _images(2)


func _tester_en_jeu() -> void:
	root.size = Vector2i(1280, 720)
	var auto: Node = root.get_node("Sauvegarde")
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	await _images(20)
	_verifier(Catalogue.systeme_actif("rachat_marchand"), "allumé sur la carte d'essai")
	var donnees := root.get_node("Joueur")
	var boutique: CanvasLayer = scene.get_node("Boutique")
	var pnj: Node3D = scene.get_node("Pnjs/Gaspard")
	scene.get_node("Player").global_position = pnj.global_position + Vector3(-2.5, 0.5, 0.0)
	await _images(10)
	var sac: Inventaire = donnees.inventaire
	sac.vider()
	donnees.marchand.rachats.clear()
	for cle in ["epee:rare", "hache:peu_commun", "casque", "dague"]:
		sac.ajouter(cle)
		donnees.marchand.vendre(cle, sac)
	sac.ajouter("potion_vie", 8)
	for i in 6:
		donnees.marchand.vendre("potion_vie", sac)
	sac.gagner_pieces(2000)
	boutique.ouvrir(pnj)
	boutique.onglets.current_tab = boutique.VENDRE
	await _images(5)
	_verifier(boutique.liste_rachat.is_visible_in_tree() and boutique.liste_rachat.get_child_count() == 5,
		"la partie « Rachat » montre les 5 ventes")
	_verifier(root.get_visible_rect().encloses(boutique.panneau.get_global_rect()),
		"la fenêtre tient dans l'écran")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--dessin="):
			_dessiner(boutique.panneau, argument.substr("--dessin=".length()))

	var centre: Vector2 = boutique.liste_rachat.get_child(1).get_global_rect().get_center()
	var pieces := sac.pieces
	var prix: int = donnees.marchand.rachats[1]["prix"]
	await _clic(centre, MOUSE_BUTTON_LEFT)
	_verifier(sac.compter("dague") == 1 and sac.pieces == pieces - prix
		and donnees.marchand.rachats.size() == 4, "clic : racheté, « %s »" % boutique.message.text)
	await _clic(centre, MOUSE_BUTTON_LEFT, true)
	_verifier(donnees.marchand.rachats.size() == 4, "double clic : la ligne voisine n'est pas rachetée")

	boutique.fermer()
	# Partie perdue puis recommencée : la liste part avec le reste, sinon
	# l'équipement perdu se rachèterait.
	current_scene = scene
	auto.recommencer()
	await _images(10)
	_verifier(donnees.marchand.rachats.is_empty() and donnees.personnage.obtenir_niveau() == 1,
		"nouvelle manche au niveau 1 : la liste est vide")


func _dessiner(panneau: Control, chemin: String) -> void:
	var elements := []
	for noeud in [panneau] + panneau.find_children("*", "Control", true, false):
		if not noeud.is_visible_in_tree():
			continue
		var r: Rect2 = noeud.get_global_rect()
		var element := {"classe": noeud.get_class(), "rect": [r.position.x, r.position.y, r.size.x, r.size.y]}
		if noeud is Label or noeud is Button:
			element["texte"] = noeud.text
		if noeud is Button:
			element["couleur"] = noeud.get_theme_color("font_color").to_html(false)
			element["icone"] = noeud.icon.resource_path if noeud.icon != null else ""
		if noeud is TextureRect and noeud.texture != null:
			element["icone"] = noeud.texture.resource_path
			if "couleur" in noeud:
				element["couleur"] = noeud.couleur.to_html(false)
		elements.append(element)
	FileAccess.open(chemin, FileAccess.WRITE).store_string(JSON.stringify(elements))
