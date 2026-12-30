extends SceneTree
## =============================================================================
## test_boutique_onglets.gd — Acheter et vendre, dans la même fenêtre que Maëlle
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boutique_onglets.gd
## Carte d'essai, en 1280 x 720, à la souris.
## Après « -- --images=DOSSIER », avec un vrai rendu : une image par onglet.

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Liste := preload("res://scripts/liste_par_emplacement.gd")
const TestThemes := preload("res://scripts/test_themes_interface.gd")
const NIVEAU := 60

var _nb := 0
var _echecs := 0
var _boutique: CanvasLayer
var _joueur: Node
var _sac: Inventaire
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


func _images(n := 3) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== Boutique à onglets ===")
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	await _images(20)
	for nom in ["Ennemis", "BulleEnnemis"]:
		scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = root.get_node("Joueur")
	_sac = _joueur.inventaire
	_boutique = scene.get_node("Boutique")
	var pnj: Node3D = scene.get_node("Pnjs/Gaspard")
	pnj.process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("Player").global_position = pnj.global_position + Vector3(-2.5, 0.5, 0.0)
	_joueur.personnage.definir_niveau(NIVEAU)
	_joueur.quetes.enregistrer_quete("quete_squelettes", 10).fois_rendue = 15
	var equipement: Equipement = _joueur.personnage.equipement
	for place in equipement.vers_dictionnaire():
		equipement.retirer_objet(place)
	equipement.equiper_objet("casque", "casque:rare:40")
	# Comme en jeu, une tendance : sans elle, la même épée en vente serait vraiment meilleure.
	equipement.equiper_objet("arme", "epee:legendaire:60:force")
	equipement.equiper_objet("anneau_1", "anneau_vie:legendaire:60:force")
	_sac.charger_dictionnaire({"epee:rare:20": 1, "casque:epique:35": 1, "potion_vie": 7, "buche": 12, "hache_bucheron": 1})
	# Gaspard vend tout : la fenêtre la plus remplie (sinon, voir test_trois_marchands.gd).
	Catalogue.forcer_systeme("trois_marchands", false)
	# Un objet en vente sur quatre a une tendance au hasard : ici, tous ont celle de l'arme.
	Catalogue.reglages_caracteristiques()["tendance_selon_l_arme"] = 1.0
	_boutique.ouvrir(pnj)
	# De quoi acheter la moitié du stock.
	var prix: Array = _joueur.marchand.stock.keys().map(Marchand.prix_achat)
	prix.sort()
	_sac.pieces = 0
	_sac.gagner_pieces(prix[prix.size() / 2])
	print("        en stock de %s à %s, bourse : %s" % [Butin.texte_monnaie(prix[0]), Butin.texte_monnaie(prix[-1]), Butin.texte_monnaie(_sac.pieces)])
	await _images(5)
	_tester_acheter()
	await _tester_achat()
	await _tester_vendre()
	await _tester_rien_de_trop(scene)
	_boutique.fermer()
	await _images()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _bouton(id: String) -> Button:
	return _boutique.rayon.boutons.filter(func(b: Button) -> bool:
		return Butin.objet_possede(b.get_meta("cle"))["id"] == id)[0]


# Pixels qui restent entre le texte et le prix.
func _reste(bouton: Button) -> float:
	var texte := bouton.get_theme_font("font").get_string_size(bouton.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		bouton.get_theme_font_size("font_size")).x
	var prix: Control = bouton.get_node_or_null("Prix")
	return bouton.size.x - texte - bouton.get_theme_stylebox("normal").get_minimum_size().x \
		- bouton.get_theme_constant("h_separation") - bouton.get_theme_constant("icon_max_width") \
		- (0.0 if prix == null else prix.get_combined_minimum_size().x + 6.0)


