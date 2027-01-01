extends SceneTree
## =============================================================================
## test_marchands_reputation.gd — La boutique dit ce que la réputation ouvrira
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_marchands_reputation.gd
## Carte d'essai, en 1280 x 720, à la souris. Chez Isaure, Thibault et Gaspard, à la réputation
## 0, 5 puis 9 : ce qui se vend a la couleur de la réputation ; l'onglet « À venir » montre en
## gris ce qui s'ouvrira, chaque ligne avec sa réputation, et rien ne s'y achète ; une phrase dit
## la réputation et comment elle monte, une autre ce qui ne se vendra jamais ; l'onglet
## « Acheter » n'a pas changé ; aucun légendaire ; la ligne au journal.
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
	current_scene = _scene  # comme en jeu : le préchauffage des effets (vrai rendu) y pose ses nœuds
	await _images(20)
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = root.get_node("Joueur")
	_boutique = _scene.get_node("Boutique")
	_joueur.personnage.definir_niveau(NIVEAU)
	_joueur.inventaire.gagner_pieces(1000000)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_verifier(_boutique.has_method("_annoncer_la_suite") and _boutique.onglets.get_tab_count() == 3 and _boutique.onglets.get_tab_title(0) == "Acheter"
		and _boutique.onglets.get_tab_title(1) == "Vendre", "la boutique de la carte d'essai : Acheter, Vendre, et un troisième onglet")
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


# Les lignes de l'onglet « À venir » (true) ou de l'onglet « Acheter » (false).
func _lignes(a_venir: bool) -> Array:
	return Array(_boutique.a_venir.boutons if a_venir else _boutique.rayon.boutons)


func _onglet(rang: int) -> void:
	_boutique.onglets.current_tab = rang
	await _images(4)


# {"rare": 9} : les couleurs de l'équipement de ces lignes.
func _couleurs(lignes: Array) -> Dictionary:
	var couleurs := {}
	for ligne: Button in lignes:
		var cle: String = ligne.get_meta("cle")
		if Butin.a_un_niveau(cle):
			var rarete: String = Butin.objet_possede(cle)["rarete"]
			couleurs[rarete] = int(couleurs.get(rarete, 0)) + 1
	return couleurs


func _ligne_de(lignes: Array, id: String, rarete := "") -> Button:
	for ligne: Button in lignes:
		var objet := Butin.objet_possede(ligne.get_meta("cle"))
		if objet["id"] == id and (rarete == "" or objet["rarete"] == rarete):
			return ligne
	return null


# Plusieurs couleurs par pièce : la liste peut dépasser la fenêtre. Alors sa barre se voit, et la
# dernière ligne s'atteint en défilant.
func _tout_s_atteint(barre: VScrollBar, ou: String) -> void:
	var lignes := _lignes(false)
	var derniere: Button = lignes[-1]
	for ligne: Button in lignes:
		if ligne.global_position.y > derniere.global_position.y:
			derniere = ligne
	_boutique.rayon.ensure_control_visible(derniere)
	await _images(3)
	var cadre: Rect2 = _boutique.rayon.get_global_rect().grow(1.0)
	print("        %s : %d lignes, la liste fait %.1f fois la hauteur de la fenêtre" % [ou, lignes.size(), barre.max_value / maxf(barre.page, 1.0)])
	_verifier((barre.max_value <= barre.page or barre.visible) and cadre.encloses(derniere.get_global_rect()),
		"%s : tout se voit, en défilant s'il le faut (la barre se voit, la dernière ligne s'atteint)" % ou)
	_boutique.rayon.scroll_vertical = 0
	await _images(2)


func _cliquer(bouton: Button) -> void:
	(_boutique.a_venir if _boutique.a_venir.is_ancestor_of(bouton) else _boutique.rayon).ensure_control_visible(bouton)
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
	# L'image est prise dans les premières secondes de la partie : le titre de la première quête
	# passerait par-dessus la boutique. Il n'est caché que pour l'image.
	var titre_de_quete := root.find_child("EcranHistoire", true, false)
	if titre_de_quete != null:
		titre_de_quete.visible = false
	await _images(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_images_dans, nom])


# Les deux phrases de l'onglet « À venir » tiennent dans la fenêtre, qui n'a pas grandi.
func _tient_dans_la_fenetre(qui: String) -> void:
	var cadre: Rect2 = _boutique.panneau.get_global_rect()
	var tiennent := true
	for phrase: Label in [_boutique.suite, _boutique.jamais]:
		var largeur := phrase.get_theme_font("font").get_string_size(phrase.text, HORIZONTAL_ALIGNMENT_LEFT, -1, phrase.get_theme_font_size("font_size")).x
		tiennent = tiennent and cadre.encloses(phrase.get_global_rect()) and largeur <= cadre.size.x - 32.0
	_verifier(is_equal_approx(cadre.size.y, _boutique.TAILLE.y) and is_equal_approx(cadre.size.x, _boutique.TAILLE.x) and tiennent,
		"%s : les deux phrases tiennent, la fenêtre n'a pas grandi (%d x %d)" % [qui, cadre.size.x, cadre.size.y])


