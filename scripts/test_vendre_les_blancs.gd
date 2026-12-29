extends SceneTree
## =============================================================================
## test_vendre_les_blancs.gd — Le bouton de Gaspard qui vend tous les objets blancs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vendre_les_blancs.gd
## Après « -- --images=DOSSIER », avec un vrai rendu : la fenêtre de Gaspard.

const Cartes := preload("res://scripts/cartes.gd")
const SYSTEME := "vendre_les_blancs"
const VIDE := {"arme": "", "bouclier": "", "casque": "", "torse": ""}
const SEPT := {"epee": 2, "hache": 1, "arc": 1, "casque": 1, "couronne_elfe": 1, "livre_magicien": 1}
const RIEN := "Aucun objet blanc à vendre"
const ECART := 12.0  # pixels, entre la dernière case du sac et le bouton


class Oreille extends Logger:
	var lignes: PackedStringArray = []

	func _log_message(message: String, _erreur: bool) -> void:
		if message.begins_with("[partie]"):
			lignes.append(message.strip_edges())


var _echecs := 0
var _oreille := Oreille.new()
var _notes: Array = []  # ce que reçoit le fichier de partie
var _joueur: Node
var _boutique: CanvasLayer
var _images_dans := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			_images_dans = argument.trim_prefix("--images=")
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
		await process_frame


func _aller(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_boutique = current_scene.get_node("Boutique")


# Le héros porte [param tenue], son sac contient [param sac], et Gaspard ouvre.
func _chez_gaspard(tenue: Dictionary, sac: Dictionary) -> void:
	_boutique.fermer()
	_joueur.personnage.equipement.charger_dictionnaire(VIDE.merged(tenue, true))
	_joueur.inventaire.charger_dictionnaire(sac)
	_joueur.inventaire.pieces = 0
	_joueur.marchand.rachats = []
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.global_position = gaspard.global_position + Vector3(1.5, 0.2, 0.0)
	corps.velocity = Vector3.ZERO
	_boutique.ouvrir(gaspard)
	await _images(3)
	_oreille.lignes.clear()
	_notes.clear()


# Celui qui se voit, cherché par son texte : null s'il n'y en a pas.
func _bouton() -> Button:
	for bouton: Button in _boutique.panneau.find_children("*", "Button", true, false):
		if bouton.is_visible_in_tree() and bouton.text.contains("blanc"):
			return bouton
	return null


func _dit() -> String:
	return "aucun bouton" if _bouton() == null else _bouton().text


func _eteint() -> bool:
	return _bouton() != null and _bouton().disabled


func _sac() -> Dictionary:
	return _joueur.inventaire.vers_dictionnaire()


func _pieces() -> int:
	return _joueur.inventaire.pieces


func _cliquer(ou: Vector2, bouton := MOUSE_BUTTON_LEFT, double := false) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)
	await _images(1)
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.pressed = enfonce
		clic.double_click = double and enfonce
		root.push_input(clic, true)
		await process_frame
	await _images(2)


func _vendre_les_blancs() -> void:
	if _bouton() != null:
		await _cliquer(_bouton().get_global_rect().get_center())


# [param dit] : le bouton avant le clic. [param reste] : le sac après. [param gagne] : en cuivre.
func _cas(texte: String, tenue: Dictionary, sac: Dictionary, dit: String, reste: Dictionary, gagne: int) -> void:
	await _chez_gaspard(tenue, sac)
	var avant := _dit()
	var eteint := _eteint()
	await _vendre_les_blancs()
	_verifier(avant == dit and eteint == (dit == RIEN) and _sac() == reste and _pieces() == gagne
		and _joueur.personnage.equipement.vers_dictionnaire() == VIDE.merged(tenue, true),
		"%s : « %s », sac %s, %d cuivre" % [texte, avant, _sac(), _pieces()])


func _lancer() -> void:
	print("=== Vendre les objets blancs ===")
	OS.add_logger(_oreille)
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[marchand]"):
			_notes.append(ligne))
	root.size = Vector2i(1280, 720)

	print("\n-- Les deux autres cartes ne changent pas --")
	for carte: String in ["jeu", "essai"]:
		await _aller(carte)
		await _chez_gaspard({}, {"epee": 2, "hache": 1})
		_verifier(_boutique.est_ouvert() and _bouton() == null, "%s : pas de bouton, « %s »" % [carte, _dit()])

	await _aller("jeanzantest")
	await _ce_qui_part()
	await _ce_qui_reste()
	await _la_dague_de_l_elfe()
	await _comme_une_par_une()
	await _la_souris()
	await _sa_place()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ce_qui_part() -> void:
	print("\n-- Ce qui part --")
	await _cas("sept objets blancs", {}, SEPT, "Vendre 7 objets blancs, 12 argent 40 cuivre", {}, 1240)
	await _cas("un seul", {}, {"hache": 1}, "Vendre 1 objet blanc, 1 argent 80 cuivre", {}, 180)
	await _cas("sac vide", {}, {}, RIEN, {}, 0)
	await _cas("un sac plein de tenues", {}, {"cuirasse": 24}, "Vendre 24 objets blancs, 2 or 30 argent 40 cuivre", {}, 23040)
	_verifier(_joueur.marchand.rachats.size() == 24, "tout se rachète, même au-delà de douze (%d)" % _joueur.marchand.rachats.size())

	await _chez_gaspard({}, {"hache": 1})
	_joueur.inventaire.ajouter("epee")
	await _images(2)
	_verifier(_dit() == "Vendre 2 objets blancs, 3 argent 40 cuivre", "un objet de plus, fenêtre ouverte : « %s »" % _dit())


