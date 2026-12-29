extends SceneTree
## =============================================================================
## test_tout_vendre.gd — « Tout vendre », et les objets protégés de la vente
## =============================================================================
##   godot --headless --path . -s res://scripts/test_tout_vendre.gd
## Après « -- --images=DOSSIER », avec un vrai rendu : une image du sac.

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const Butin := preload("res://scripts/butin.gd")
const TestThemes := preload("res://scripts/test_themes_interface.gd")
const FICHIER := "user://test_tout_vendre.json"

var _nb := 0
var _echecs := 0
var _images_dans := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			_images_dans = argument.trim_prefix("--images=")
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Tout vendre ===")
	_tester_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_tester_tri()
	_tester_arme_rangee()
	_tester_grande_vente()
	_tester_protection()
	_tester_sauvegarde()
	_tester_mort()
	await _tester_en_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Le modèle ----------------------------------------------------------------

func _tester_carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	var joueur := Joueur.new()
	joueur.inventaire.ajouter("epee")
	joueur.inventaire.proteges = ["epee"]
	_verifier(not joueur.inventaire.est_protege("epee") and joueur.marchand.vendre("epee", joueur.inventaire) == "",
		"rien n'y est protégé : la vente ne change pas")
	joueur.free()


func _tester_tri() -> void:
	print("-- Ce qui part, ce qui reste --")
	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	sac.charger_dictionnaire({"epee:rare:20": 1, "casque:epique:35": 1, "cape:rare:12": 2, "potion_vie": 7,
		"potion_mana": 3, "buche": 45, "hache_bucheron": 1})
	joueur.personnage.equipement.equiper_objet("torse", "cuirasse:rare:30")
	sac.proteger("casque:epique:35")
	sac.pieces = 100
	var attendu := Marchand.prix_rachat("epee:rare:20") + 2 * Marchand.prix_rachat("cape:rare:12") + 45 * Marchand.prix_rachat("buche")
	var signaux := [0]
	sac.change.connect(func() -> void: signaux[0] += 1)
	var ventes: Array = joueur.marchand.vendre_tout(sac)
	_verifier(sac.vers_dictionnaire() == {"casque:epique:35": 1, "potion_vie": 7, "potion_mana": 3, "hache_bucheron": 1},
		"restent les potions, l'objet protégé et la hache de bûcheron ; les bûches partent : %s" % sac.vers_dictionnaire())
	_verifier(ventes.reduce(func(n: int, v: Dictionary) -> int: return n + v["quantite"], 0) == 48 and sac.pieces == 100 + attendu,
		"48 objets, au même prix qu'un par un (%s)" % Butin.texte_monnaie(attendu))
	_verifier(joueur.personnage.equipement.obtenir("torse") == "cuirasse:rare:30", "ce qui est porté n'est pas vendu")
	_verifier(signaux[0] <= 2, "le sac ne prévient pas à chaque objet (%d fois)" % signaux[0])
	_verifier(joueur.marchand.vendre_tout(sac).is_empty() and sac.pieces == 100 + attendu, "une deuxième fois : rien à vendre, rien ne change")
	sac.vider()
	_verifier(joueur.marchand.vendre_tout(sac).is_empty(), "sac vide : rien")
	joueur.free()


# La longue-vue en main, l'arme d'avant attend dans le sac.
func _tester_arme_rangee() -> void:
	print("-- La longue-vue en main --")
	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	sac.charger_dictionnaire({"epee:rare:20": 2, "dague": 1, "longue_vue": 1})
	joueur.equiper("arme", "epee:rare:20")
	_verifier(joueur.arme_en_attente() == "", "l'épée en main : aucune arme en attente")
	joueur.equiper("arme", "longue_vue")
	joueur.marchand.vendre_tout(sac, joueur.arme_en_attente())
	_verifier(sac.vers_dictionnaire() == {"epee:rare:20": 1}, "deux épées : celle d'avant reste, l'autre part : %s" % sac.vers_dictionnaire())
	joueur.reprendre_l_arme()
	_verifier(joueur.personnage.equipement.obtenir("arme") == "epee:rare:20" and sac.vers_dictionnaire() == {"longue_vue": 1},
		"l'épée revient en main")
	_verifier(joueur.marchand.vendre_tout(sac, joueur.arme_en_attente()).is_empty(), "la longue-vue ne part pas")
	joueur.free()