# --- Les essais ---------------------------------------------------------------

func _au_depart() -> void:
	print("\n-- Réputation 0 --")
	_reputation(0)
	await _ouvrir(ISAURE)
	var vendues := _lignes(false)
	_verifier(_boutique.onglets.current_tab == 0 and _couleurs(vendues).keys() == ["peu_commun"] and vendues.all(func(b: Button) -> bool: return b.has_node("Prix")),
		"Isaure s'ouvre sur « Acheter » et vend du vert, chaque ligne avec son prix %s" % _couleurs(vendues))
	var barre: VScrollBar = _boutique.rayon.get_v_scroll_bar()
	_verifier(barre.max_value <= barre.page, "« Acheter » se voit toujours sans défiler")
	_verifier(_boutique.onglets.get_tab_title(2) == "À venir : réputation 5" and not _boutique.onglets.is_tab_hidden(2),
		"le troisième onglet dit la prochaine ouverture : « %s »" % _boutique.onglets.get_tab_title(2))
	await _onglet(2)
	var grises := _lignes(true)
	_verifier(grises.size() == vendues.size() and _couleurs(grises).keys() == ["rare"]
		and grises.all(func(b: Button) -> bool: return b.disabled and b.get_meta("a_venir") == 5 and b.get_node("AVenir").text == "à la réputation 5" and not b.has_node("Prix")),
		"il montre en gris la même chose en bleu, « à la réputation 5 », sans prix (%d lignes pour %d en vente)" % [grises.size(), vendues.size()])
	var epee_bleue := _ligne_de(grises, "epee")
	_verifier(epee_bleue != null and "Pas encore en vente : à la réputation 5 (Habitant)." in epee_bleue.tooltip_text and "Dégâts" in epee_bleue.tooltip_text,
		"la bulle de l'épée bleue dit ce qu'elle vaut et pourquoi elle ne s'achète pas : « %s »" % (epee_bleue.tooltip_text.replace("\n", " / ") if epee_bleue != null else ""))
	_verifier(_boutique.suite.text == "Ta réputation : Étranger (0 / 10). Elle monte en finissant des quêtes. Ces articles ne s'achètent pas encore : chaque ligne dit la réputation qui l'ouvrira.",
		"la phrase du haut : « %s »" % _boutique.suite.text)
	_verifier(_boutique.jamais.text.begins_with("Le légendaire ne se vend pas : il se gagne.") and "Arme" in _boutique.jamais.text
		and _boutique.jamais.text.ends_with("l'épique non plus, il se gagne sur les boss et dans les quêtes."), "la phrase du bas : « %s »" % _boutique.jamais.text)
	_tient_dans_la_fenetre("Isaure, 0")
	var notees := Array(_journal).filter(func(l: String) -> bool: return l.contains("[marchand] chez %s, réputation 0, à venir : " % ISAURE))
	_verifier(notees.size() == 1 and notees[0].contains("epee:rare:%d:force à 5" % NIVEAU), "une ligne au journal : %s" % (notees[0].left(140) if not notees.is_empty() else "rien"))
	var bourse: int = _joueur.inventaire.pieces
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire().duplicate()
	if epee_bleue != null:
		await _cliquer(epee_bleue)
	_verifier(_joueur.inventaire.pieces == bourse and _joueur.inventaire.vers_dictionnaire() == sac, "un clic sur une ligne grise n'achète rien")
	await _photo("isaure_a_venir_reputation_0")
	await _onglet(0)
	var epee := _ligne_de(_lignes(false), "epee")
	var verte: String = epee.get_meta("cle") if epee != null else ""
	if epee != null:
		await _cliquer(epee)
	_verifier(verte != "" and _joueur.inventaire.pieces < bourse and _joueur.inventaire.possede(verte), "un clic sur l'épée verte l'achète (%s)" % verte)
	await _photo("isaure_acheter_reputation_0")
	await _ouvrir(GASPARD)
	_verifier(_boutique.onglets.current_tab == 0 and _boutique.onglets.get_tab_title(2) == "À venir : réputation 2", "Gaspard : « %s »" % _boutique.onglets.get_tab_title(2))
	await _onglet(2)
	var outils := _lignes(true)
	_verifier(outils.size() == 8 and outils.all(func(b: Button) -> bool: return b.disabled)
		and outils.filter(func(b: Button) -> bool: return str(b.get_meta("cle")).ends_with(":cuivre") and b.get_meta("a_venir") == 2).size() == 2
		and outils.filter(func(b: Button) -> bool: return str(b.get_meta("cle")).ends_with(":cristal") and b.get_meta("a_venir") == 10).size() == 2,
		"il montre en gris ses outils, du cuivre à 2 au cristal à 10 (%d lignes)" % outils.size())
	_verifier(_boutique.jamais.text == "", "rien à dire du légendaire chez qui ne vend pas d'équipement : « %s »" % _boutique.jamais.text)
	_tient_dans_la_fenetre("Gaspard, 0")
	await _photo("gaspard_a_venir_reputation_0")


