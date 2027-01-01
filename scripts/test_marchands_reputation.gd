extends SceneTree
## =============================================================================
## test_marchands_reputation.gd — La boutique dit ce que la réputation ouvrira
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_marchands_reputation.gd
## Carte d'essai, en 1280 x 720, à la souris. Chez Isaure, Thibault et Gaspard, à la réputation
## 0, 5 puis 9 : ce qui se vend a la couleur de la réputation ; ce qui s'ouvrira est une ligne
## grise qui dit à quelle réputation, et qui ne s'achète pas ; une phrase dit la réputation,
## comment elle monte et ce qui ne se vend pas ; aucun légendaire ; la ligne au journal.
## Après « -- --images=DOSSIER », avec un vrai rendu : une image par marchand.
## Code 1 si échec.

const Butin := preload("res://scripts/butin.gd")
const ISAURE := "pnj_marchande_armes"
const THIBAULT := "pnj_marchand_armures"
const GASPARD := "pnj_marchand"
const QUETE := "quete_squelettes"
const NIVEAU := 10

var _nb := 0
var _echecs := 0
var _boutique: CanvasLayer
var _scene: Node
var _joueur: Node
var _journal: PackedStringArray = []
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
	print("=== Les marchands et la réputation ===")
	root.size = Vector2i(1280, 720)
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	await _images(20)
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = root.get_node("Joueur")
	_boutique = _scene.get_node("Boutique")
	_joueur.personnage.definir_niveau(NIVEAU)
	_joueur.inventaire.gagner_pieces(1000000)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_verifier(_boutique.has_method("_annoncer_la_suite"), "la boutique à onglets est celle de la carte d'essai")
	await _au_depart()
	await _a_cinq()
	await _a_neuf()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _reputation(voulue: int) -> void:
	_joueur.quetes.enregistrer_quete(QUETE, 10).fois_rendue = voulue
	_verifier(_joueur.quetes.reputation() == voulue, "réputation %d : %s" % [voulue, _joueur.quetes.texte_reputation()])


func _ouvrir(id_pnj: String) -> void:
	_boutique.fermer()
	var pnj: Node3D = get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == id_pnj)[0]
	pnj.process_mode = Node.PROCESS_MODE_DISABLED
	_scene.get_node("Player").global_position = pnj.global_position + Vector3(-2.5, 0.5, 0.0)
	_journal.clear()
	_boutique.ouvrir(pnj)
	await _images(6)


# Les lignes de l'onglet « Acheter » : celles en vente (false) ou celles à venir (true).
func _lignes(a_venir: bool) -> Array:
	return _boutique.rayon.boutons.filter(func(b: Button) -> bool: return b.has_meta("a_venir") == a_venir)


# {"rare": 9} : les couleurs de l'équipement de ces lignes.
func _couleurs(lignes: Array) -> Dictionary:
	var couleurs := {}
	for ligne: Button in lignes:
		var cle: String = ligne.get_meta("cle")
		if Butin.a_un_niveau(cle):
			var rarete: String = Butin.objet_possede(cle)["rarete"]
			couleurs[rarete] = int(couleurs.get(rarete, 0)) + 1
	return couleurs


func _ligne_de(lignes: Array, id: String) -> Button:
	for ligne: Button in lignes:
		if Butin.objet_possede(ligne.get_meta("cle"))["id"] == id:
			return ligne
	return null


func _cliquer(bouton: Button) -> void:
	_boutique.rayon.ensure_control_visible(bouton)
	await process_frame
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = bouton.get_global_rect().get_center()
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await _images()


func _photo(nom: String) -> void:
	if _images_dans == "":
		return
	while get_first_node_in_group("prechauffage") != null:  # l'écran « Chargement… »
		await process_frame
	await _images(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_images_dans, nom])