# Un sac plein d'objets tous différents.
func _sac_plein() -> Dictionary:
	var contenu := {}
	for id in ["epee", "hache", "dague", "baton", "casque", "cape"]:
		for rarete in ["commun", "peu_commun", "rare", "epique"]:
			contenu[Butin.cle(id, rarete, 30)] = 1
	return contenu


func _tester_grande_vente() -> void:
	print("-- Plus de 12 objets, puis tout racheter --")
	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	var marchand: Marchand = joueur.marchand
	sac.ajouter("arc:rare:30")
	marchand.vendre("arc:rare:30", sac)
	var plein := _sac_plein()
	sac.charger_dictionnaire(plein)
	sac.pieces = 500
	marchand.vendre_tout(sac)
	_verifier(sac.places_prises() == 0 and marchand.rachats.size() == 25 and marchand.rachats.back()["cle"] == "arc:rare:30",
		"24 objets vendus : tous à racheter, et la vente d'avant aussi")
	var relu := Joueur.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	_verifier(relu.marchand.rachats == marchand.rachats, "partie rechargée : la liste est entière")
	relu.free()
	var refus := []
	for i in 24:
		refus.append(marchand.reprendre(0, sac))
	_verifier(refus.all(func(r: String) -> bool: return r == "") and sac.vers_dictionnaire() == plein and sac.pieces == 500,
		"tout racheté : le même sac, la même bourse")

	marchand.vendre_tout(sac)
	sac.ajouter("potion_vie", 1)
	for i in 11:
		sac.ajouter("arbalete:rare:%d" % (i + 1))
		marchand.vendre("arbalete:rare:%d" % (i + 1), sac)
	_verifier(marchand.rachats.size() == 11 + 24, "11 ventes de plus : la grande vente est toujours là en entier")
	sac.ajouter("arbalete:rare:12")
	marchand.vendre("arbalete:rare:12", sac)
	_verifier(marchand.rachats.size() == 12, "une de plus : elle comptait pour une seule des 12 dernières")
	joueur.free()


func _tester_protection() -> void:
	print("-- Protéger --")
	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	sac.ajouter("epee:rare:20")
	sac.proteger("epee:rare:20")
	var refus: String = joueur.marchand.vendre("epee:rare:20", sac)
	_verifier(refus == "Cet objet est protégé de la vente." and sac.possede("epee:rare:20"), "un par un non plus : « %s »" % refus)
	_verifier(not sac.est_protege("epee:rare:21") and not sac.est_protege("epee:epique:20"), "un autre niveau, une autre qualité : pas protégés")
	sac.proteger("epee:rare:20", false)
	_verifier(joueur.marchand.vendre("epee:rare:20", sac) == "", "plus protégé : il se vend")
	joueur.free()