func _ce_qui_reste() -> void:
	print("\n-- Ce qui reste --")
	var gardes := {"epee:peu_commun": 1, "arc:rare": 1, "casque:epique": 1, "baton:legendaire": 1, "potion_vie": 5, "potion_mana": 3,
		"hache_bucheron": 1, "pioche": 1, "buche": 4, "pierre": 2}
	await _cas("couleurs, potions, outils, bois et pierre", {}, gardes.merged({"epee": 1}),
		"Vendre 1 objet blanc, 1 argent 60 cuivre", gardes, 160)
	await _cas("rien que cela", {}, gardes, RIEN, gardes, 0)
	var tenue := {"arme": "epee", "bouclier": "ecu", "casque": "casque", "torse": "cuirasse"}
	await _cas("tout en blanc sur lui, sac vide", tenue, {}, RIEN, {}, 0)
	await _cas("tout en blanc sur lui, la même épée dans le sac", tenue, {"epee": 1}, "Vendre 1 objet blanc, 1 argent 60 cuivre", {}, 160)


# Son coup de dague frappe avec la meilleure dague qu'il a, même rangée dans le sac.
func _la_dague_de_l_elfe() -> void:
	print("\n-- La dague de l'elfe --")
	var elfe := {"arme": "arc", "torse": "cape_elfe"}
	await _cas("elfe : une dague reste, l'autre part", elfe, {"dague": 2, "hache": 1}, "Vendre 2 objets blancs, 2 argent 60 cuivre", {"dague": 1}, 260)
	_verifier(Styles.meilleure_dague(_joueur) == "dague", "son coup de dague garde sa force (%s)" % Styles.meilleure_dague(_joueur))
	await _cas("elfe, une seule dague", elfe, {"dague": 1}, RIEN, {"dague": 1}, 0)
	await _cas("elfe, une meilleure dans le sac", elfe, {"dague": 1, "dague:rare": 1}, "Vendre 1 objet blanc, 80 cuivre", {"dague:rare": 1}, 80)
	await _cas("elfe, dague en main", {"arme": "dague", "torse": "cape_elfe"}, {"dague": 1}, "Vendre 1 objet blanc, 80 cuivre", {}, 80)
	await _cas("elfe, dague rouillée", elfe, {"dague_rouillee": 1}, "Vendre 1 objet blanc, 8 cuivre", {}, 8)
	await _cas("chevalier", {"arme": "epee", "torse": "cuirasse"}, {"dague": 1}, "Vendre 1 objet blanc, 80 cuivre", {}, 80)
	await _cas("magicien", {"arme": "baton", "torse": "robe_magicien"}, {"dague": 1}, "Vendre 1 objet blanc, 80 cuivre", {}, 80)


# Les deux journaux, sans l'heure ni l'endroit.
func _journaux() -> Array:
	var lignes := Array(_oreille.lignes).map(func(ligne: String) -> String:
		return ligne.get_slice(" objet : ", 1).get_slice(", niveau ", 0)) + _notes
	lignes.sort()
	return lignes


func _comme_une_par_une() -> void:
	print("\n-- Comme une vente une par une --")
	await _chez_gaspard({}, SEPT)
	for cle: String in SEPT:
		for i in SEPT[cle]:
			_boutique._vendre(cle)
	var pieces := _pieces()
	var journaux := _journaux()
	await _chez_gaspard({}, SEPT)
	await _vendre_les_blancs()
	_verifier(pieces == 1240 and _pieces() == pieces, "même argent : %d cuivre une par une, %d d'un coup" % [pieces, _pieces()])
	_verifier(journaux.size() == 14 and _journaux() == journaux, "les deux journaux disent la même chose, une ligne par vente : %d et %d lignes, %s" % [
		journaux.size(), _journaux().size(), _journaux().slice(0, 2)])
	_verifier(_boutique.message.text == "Vendu : 7 objets blancs, 12 argent 40 cuivre", "à l'écran : « %s »" % _boutique.message.text)
	_verifier(_boutique.liste_rachat.get_child_count() == 7, "sept lignes à racheter (%d)" % _boutique.liste_rachat.get_child_count())
	if _boutique.liste_rachat.get_child_count() == 0:
		return
	var cle: String = _boutique.liste_rachat.get_child(0).get_meta("cle")
	await _cliquer(_boutique.liste_rachat.get_child(0).get_global_rect().get_center())
	_verifier(_sac() == {cle: 1} and _pieces() == pieces - Marchand.prix_rachat(cle), "un clic en reprend une au même prix : %s, %d cuivre" % [_sac(), _pieces()])


