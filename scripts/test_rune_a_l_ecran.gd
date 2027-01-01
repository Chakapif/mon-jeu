extends SceneTree
## =============================================================================
## test_rune_a_l_ecran.gd — Graver une rune en ne sachant que ce que l'écran montre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rune_a_l_ecran.gd
## L'étape « enchanter » de la quête 8, par plusieurs héros : l'armure de départ, peu d'argent ou
## rien du tout, tout protégé, un sac plein, rien sur le dos. Chacun ouvre la fenêtre de Mélusine,
## lit les trois titres, suit l'ordre 1, 2, 3 et clique à la souris, là où il voit un bouton. Aucun
## ne doit rester bloqué. L'essai pose le héros et son sac ; il ne touche à rien d'autre.
## Après « -- --images=DOSSIER », avec un vrai rendu : la fenêtre à l'ouverture, et un refus.
## Après « -- --joueurs » : dans la version des joueurs.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const TITRES := ["1. La pièce que tu portes", "2. La rune", "3. Ce que tu sacrifies"]
const TAILLES := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const NIVEAU := 8
const TENUE := {"arme": "dague_rouillee", "torse": "cuirasse", "casque": "casque", "jambes": "jambieres"}
## Ce qu'un joueur a au sac à ce moment de l'histoire.
const SAC := {"potion_vie": 4, "potion_mana": 2, "buche": 6, "epee:commun:5": 1, "casque:commun:4": 1, "ecu:peu_commun:6:force": 1}

var _nb := 0
var _echecs := 0
var _joueur: Node
var _heros: CharacterBody3D
var _melusine: Node3D
var _fenetre: CanvasLayer
var _histoire: Node
var _images_dans := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			_images_dans = argument.trim_prefix("--images=")
		if argument == "--joueurs":
			load("res://scripts/livraison/joueurs.gd").force = 1
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Une rune, avec ce que l'écran montre ===")
	root.size = TAILLES[0]
	if _images_dans != "":
		RenderingServer.render_loop_enabled = false
	_joueur = root.get_node("Joueur")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and root.get_node_or_null("Histoire") != null:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_heros = get_first_node_in_group("joueur")
	_heros.set_physics_process(false)
	_histoire = root.get_node("Histoire")
	_melusine = get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == "pnj_enchanteresse")[0]
	_fenetre = current_scene.get_node("Essais/Enchanteresse/Fenetre")
	await _images(30)
	if _images_dans != "":
		await _photographier()
		quit(0)
		return
	await _jouer("l'armure de départ, un peu d'argent", TENUE, SAC, 120)
	await _jouer("l'armure de départ, sans un sou", TENUE, SAC, 0)
	await _jouer("sans un sou, rien à sacrifier", TENUE, {"potion_vie": 2}, 0)
	await _jouer("tout ce qu'il a est protégé", TENUE, SAC, 0, true)
	await _jouer("il protège déjà la pièce qu'elle donne", TENUE, {"casque:commun:%d" % NIVEAU: 1}, 0, true)
	await _jouer("rien sur le dos, rien au sac", {}, {}, 0)
	var plein := {}
	for i in 200:  # des bûches et rien d'autre, jusqu'à la dernière case
		plein["buche"] = 200 * int(Catalogue.obtenir_objet("buche")["pile_max"])
	await _jouer("un sac plein de bûches", TENUE, plein, 0)
	await _le_refus()
	await _le_sac_change()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


# La quête 8 à l'étape de la rune, le héros loin d'elle, avec cette tenue, ce sac, cet argent.
func _arriver(tenue: Dictionary, sac: Dictionary, argent: int, protege := false) -> void:
	_fenetre.fermer()
	_heros.global_position = Vector3(20.0, 1.0, 60.0)
	_joueur.reinitialiser()
	_histoire.deroulement.preparer(8)
	for i in 10:
		if _etape() == "enchanter":
			break
		_histoire.deroulement.finir_etape(_etape())
		await _images(2)
	_joueur.personnage.definir_niveau(NIVEAU)
	for place: String in _joueur.personnage.equipement.vers_dictionnaire():
		_joueur.personnage.equipement.retirer_objet(place)
	for place: String in tenue:
		_joueur.personnage.equipement.equiper_objet(place, tenue[place])
	_joueur.inventaire.vider()
	for cle: String in sac:
		_joueur.inventaire.ajouter(cle, sac[cle])
		if protege:
			_joueur.inventaire.proteger(cle)
	_joueur.inventaire.pieces = argent
	await _images(5)
	_heros.global_position = _melusine.global_position + Vector3(0.0, 0.0, 2.5)
	await _images(90)