func _tester_sauvegarde() -> void:
	print("-- Rechargement --")
	var joueur := Joueur.new()
	joueur.inventaire.charger_dictionnaire({"hache:commun:60": 1, "cape:rare:12:force": 1, "epee": 1})
	joueur.inventaire.proteges = ["cape:rare:12:force", "hache:commun:60"]
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = FICHIER
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	# Une partie d'avant #322 : un objet au-dessus du niveau 60, protégé lui aussi.
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	lu["partie"]["joueur"]["inventaire"]["hache:commun:203"] = 1.0
	lu["partie"]["joueur"]["proteges"].append("hache:commun:203")
	FileAccess.open(FICHIER, FileAccess.WRITE).store_string(JSON.stringify(lu))
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.inventaire.proteges == ["cape:rare:12:force", "hache:commun:60"],
		"la protection revient, et suit un niveau ramené à 60 : %s" % [relu.inventaire.proteges])
	relu.marchand.vendre_tout(relu.inventaire)
	_verifier(relu.inventaire.vers_dictionnaire() == {"hache:commun:60": 2, "cape:rare:12:force": 1}, "seul le reste se vend : %s" % relu.inventaire.vers_dictionnaire())
	lu["partie"]["joueur"]["proteges"] = {"abime": 3}
	FileAccess.open(FICHIER, FileAccess.WRITE).store_string(JSON.stringify(lu))
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.inventaire.proteges.is_empty(), "liste abîmée : ignorée, la partie se charge")
	_effacer()
	sauvegarde.free()
	joueur.free()
	relu.free()


# La partie est perdue, le coffre personnel reste.
func _tester_mort() -> void:
	var vrai := root.get_node("Joueur")
	vrai.inventaire.proteges = ["cape:rare:12:force", "epee"]
	var sauvegarde := Sauvegarde.new()
	root.add_child(sauvegarde)
	sauvegarde.chemin = FICHIER
	sauvegarde.actif = true
	sauvegarde.coffre.ajouter("cape:rare:12:force")
	var perdue: bool = sauvegarde.perdre_la_partie(Vector3.ZERO)
	var relu := Joueur.new()
	sauvegarde.charger(relu)
	_verifier(perdue and relu.inventaire.proteges == ["cape:rare:12:force"],
		"après une mort : ce qui est au coffre reste protégé, le reste est oublié : %s" % [relu.inventaire.proteges])
	_effacer()
	sauvegarde.free()
	relu.free()
	vrai.reinitialiser()


func _effacer() -> void:
	for nom in DirAccess.get_files_at("user://"):
		if nom.begins_with(FICHIER.get_file()):
			DirAccess.remove_absolute("user://" + nom)


# --- À la souris --------------------------------------------------------------

func _images(n := 3) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _case(grille: GridContainer, cle: String) -> Control:
	return grille.get_children().filter(func(c: Control) -> bool: return c.get("cle") == cle)[0]


# Par Input, comme une vraie souris : le menu s'ouvre là où elle est.
func _clic(ou: Vector2, bouton: MouseButton, maj := false) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	mouvement.global_position = ou
	Input.parse_input_event(mouvement)
	await _images(2)
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.global_position = ou
		clic.pressed = enfonce
		clic.shift_pressed = maj
		Input.parse_input_event(clic)
		await _images(2)