func _tester_acheter() -> void:
	print("\n-- Acheter --")
	var rayon: Control = _boutique.rayon
	var ecran := root.get_visible_rect()
	print("        fenêtre : ", _boutique.panneau.get_global_rect(), ", liste : ", rayon.size, " pour ",
		rayon.get_child(0).get_combined_minimum_size())
	_verifier(_boutique.onglets.current_tab == _boutique.ACHETER and rayon.is_visible_in_tree(), "la boutique s'ouvre sur « Acheter »")
	_verifier(ecran.encloses(_boutique.panneau.get_global_rect()), "la fenêtre tient en 1280 x 720")
	var choix: Object = _boutique.get_node("../Dialogue").choix
	_verifier(choix is Liste and rayon is Liste and rayon.get_script() != choix.get_script(), "la même base que la fenêtre de Maëlle")
	_verifier(TestThemes.couleur_de(_boutique.panneau.get_theme_stylebox("panel")).a > 0.99, "le fond cache ce qu'il y a derrière")
	_verifier(_boutique.rayon.boutons.size() == _joueur.marchand.stock.size(), "tout le stock est là (%d)" % _boutique.rayon.boutons.size())
	var juste: Button = _boutique.rayon.boutons.reduce(func(a: Button, b: Button) -> Button: return b if _reste(b) < _reste(a) else a)
	_verifier(_reste(juste) >= 0.0, "aucun texte coupé (le plus juste, %d pixels de reste : « %s »)" % [_reste(juste), juste.text])
	_verifier(rayon.get_child(0).size.x <= rayon.size.x, "rien ne dépasse à droite")

	var rubriques := {}
	for entete in rayon.find_children("*", "HBoxContainer", true, false):
		if entete.has_meta("sorte"):
			rubriques[entete.get_meta("sorte")] = entete
	_verifier(rubriques[""].get_child(0).text == "Potions et divers"
		and _bouton("potion_vie").get_parent() == rubriques[""].get_parent()
		and _bouton("potion_vie").get_index() > rubriques[""].get_index(), "les potions ont leur rubrique")
	_verifier(rubriques["casque"].get_child(1).get_child(0).text.begins_with("porté : Casque, niveau 40"),
		"la pièce portée est en face : « %s »" % rubriques["casque"].get_child(1).get_child(0).text)
	_verifier(_boutique.niveau.text == "équipement de niveau 60" and not _bouton("casque").text.contains("niveau"),
		"le niveau est dit une fois, en haut")

	_verifier(_boutique.rayon.boutons.all(func(b: Button) -> bool:
		return b.get_meta("trop_cher", false) == (Marchand.prix_achat(b.get_meta("cle")) > _sac.pieces)),
		"trop cher : c'est marqué sur la ligne")
	var chers: Array = _boutique.rayon.boutons.filter(func(b: Button) -> bool: return b.get_meta("trop_cher"))
	_verifier(chers.size() > 0 and chers.size() < _boutique.rayon.boutons.size() and chers.all(func(b: Button) -> bool:
		return b.get_node("Prix").modulate == _boutique.rayon.TROP_CHER and b.tooltip_text.contains("il manque")),
		"trop cher : en rouge, et ce qui manque dans la bulle (%d lignes)" % chers.size())
	_verifier(_bouton("casque").has_meta("mieux") and _bouton("ecu").has_meta("mieux"), "mieux que ce qu'il porte, ou rien de porté : marqué")
	_verifier(not _bouton("epee").has_meta("mieux") and not _bouton("potion_vie").has_meta("mieux"), "la même épée, une potion : pas marquées")
	_verifier(_bouton("anneau_vie").has_meta("mieux"), "le deuxième anneau est libre : marqué")
	var autre: Dictionary = _joueur.comparer("anneau_vie:legendaire:60:critique")["ecarts"]
	_verifier(Caracteristiques.avis(autre) == "autre" and autre["vie"] > 0.0 and autre["arme"] > -0.02,
		"d'une autre tendance : plus de vie, une épée un peu moins forte, pas marqué %s" % autre)