# Le clic droit sur elle ; si elle parle d'abord, le premier bouton de sa conversation.
func _lui_parler() -> void:
	var dialogue: Node = current_scene.get_node("Dialogue")
	dialogue._ouvrir(_melusine)
	await _images(2)
	if not _fenetre.est_ouverte() and dialogue.panneau.visible:
		await _cliquer(dialogue.bouton_accepter)


func _cliquer(bouton: Button) -> void:
	var ou: Vector2 = root.get_final_transform() * bouton.get_global_rect().get_center()
	for appuye: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = appuye
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic)
		await process_frame
	await _images(2)


# Les boutons d'une colonne, trouvée par son titre : ce qu'il voit, et rien d'autre.
func _boutons_sous(titre: String) -> Array:
	for etiquette: Label in _fenetre.panneau.find_children("*", "Label", true, false):
		if etiquette.text == titre and etiquette.is_visible_in_tree():
			return etiquette.get_parent().find_children("*", "Button", true, false)
	return []


func _bouton(texte: String) -> Button:
	for bouton: Button in _fenetre.panneau.find_children("*", "Button", true, false):
		if bouton.text == texte and bouton.is_visible_in_tree():
			return bouton
	return null


# --- Les héros ------------------------------------------------------------------

func _jouer(qui: String, tenue: Dictionary, sac: Dictionary, argent: int, protege := false) -> void:
	print("-- %s --" % qui.capitalize())
	await _arriver(tenue, sac, argent, protege)
	_verifier(_etape() == "enchanter", "c'est l'étape de la rune (%s), %d cuivre en poche" % [_etape(), _joueur.inventaire.pieces])
	await _lui_parler()
	_verifier(_fenetre.est_ouverte(), "sa fenêtre est ouverte")
	if tenue.is_empty():
		_verifier(_boutons_sous(TITRES[0]).is_empty() and _fenetre.avis[0].text != "", "elle dit qu'il ne porte rien : « %s »" % _fenetre.avis[0].text)
		var donne: Array = Enchantements.a_sacrifier(_joueur)
		_verifier(not donne.is_empty() and _joueur.equiper("casque", donne[0]), "il met la pièce qu'elle vient de donner")
		await _images(3)
	var colonnes := TITRES.map(_boutons_sous)
	_verifier(colonnes.all(func(c: Array) -> bool: return not c.is_empty()), "les trois colonnes ont leur titre et de quoi choisir : %s" % [colonnes.map(func(c: Array) -> int: return c.size())])
	if colonnes.any(func(c: Array) -> bool: return c.is_empty()):
		return
	_verifier(_fenetre.emplacement != "" and _fenetre.sacrifice != "", "la pièce (%s) et le sacrifice (%s) sont déjà choisis" % [_fenetre.emplacement, _fenetre.sacrifice])
	var prix := Enchantements.a_sacrifier(_joueur).map(func(c: String) -> int: return Butin.prix(c))
	_verifier(Butin.prix(_fenetre.sacrifice) == prix.min(), "c'est le sacrifice le moins cher")
	_verifier(_bouton("Graver") != null and _bouton("Graver").disabled and _fenetre.avis[1].text == "Choisis une rune." and _fenetre.bilan.text == "Choisis une rune.",
		"il ne manque que la rune, dit sous le titre 2 et près du bouton : « %s »" % _fenetre.bilan.text)
	_verifier(_fenetre.avis[2].text == "Détruit pour toujours." and _fenetre.avis[2].is_visible_in_tree(), "sous le titre 3 : « %s »" % _fenetre.avis[2].text)
	await _cliquer(colonnes[1][0])
	_verifier(not _bouton("Graver").disabled, "une rune choisie : « %s »" % _fenetre.bilan.text)
	await _cliquer(_bouton("Graver"))
	var oui := _bouton("Oui, graver")
	_verifier(oui != null, "elle demande d'abord : « %s »" % _fenetre.bilan.text)
	if oui != null:
		await _cliquer(oui)
	await _images(60)
	_verifier(_etape() == "ruines", "gravée : « %s », l'histoire passe à la suite (%s)" % [_fenetre.bilan.text, _etape()])