func _a_cinq() -> void:
	print("\n-- Réputation 5 --")
	_reputation(5)
	await _ouvrir(ISAURE)
	var chez_isaure := _couleurs(_lignes(false))
	_verifier(chez_isaure.size() == 2 and chez_isaure.get("rare", 0) > 0 and chez_isaure.get("peu_commun", 0) == chez_isaure["rare"]
		and _lignes(true).is_empty() and _boutique.onglets.get_tab_title(2) == "À venir",
		"Isaure vend du bleu, le vert reste en vente, plus rien à venir %s" % chez_isaure)
	await _onglet(2)
	_verifier(_boutique.suite.text.begins_with("Ta réputation : Habitant (5 / 10).") and _boutique.suite.text.ends_with("Rien de plus à venir ici : tout ce que vend %s est en vente." % _boutique.titre.text)
		and "l'épique non plus" in _boutique.jamais.text, "l'onglet dit pourquoi il est vide : « %s » / « %s »" % [_boutique.suite.text, _boutique.jamais.text])
	_tient_dans_la_fenetre("Isaure, 5")
	await _ouvrir(THIBAULT)
	var barre: VScrollBar = _boutique.rayon.get_v_scroll_bar()
	var chez_thibault := _couleurs(_lignes(false))
	_verifier(chez_thibault.size() == 2 and chez_thibault.get("rare", 0) > 0 and chez_thibault.get("peu_commun", 0) == chez_thibault["rare"],
		"Thibault vend du bleu, le vert reste en vente %s" % chez_thibault)
	await _tout_s_atteint(barre, "Thibault, 5")
	await _onglet(2)
	var grises := _lignes(true)
	_verifier(_couleurs(grises).keys() == ["epique"] and grises.all(func(b: Button) -> bool: return b.get_meta("a_venir") == 9)
		and _boutique.onglets.get_tab_title(2) == "À venir : réputation 9", "il montre du violet, à la réputation 9 (%d lignes)" % grises.size())
	_verifier(_ligne_de(grises, "bottes") != null and _ligne_de(grises, "cuirasse") == null and _ligne_de(grises, "cape") == null,
		"des bottes violettes à venir, mais ni cuirasse ni cape : celles-là se gagnent")
	_verifier("Torse" in _boutique.jamais.text and "Cape" in _boutique.jamais.text and not "Pieds" in _boutique.jamais.text, "et la phrase du bas le dit : « %s »" % _boutique.jamais.text)
	_tient_dans_la_fenetre("Thibault, 5")
	await _photo("thibault_a_venir_reputation_5")


func _a_neuf() -> void:
	print("\n-- Réputation 9 --")
	_reputation(9)
	await _ouvrir(THIBAULT)
	var vendues := _lignes(false)
	var couleurs := _couleurs(vendues)
	_verifier(couleurs.has("epique") and couleurs.has("rare") and couleurs.has("peu_commun") and couleurs.size() == 3 and _lignes(true).is_empty(),
		"Thibault vend du violet, le bleu et le vert restent en vente, et plus rien n'est à venir %s" % couleurs)
	var barre: VScrollBar = _boutique.rayon.get_v_scroll_bar()
	await _tout_s_atteint(barre, "Thibault, 9")
	var bottes := _ligne_de(vendues, "bottes", "epique")
	_verifier(bottes != null and _ligne_de(vendues, "bottes", "peu_commun") != null and _ligne_de(vendues, "cuirasse", "rare") != null
		and _ligne_de(vendues, "cuirasse", "epique") == null, "bottes violettes à côté des vertes, cuirasse bleue au plus")
	var violettes: String = bottes.get_meta("cle") if bottes != null else ""
	if bottes != null:
		await _cliquer(bottes)
	_verifier(violettes != "" and _joueur.inventaire.possede(violettes), "les bottes violettes s'achètent (%s)" % violettes)
	await _photo("thibault_acheter_reputation_9")
	if _images_dans != "":
		_boutique.fermer()
		return  # les images sont prises : la suite est la même sans rendu
	var legendaires := 0
	var lignes := 0
	for voulue in 11:
		_joueur.quetes.enregistrer_quete(QUETE, 10).fois_rendue = voulue
		for id_pnj: String in [ISAURE, THIBAULT, GASPARD]:
			await _ouvrir(id_pnj)
			for ligne: Button in _lignes(false) + _lignes(true):
				lignes += 1
				legendaires += int(Catalogue.obtenir_objet(ligne.get_meta("cle")).get("rarete", "") == Butin.LEGENDAIRE)
	_verifier(legendaires == 0 and lignes > 300, "de 0 à 10, chez les trois : aucune ligne légendaire, ni en vente ni à venir (%d lignes lues)" % lignes)
	_boutique.fermer()