func _tester_achat() -> void:
	var potion := _bouton("potion_vie")
	var avant := [_sac.compter("potion_vie"), _sac.pieces, _joueur.marchand.stock["potion_vie"]]
	await _photo("acheter")
	await _cliquer(potion)
	_verifier(_sac.compter("potion_vie") == avant[0] + 1 and _sac.pieces == avant[1] - Marchand.prix_achat("potion_vie")
		and _joueur.marchand.stock["potion_vie"] == avant[2] - 1, "un clic achète : « %s »" % _boutique.message.text)
	_joueur.marchand.stock["potion_vie"] = 1
	_sac.gagner_pieces(1)
	await _images()
	var ou := _bouton("potion_vie").get_global_rect().get_center()
	await _cliquer(_bouton("potion_vie"))
	await _cliquer(_bouton("potion_vie"))
	_verifier(_joueur.marchand.stock["potion_vie"] == 0 and _bouton("potion_vie").disabled
		and _bouton("potion_vie").get_global_rect().has_point(ou), "épuisé : la ligne garde sa place, le clic suivant n'achète rien")
	var cher: Button = _boutique.rayon.boutons.filter(func(b: Button) -> bool: return b.get_meta("trop_cher", false))[0]
	var cle: String = cher.get_meta("cle")
	await _cliquer(cher)
	_verifier(_sac.compter(cle) == 0 and _boutique.message.text == "Pas assez de pièces.", "trop cher : « %s »" % _boutique.message.text)


func _tester_vendre() -> void:
	print("\n-- Vendre --")
	var onglets: TabContainer = _boutique.onglets
	var barre := onglets.get_tab_bar()
	var rect := barre.get_tab_rect(_boutique.VENDRE)
	await _cliquer_a(barre.get_global_transform() * rect.get_center(), MOUSE_BUTTON_LEFT)
	_verifier(onglets.current_tab == _boutique.VENDRE and _boutique.grille_sac.is_visible_in_tree()
		and not _boutique.rayon.is_visible_in_tree(), "un clic sur l'onglet : le sac")
	_verifier(_boutique.bourse.is_visible_in_tree() and root.get_visible_rect().encloses(_boutique.panneau.get_global_rect()),
		"les pièces se voient toujours, la fenêtre tient dans l'écran")
	_verifier(_boutique.grille_sac.get_child_count() == 32, "les 32 cases du sac")
	for cle in ["epee:rare:20", "buche"]:
		_joueur.marchand.vendre(cle, _sac)
	_sac.gagner_pieces(1)
	await _images()
	var rachats: Array = _boutique.liste_rachat.get_children()
	_verifier(rachats.size() == 2 and rachats.all(func(b: Button) -> bool: return b.is_visible_in_tree() and _reste(b) >= 0.0),
		"à côté, les deux ventes à racheter : %s" % [rachats.map(func(b: Button) -> String: return b.text)])
	await _photo("vendre")
	var pieces := _sac.pieces
	await _cliquer(rachats[1])
	_verifier(_sac.possede("epee:rare:20") and _sac.pieces == pieces - Marchand.prix_rachat("epee:rare:20"),
		"racheté au prix de vente : « %s »" % _boutique.message.text)