# Une pièce trop chère pour lui : la raison se lit, et une autre pièce le sort de là.
func _le_refus() -> void:
	print("-- Un refus --")
	await _arriver(TENUE, SAC, 0)
	await _lui_parler()
	await _choisir_la_plus_chere()
	_verifier(_bouton("Graver").disabled and _fenetre.bilan.text.begins_with("Pas assez d'argent") and _fenetre.avis[0].text == _fenetre.bilan.text,
		"trop chère : « %s »" % _fenetre.bilan.text)
	_bien_range()
	_verifier(_fenetre.avis[2].text == "Détruit pour toujours.", "et le sacrifice dit toujours qu'il est détruit")
	for cle: String in Enchantements.a_sacrifier(_joueur):
		_joueur.inventaire.retirer(cle, _joueur.inventaire.compter(cle))
	await _images(2)
	_verifier(_fenetre.avis[2].text.begins_with("Rien à sacrifier") and _fenetre.bilan.text == _fenetre.avis[2].text, "sac vidé : la raison passe devant, « %s »" % _fenetre.avis[2].text)
	_bien_range()
	_fenetre.fermer()


# Le sacrifice accepté quitte le sac pendant « Tu confirmes ? » : rien d'autre n'est détruit à sa place.
func _le_sac_change() -> void:
	print("-- Le sac change pendant la question --")
	await _arriver(TENUE, SAC, 0)
	await _lui_parler()
	await _cliquer(_boutons_sous(TITRES[1])[0])
	await _cliquer(_bouton("Graver"))
	var oui := _bouton("Oui, graver")
	_verifier(oui != null, "elle demande : « %s »" % _fenetre.bilan.text)
	_joueur.inventaire.retirer(_fenetre.sacrifice, 1)
	await _images(3)
	var avant: Dictionary = _joueur.inventaire.vers_dictionnaire()
	_verifier(_bouton("Oui, graver") == null and _bouton("Graver") != null, "la question est à refaire (%s)" % _fenetre.sacrifice)
	_fenetre.confirmer()
	_verifier(_joueur.inventaire.vers_dictionnaire() == avant and _etape() == "enchanter", "rien n'est détruit ni gravé")
	_fenetre.fermer()


func _choisir_la_plus_chere() -> void:
	var pieces := _boutons_sous(TITRES[0])
	var chere: Button = pieces.reduce(func(a: Button, b: Button) -> Button:
		return b if Enchantements.prix(b.get_meta("cle")) > Enchantements.prix(a.get_meta("cle")) else a)
	await _cliquer(chere)
	await _cliquer(_boutons_sous(TITRES[1])[0])


# Tout tient dans la fenêtre, la fenêtre dans l'écran, aucun titre ni aucune raison n'est coupé, et la
# raison touche presque le prix et le bouton.
func _bien_range() -> void:
	var cadre: Rect2 = _fenetre.panneau.get_global_rect()
	_verifier(root.get_visible_rect().encloses(cadre), "la fenêtre tient à l'écran : %s" % cadre)
	var textes: Array = _fenetre.avis + [_fenetre.bilan, _fenetre.titre]
	for etiquette: Label in textes:
		if etiquette.text == "":
			continue
		var large := etiquette.get_theme_font("font").get_string_size(etiquette.text, HORIZONTAL_ALIGNMENT_LEFT, -1, etiquette.get_theme_font_size("font_size")).x
		_verifier(cadre.encloses(etiquette.get_global_rect()) and large <= etiquette.size.x, "« %s » : %d pixels sur %d" % [etiquette.text, large, etiquette.size.x])
	var bouton := _bouton("Graver")
	_verifier(bouton != null and bouton.get_global_rect().position.x - _fenetre.bilan.get_global_rect().end.x < 260.0
		and _fenetre.bilan.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT, "la raison est à côté du bouton")


# --- Les images -----------------------------------------------------------------

func _photographier() -> void:
	DirAccess.make_dir_recursive_absolute(_images_dans)
	await _arriver(TENUE, SAC, 0)
	await _images(1800)  # le titre de la quête et ses phrases sont passés
	for taille: Vector2i in TAILLES:
		root.size = taille
		_fenetre.fermer()
		await _images(5)
		await _lui_parler()
		await _photo("ouverture-%d" % taille.y)
		await _choisir_la_plus_chere()
		await _photo("refus-%d" % taille.y)


func _photo(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_images_dans, nom])
	RenderingServer.render_loop_enabled = false
	print("image : ", nom)