# La phrase et la légende tiennent dans la fenêtre, qui n'a pas grandi.
func _tient_dans_la_fenetre(qui: String) -> void:
	var cadre: Rect2 = _boutique.panneau.get_global_rect()
	var phrase: Rect2 = _boutique.suite.get_global_rect()
	var police: Font = _boutique.suite.get_theme_font("font")
	var largeur := police.get_string_size(_boutique.suite.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _boutique.suite.get_theme_font_size("font_size")).x
	_verifier(is_equal_approx(cadre.size.y, _boutique.TAILLE.y) and cadre.encloses(phrase) and largeur <= phrase.size.x,
		"%s : la phrase tient sur sa ligne (%d sur %d px), la fenêtre n'a pas grandi (%d px)" % [qui, largeur, phrase.size.x, cadre.size.y])


# --- Les essais ---------------------------------------------------------------

func _au_depart() -> void:
	print("\n-- Réputation 0 --")
	_reputation(0)
	await _ouvrir(ISAURE)
	var vendues := _lignes(false)
	var grises := _lignes(true)
	_verifier(_couleurs(vendues).keys() == ["peu_commun"], "Isaure vend du vert %s" % _couleurs(vendues))
	_verifier(grises.size() == vendues.size() and _couleurs(grises).keys() == ["rare"]
		and grises.all(func(b: Button) -> bool: return b.disabled and b.get_meta("a_venir") == 5 and b.get_node("AVenir").text == "à la réputation 5"),
		"et montre en gris la même chose en bleu, « à la réputation 5 » (%d lignes pour %d en vente)" % [grises.size(), vendues.size()])
	var epee := _ligne_de(vendues, "epee")
	var epee_bleue := _ligne_de(grises, "epee")
	_verifier(epee != null and epee_bleue != null and epee_bleue.get_parent() == epee.get_parent() and epee_bleue.get_index() > epee.get_index(),
		"l'épée bleue est rangée avec l'épée verte, après elle")
	_verifier(epee_bleue != null and "Pas encore en vente : à la réputation 5 (Habitant)." in epee_bleue.tooltip_text and "Dégâts" in epee_bleue.tooltip_text,
		"sa bulle dit ce qu'elle vaut et pourquoi elle ne s'achète pas : « %s »" % (epee_bleue.tooltip_text.replace("\n", " / ") if epee_bleue != null else ""))
	var phrase: String = _boutique.suite.text
	_verifier(_boutique.suite.visible and phrase.begins_with("Ta réputation : Étranger (0 / 10). Elle monte en finissant des quêtes.")
		and "Lignes grises : en vente à la réputation 5 (Habitant)." in phrase, "la phrase : « %s »" % phrase)
	_tient_dans_la_fenetre("Isaure, 0")
	var notees := Array(_journal).filter(func(l: String) -> bool: return l.contains("[marchand] chez %s, réputation 0, à venir : " % ISAURE))
	_verifier(notees.size() == 1 and notees[0].contains("epee:rare:%d:force à 5" % NIVEAU), "une ligne au journal : %s" % (notees[0].left(140) if not notees.is_empty() else "rien"))
	var bourse: int = _joueur.inventaire.pieces
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire().duplicate()
	if epee_bleue != null:
		await _cliquer(epee_bleue)
	_verifier(_joueur.inventaire.pieces == bourse and _joueur.inventaire.vers_dictionnaire() == sac, "un clic sur la ligne grise n'achète rien")
	if epee != null:
		await _cliquer(epee)
	_verifier(_joueur.inventaire.pieces < bourse and _joueur.inventaire.possede(epee.get_meta("cle")) and _lignes(true).size() == grises.size(),
		"un clic sur l'épée verte l'achète, les lignes grises restent")
	await _photo("isaure_reputation_0")
	await _ouvrir(GASPARD)
	var outils := _lignes(true)
	_verifier(outils.size() == 2 and outils.all(func(b: Button) -> bool: return str(b.get_meta("cle")).ends_with(":cuivre") and b.get_meta("a_venir") == 2),
		"Gaspard montre en gris la pioche et la hache de cuivre, à la réputation 2 (%d lignes)" % outils.size())
	_verifier("réputation 2 (Passant)" in _boutique.suite.text and not "légendaire" in _boutique.suite.text, "sa phrase : « %s »" % _boutique.suite.text)
	_tient_dans_la_fenetre("Gaspard, 0")
	await _photo("gaspard_reputation_0")