# Recréer tous les boutons figeait le jeu presque une demi-seconde à chaque vente.
func _tester_rien_de_trop(scene: Node) -> void:
	print("\n-- Seules les lignes qui changent sont refaites --")
	var rayon: Control = _boutique.rayon
	var sac: GridContainer = _boutique.grille_sac
	var rachats: Container = _boutique.liste_rachat
	# Ce qui n'était pas là avant, dans [boutons à acheter, cases du sac, rachats].
	var tous := func() -> Array: return [rayon.boutons.duplicate(), sac.get_children(), rachats.get_children()]
	var nouveaux := func(avant: Array) -> Array:
		var apres: Array = tous.call()
		return range(3).map(func(i: int) -> int:
			return apres[i].filter(func(n: Node) -> bool: return not n in avant[i]).size())
	var avant: Array = tous.call()
	_boutique._vendre("casque:epique:35")
	await _images()
	var faits: Array = nouveaux.call(avant)
	_verifier(faits == [0, 1, 1] and rachats.get_child(0).text.begins_with("Casque") and rachats.get_child(1) == avant[2][0],
		"une vente : une case vidée, une ligne à racheter, rien d'autre : %s" % [faits])
	avant = tous.call()
	_boutique._reprendre("casque:epique:35", 0)
	await _images()
	faits = nouveaux.call(avant)
	_verifier(faits == [0, 1, 0] and rachats.get_children() == avant[2].slice(1), "un rachat : une case : %s" % [faits])
	_joueur.marchand.stock["potion_mana"] = 3
	_boutique._rafraichir()
	avant = tous.call()
	_sac.gagner_pieces(Marchand.prix_achat("potion_mana"))
	_boutique._acheter("potion_mana")
	await _images()
	faits = nouveaux.call(avant)
	_verifier(faits == [1, 1, 0] and _bouton("potion_mana").text.contains("×2"), "un achat : sa ligne et une case : %s" % [faits])

	var en_rouge := func(b: Button) -> bool:
		return b.get_meta("trop_cher") and b.get_node("Prix").modulate == rayon.TROP_CHER and b.tooltip_text.contains("il manque")
	var en_vente := func() -> Array: return rayon.boutons.filter(func(b: Button) -> bool: return not b.disabled)
	_sac.pieces = 0
	_sac.change.emit()
	await _images()
	_verifier(en_vente.call().all(en_rouge), "bourse vide : tout passe en rouge")
	avant = tous.call()
	_sac.gagner_pieces(1000000)
	await _images()
	var en_blanc := func(b: Button) -> bool:
		return b.get_node("Prix").modulate == Color.WHITE and not b.tooltip_text.contains("il manque")
	_verifier(nouveaux.call(avant) == [0, 0, 0] and en_vente.call().all(en_blanc),
		"bourse pleine : plus rien en rouge, avec les mêmes lignes")
	_boutique.onglets.current_tab = _boutique.ACHETER
	_boutique.onglets.current_tab = _boutique.VENDRE
	await _images()
	_verifier(nouveaux.call(avant)[0] == 0 and nouveaux.call(avant)[2] == 0, "changer d'onglet ne refait pas les lignes")

	_boutique.fermer()
	var coffre: CanvasLayer = scene.get_node("Essais/CoffrePersonnel").fenetre
	var dedans: Inventaire = root.get_node("Sauvegarde").coffre
	# Loin du coffre, il se refermerait aussitôt.
	scene.get_node("Essais/CoffrePersonnel").global_position = scene.get_node("Player").global_position + Vector3(0.0, 0.0, 1.5)
	coffre.ouvrir()
	await _images()
	var cases := func() -> Array: return coffre.grille_sac.get_children() + coffre.grille_coffre.get_children()
	var place: int = range(32).filter(func(i: int) -> bool: return coffre.grille_sac.get_child(i).cle == "buche")[0]
	var montrees: Array = cases.call()
	coffre._envoyer(place, _sac, dedans)
	await _images()
	var refaites: int = cases.call().filter(func(c: Node) -> bool: return not c in montrees).size()
	_verifier(coffre.est_ouverte() and refaites == 2 and not _sac.possede("buche") and coffre.grille_coffre.get_child(0).cle == "buche",
		"du sac au coffre : deux cases refaites sur %d (%d)" % [montrees.size(), refaites])
	coffre.fermer()


func _photo(nom: String) -> void:
	if _images_dans == "":
		return
	while get_first_node_in_group("prechauffage") != null:  # l'écran « Chargement… »
		await process_frame
	await _images(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_images_dans, nom])


func _cliquer(bouton: Button) -> void:
	if _boutique.rayon.is_ancestor_of(bouton):
		_boutique.rayon.ensure_control_visible(bouton)  # le joueur ferait défiler
		await process_frame
	await _cliquer_a(bouton.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _cliquer_a(ou: Vector2, bouton: MouseButton) -> void:
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await _images()