func _la_souris() -> void:
	print("\n-- La souris --")
	await _chez_gaspard({}, SEPT)
	if _bouton() == null:
		_verifier(false, "pas de bouton à cliquer")
		return
	var ou := _bouton().get_global_rect().get_center()
	await _cliquer(ou, MOUSE_BUTTON_RIGHT)
	_verifier(_sac() == SEPT and _pieces() == 0, "un clic droit, celui des ventes, n'y fait rien")
	await _cliquer(ou)
	await _cliquer(ou, MOUSE_BUTTON_LEFT, true)
	_verifier(_sac().is_empty() and _pieces() == 1240 and _oreille.lignes.size() == 7 and _dit() == RIEN and _eteint(),
		"un double clic ne vend qu'une fois : %d cuivre, %d lignes, « %s »" % [_pieces(), _oreille.lignes.size(), _dit()])

	await _chez_gaspard({}, {"hache": 1, "epee": 1})
	await _cliquer(_boutique.grille_sac.get_child(0).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_verifier(_sac() == {"epee": 1} and _dit() == "Vendre 1 objet blanc, 1 argent 60 cuivre", "un clic droit sur une case vend toujours un seul objet, et le bouton suit : « %s »" % _dit())

	Catalogue.forcer_systeme(SYSTEME, false)
	_boutique._rafraichir()
	_verifier(_bouton() == null, "éteint dans F1, il disparaît")
	Catalogue.forcer_systeme(SYSTEME, true)


func _sa_place() -> void:
	print("\n-- Sa place --")
	await _chez_gaspard({"arme": "arc:rare", "torse": "cape_elfe:rare"}, {"epee": 4, "hache": 3, "arbalete": 2, "couronne_elfe": 3, "dague:rare": 1,
		"baton:peu_commun": 1, "casque:epique": 1, "livre_magicien:legendaire": 1, "potion_vie": 7, "potion_mana": 4, "hache_bucheron": 1})
	_controler_la_place("un sac bien rempli")
	await _photo("vendre_les_blancs_plein")
	await _vendre_les_blancs()
	_controler_la_place("après la vente")
	await _photo("vendre_les_blancs_apres")
	# Le plus long des textes, avec les plus longs noms de l'étal.
	await _chez_gaspard({}, {"cuirasse": 24})
	_joueur.marchand.stock = {"chapeau_magicien:peu_commun": 1, "couronne_elfe:peu_commun": 1, "robe_magicien": 1, "potion_mana": 5}
	_joueur.inventaire.change.emit()
	await _images(3)
	_controler_la_place("le texte le plus long")
	await _photo("vendre_les_blancs_long")


func _controler_la_place(texte: String) -> void:
	if _bouton() == null:
		_verifier(false, "%s : pas de bouton" % texte)
		return
	var bouton := _bouton().get_global_rect()
	var panneau: Rect2 = _boutique.panneau.get_global_rect()
	var cases: Array = _boutique.grille_sac.get_children()
	var derniere: Rect2 = cases.back().get_global_rect()
	_verifier(root.get_visible_rect().encloses(panneau) and panneau.encloses(bouton), "%s : le bouton est dans la fenêtre, et elle dans l'écran" % texte)
	_verifier(cases.size() == 24 and bouton.position.y - derniere.end.y >= ECART and bouton.size.y >= 30.0,
		"%s : %d pixels sous la dernière des %d cases, %d de haut" % [texte, bouton.position.y - derniere.end.y, cases.size(), bouton.size.y])
	var largeur := _bouton().get_theme_font("font").get_string_size(_dit(), HORIZONTAL_ALIGNMENT_LEFT, -1, _bouton().get_theme_font_size("font_size")).x
	_verifier(largeur < bouton.size.x, "%s : le texte tient dedans, %d pixels sur %d" % [texte, largeur, bouton.size.x])


func _photo(nom: String) -> void:
	if _images_dans == "":
		return
	while get_first_node_in_group("prechauffage") != null:  # l'écran « Chargement… »
		await process_frame
	await _images(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_images_dans, nom])