func _a_cinq() -> void:
	print("\n-- Réputation 5 --")
	_reputation(5)
	await _ouvrir(ISAURE)
	_verifier(_couleurs(_lignes(false)).keys() == ["rare"] and _lignes(true).is_empty(), "Isaure vend du bleu, plus rien de gris %s" % _couleurs(_lignes(false)))
	_verifier("Le légendaire ne se vend pas : il se gagne." in _boutique.suite.text and not "Lignes grises" in _boutique.suite.text,
		"sa phrase : « %s »" % _boutique.suite.text)
	await _ouvrir(THIBAULT)
	var grises := _lignes(true)
	_verifier(_couleurs(_lignes(false)).keys() == ["rare"] and _couleurs(grises).keys() == ["epique"]
		and grises.all(func(b: Button) -> bool: return b.get_meta("a_venir") == 9), "Thibault vend du bleu et montre du violet, à la réputation 9 (%d lignes)" % grises.size())
	_verifier(_ligne_de(grises, "bottes") != null and _ligne_de(grises, "cuirasse") == null and _ligne_de(grises, "cape") == null,
		"des bottes violettes à venir, mais ni cuirasse ni cape : celles-là se gagnent")
	_verifier("réputation 9 (Champion)" in _boutique.suite.text, "sa phrase : « %s »" % _boutique.suite.text)
	_tient_dans_la_fenetre("Thibault, 5")
	await _photo("thibault_reputation_5")


func _a_neuf() -> void:
	print("\n-- Réputation 9 --")
	_reputation(9)
	await _ouvrir(THIBAULT)
	var vendues := _lignes(false)
	var couleurs := _couleurs(vendues)
	_verifier(couleurs.has("epique") and couleurs.has("rare") and couleurs.size() == 2 and _lignes(true).is_empty(),
		"Thibault vend du violet, du bleu là où cela se gagne, et plus rien de gris %s" % couleurs)
	var bottes := _ligne_de(vendues, "bottes")
	var cuirasse := _ligne_de(vendues, "cuirasse")
	_verifier(bottes != null and cuirasse != null and Butin.objet_possede(bottes.get_meta("cle"))["rarete"] == "epique"
		and Butin.objet_possede(cuirasse.get_meta("cle"))["rarete"] == "rare", "bottes violettes, cuirasse bleue")
	var phrase: String = _boutique.suite.text
	_verifier("Le légendaire ne se vend pas : il se gagne." in phrase and "Torse" in phrase and "épique se gagne aussi, sur les boss et dans les quêtes." in phrase,
		"sa phrase dit ce qui ne se vend pas : « %s »" % phrase)
	_tient_dans_la_fenetre("Thibault, 9")
	if bottes != null:
		await _cliquer(bottes)
		_verifier(_joueur.inventaire.possede(bottes.get_meta("cle")), "les bottes violettes s'achètent")
	await _photo("thibault_reputation_9")
	var legendaires := 0
	for voulue in 11:
		_joueur.quetes.enregistrer_quete(QUETE, 10).fois_rendue = voulue
		for id_pnj: String in [ISAURE, THIBAULT, GASPARD]:
			await _ouvrir(id_pnj)
			legendaires += _boutique.rayon.boutons.filter(func(b: Button) -> bool:
				return Catalogue.obtenir_objet(b.get_meta("cle")).get("rarete", "") == Butin.LEGENDAIRE).size()
	_verifier(legendaires == 0, "de 0 à 10, chez les trois : aucune ligne légendaire, ni en vente ni à venir")
	_boutique.fermer()