func _tester_en_jeu() -> void:
	print("-- À la souris --")
	root.size = Vector2i(1280, 720)
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0
	journal.verbosite = "minimal"
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	var lignes := func() -> Array:
		return Array(FileAccess.get_file_as_string(journal._chemin_fichier).split("\n")).filter(
			func(l: String) -> bool: return l.contains("[marchand]")).map(func(l: String) -> String: return l.get_slice("[marchand] ", 1))
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(20)
	for nom in ["Ennemis", "BulleEnnemis"]:
		scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	var joueur := root.get_node("Joueur")
	var sac: Inventaire = joueur.inventaire
	var boutique: CanvasLayer = scene.get_node("Boutique")
	var pnj: Node3D = scene.get_node("Pnjs/Gaspard")
	pnj.process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("Player").global_position = pnj.global_position + Vector3(-2.5, 0.5, 0.0)
	var contenu := _sac_plein()
	for cle in contenu.keys().slice(0, 4):
		contenu.erase(cle)
	contenu.merge({"potion_vie": 7, "potion_mana": 3, "buche": 12, "hache_bucheron": 1})
	sac.charger_dictionnaire(contenu)
	joueur.marchand.rachats.clear()
	boutique.ouvrir(pnj)
	boutique.onglets.current_tab = boutique.VENDRE
	await _images(5)

	var hache := "hache:rare:30"
	var ou := _case(boutique.grille_sac, hache).get_global_rect().get_center()
	await _clic(ou, MOUSE_BUTTON_RIGHT)
	var menu: PopupMenu = boutique.menu
	var textes := range(menu.item_count).map(menu.get_item_text)
	_verifier(menu.visible and sac.possede(hache) and textes[0].begins_with("Vendre pour ") and textes[1] == "Protéger de la vente",
		"clic droit : un menu, rien n'est vendu : %s" % [textes])
	_verifier(Rect2(menu.position, Vector2(menu.size.x, menu.size.y / 2.0)).has_point(ou), "« Vendre » est sous la souris")
	var pointeur := float(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/curseurs.json"))["taille"])
	# Le mot commence après le bord du cadre et le retrait : le bord compte aussi, 11 pixels en fer.
	_verifier(menu.position.x + menu.get_theme_stylebox("panel").get_margin(SIDE_LEFT) + menu.get_theme_constant("item_start_padding")
		>= ou.x + pointeur, "le pointeur ne cache pas le mot")
	var ecran := root.get_visible_rect()
	_verifier([Vector2.ZERO, ecran.size, Vector2(ecran.size.x, 0.0), Vector2(0.0, ecran.size.y), ou].all(func(souris: Vector2) -> bool:
		return ecran.encloses(Rect2(boutique._coin_du_menu(souris), menu.size))), "aux quatre coins aussi, le menu reste dans l'écran")
	for controle: Control in [_case(boutique.grille_sac, hache), boutique.rayon.boutons[0]]:
		var fond := controle.get_theme_stylebox("panel", "TooltipPanel")
		var ecart: Vector2 = ProjectSettings.get_setting("display/mouse_cursor/tooltip_position_offset")
		_verifier(TestThemes.couleur_de(fond).a > 0.99 and ecart.x + fond.content_margin_left >= pointeur, "info-bulle : fond opaque, texte à côté du pointeur")
	await create_timer(0.6).timeout
	await _clic(ou, MOUSE_BUTTON_LEFT)
	_verifier(not menu.visible and not sac.possede(hache) and boutique.message.text.begins_with("Vendu : Hache"),
		"un clic au même endroit : « %s »" % boutique.message.text)

	var baton := "baton:epique:30"
	ou = _case(boutique.grille_sac, baton).get_global_rect().get_center()
	await _clic(ou, MOUSE_BUTTON_RIGHT)
	await create_timer(0.6).timeout
	await _clic(ou + Vector2(0.0, menu.size.y / 2.0), MOUSE_BUTTON_LEFT)
	_verifier(sac.est_protege(baton) and boutique.message.text.begins_with("Protégé de la vente : Bâton"),
		"deuxième ligne : « %s »" % boutique.message.text)
	var cadenas := func(grille: GridContainer) -> Array:
		return grille.get_children().filter(func(c: Control) -> bool: return c.has_node("Cadenas")).map(func(c: Control) -> String: return c.cle)
	_verifier(cadenas.call(boutique.grille_sac) == [baton] and _case(boutique.grille_sac, baton).tooltip_text.contains("Protégé de la vente"),
		"un cadenas chez le marchand, sur lui seul")
	await _clic(ou, MOUSE_BUTTON_RIGHT)
	textes = range(menu.item_count).map(menu.get_item_text)
	_verifier(menu.is_item_disabled(0) and textes[1] == "Ne plus protéger", "protégé : « Vendre » est gris, « %s »" % textes[1])
	await create_timer(0.6).timeout
	await _clic(ou, MOUSE_BUTTON_LEFT)
	_verifier(sac.possede(baton), "cliquer dessus ne le vend pas")
	menu.hide()
	if _images_dans != "":
		while get_first_node_in_group("prechauffage") != null:  # l'écran « Chargement… »
			await process_frame
		await _images(5)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_images_dans + "/vendre.png")

	# Un vrai bouton de souris tenu longtemps : le menu attend qu'il soit relâché.
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.position = _case(boutique.grille_sac, "buche").get_global_rect().get_center()
		clic.global_position = clic.position
		clic.pressed = enfonce
		Input.parse_input_event(clic)
		await create_timer(0.7).timeout
		_verifier(menu.visible != enfonce and sac.compter("buche") == 12,
			"clic droit tenu 0,7 s : %s" % ("rien encore" if enfonce else "le menu s'ouvre au relâchement, rien n'est vendu"))
	menu.hide()

	var avant: int = lignes.call().size()
	var reste := {baton: 1, "potion_vie": 7, "potion_mana": 3, "hache_bucheron": 1}
	var partis: Array = sac.vers_dictionnaire().keys().filter(func(cle: String) -> bool: return not reste.has(cle))
	var objets: int = partis.map(sac.compter).reduce(func(a: int, b: int) -> int: return a + b)
	var pieces := sac.pieces
	var restent: Array = boutique.grille_sac.get_children().filter(func(c: Control) -> bool: return reste.has(c.cle))
	var deja: Button = boutique.liste_rachat.get_child(0)
	_verifier(boutique.bouton_tout_vendre.text.begins_with("Tout vendre : %d objets pour " % objets), "le bouton annonce : « %s »" % boutique.bouton_tout_vendre.text)
	await _clic(boutique.bouton_tout_vendre.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	var bilan := "%d objets pour %s" % [objets, Butin.texte_monnaie(sac.pieces - pieces)]
	_verifier(sac.vers_dictionnaire() == reste and boutique.message.text == "Vendu : %s." % bilan, "tout vendre : « %s »" % boutique.message.text)
	var ecrites: Array = lignes.call().slice(avant)
	_verifier(ecrites.size() == partis.size() + 1
		and ecrites.slice(0, -1).all(func(l: String) -> bool: return l.begins_with("vendu : "))
		and ecrites.back() == "tout vendre : %s, chez pnj_marchand" % bilan, "au journal : une ligne par objet, puis « %s »" % ecrites.back())
	var numero := RegEx.create_from_string("#\\d+")  # celui de l'objet, mis de côté
	_verifier(lignes.call().any(func(l: String) -> bool: return numero.sub(l, "") == "protégé de la vente : %s (Bâton) ×1, chez pnj_marchand" % baton),
		"la protection aussi est au journal")
	_verifier(boutique.liste_rachat.get_child_count() == partis.size() + 1,
		"à côté, tout se rachète (%d lignes, et la hache d'avant)" % partis.size())
	_verifier(restent.size() == 4 and restent.all(func(c: Control) -> bool: return c.get_parent() == boutique.grille_sac)
		and deja == boutique.liste_rachat.get_children().back(), "ce qui n'est pas vendu n'est pas refait")
	_verifier(root.get_visible_rect().encloses(boutique.panneau.get_global_rect()), "la fenêtre tient toujours dans l'écran")
	var notees: int = lignes.call().size()
	await _clic(boutique.bouton_tout_vendre.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_verifier(boutique.bouton_tout_vendre.disabled and boutique.bouton_tout_vendre.text.ends_with("rien à vendre")
		and lignes.call().size() == notees, "une deuxième fois : bouton gris, « %s »" % boutique.bouton_tout_vendre.text)
	# Un vrai bouton : un fond et un bord à lui, différents dans chaque état.
	for bouton: Button in [boutique.bouton_tout_vendre, boutique.bouton_plus, boutique.bouton_fermer]:
		var fonds := {TestThemes.couleur_de(boutique.panneau.get_theme_stylebox("panel")): true}
		for etat in ["normal", "hover", "pressed", "disabled"]:
			var style := bouton.get_theme_stylebox(etat)
			if (style is StyleBoxTexture or style.border_width_top > 0) and style.content_margin_left >= 12.0:
				fonds[TestThemes.couleur_de(style)] = true
		_verifier(fonds.size() == 5, "« %s » : un bord, et un fond par état" % bouton.text)

	# Le pire cas : douze grandes ventes gardées.
	joueur.marchand.rachats.clear()
	var protegee: Array = sac.proteges.duplicate()
	for i in 12:
		sac.charger_dictionnaire(_sac_plein())
		sac.proteges = []
		joueur.marchand.vendre_tout(sac)
	boutique._rafraichir()
	var plus: Button = boutique.bouton_plus
	_verifier(joueur.marchand.rachats.size() == 288 and boutique.liste_rachat.get_child_count() == boutique.LIGNES_RACHAT
		and plus.is_visible_in_tree() and plus.text.contains("248"), "douze grandes ventes : 40 lignes, et « %s »" % plus.text)
	plus.pressed.emit()
	_verifier(boutique.liste_rachat.get_child_count() == 288 and not plus.visible, "un clic les montre toutes")
	joueur.marchand.rachats.clear()

	sac.charger_dictionnaire({baton: 1, "potion_vie": 2})
	sac.proteges = protegee
	await _images()
	await _clic(_case(boutique.grille_sac, "potion_vie").get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	boutique.fermer()
	_verifier(not menu.visible, "la boutique fermée, le menu l'est aussi")

	var hud: CanvasLayer = scene.get_node("Hud")
	hud.bouton_sac.pressed.emit()
	await _images()
	_verifier(cadenas.call(hud.grille_objets) == [baton], "un cadenas dans le sac")
	await _tester_maj_clic_droit(hud, sac, baton, cadenas)
	hud._fermer_tous_les_panneaux()
	var coffre: CanvasLayer = scene.get_node("Essais/CoffrePersonnel").fenetre
	var dedans: Inventaire = root.get_node("Sauvegarde").coffre
	sac.retirer(baton)
	dedans.ajouter(baton)
	coffre.ouvrir()
	await _images()
	_verifier(cadenas.call(coffre.grille_coffre) == [baton] and cadenas.call(coffre.grille_sac).is_empty(), "un cadenas dans le coffre")
	coffre.fermer()
	root.get_node("Debug")._modules.erase("log")
	var fichier: String = journal._chemin_fichier
	journal.free()
	DirAccess.remove_absolute(fichier)


# Dans le sac, sans marchand : Maj + clic droit enlève la protection, puis la remet.
func _tester_maj_clic_droit(hud: CanvasLayer, sac: Inventaire, baton: String, cadenas: Callable) -> void:
	var donnees := root.get_node("Joueur")
	var arme: String = donnees.personnage.equipement.obtenir("arme")
	for protege in [false, true]:
		var annonce := "protéger de la vente" if protege else "ne plus protéger"
		_verifier(_case(hud.grille_objets, baton).tooltip_text.contains("Maj + clic droit : " + annonce), "info-bulle : « %s »" % annonce)
		await _clic(_case(hud.grille_objets, baton).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
		_verifier(sac.est_protege(baton) == protege and cadenas.call(hud.grille_objets) == ([baton] if protege else []),
			"Maj + clic droit dans le sac : %s" % ("protégé, avec le cadenas" if protege else "plus protégé"))
	_verifier(sac.possede(baton) and donnees.personnage.equipement.obtenir("arme") == arme, "et l'objet n'a pas été équipé")
	var lignes := FileAccess.get_file_as_string(root.get_node("Debug")._modules["log"]._chemin_fichier)
	_verifier(lignes.contains("[butin] protégé de la vente : ") and lignes.contains("[butin] plus protégé de la vente : "), "au journal aussi")
	await _clic(_case(hud.grille_objets, "potion_vie").get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_verifier(not sac.est_protege("potion_vie"), "un clic droit seul ne protège rien")
