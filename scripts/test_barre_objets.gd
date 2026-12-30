extends SceneTree
## =============================================================================
## test_barre_objets.gd — La barre d'objets : glisser, utiliser, sauvegarder
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barre_objets.gd
## Avec une fenêtre et `-- --image=/chemin.png`, enregistre aussi l'écran.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const CHEMIN := "user://test_barre_objets.json"
const POTION := "potion_vie"

## Reçoit les clics que l'interface n'a pas pris (comme la caméra et le ciblage).
class Espion extends Node:
	var clics := 0
	func _unhandled_input(evenement: InputEvent) -> void:
		if evenement is InputEventMouseButton and evenement.pressed:
			clics += 1

var _echecs := 0
var _joueur: Node
var _hud: CanvasLayer
var _barre: HBoxContainer
var _sorts_demandes := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La barre d'objets ===")
	_joueur = root.get_node("Joueur")

	var scene := await _ouvrir("jeu")
	_verifier(not _barre.visible, "carte de jeu : pas de barre")
	await _touche(KEY_1, true)
	_verifier(_sorts_demandes == 1, "carte de jeu : Alt + 1 reste ce qu'il était")
	scene.free()
	_joueur.reinitialiser()

	scene = await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(_barre.visible and _barre.get_child_count() == 6, "carte d'essai : six cases")
	await _tester_place(scene)
	await _tester_glisser()
	await _tester_usage()
	await _tester_epuise()
	await _tester_equipement()
	await _tester_clics(scene)
	_tester_sauvegarde()
	await _tester_mort()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("--image="))
	scene.free()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> Node:
	var scene: Node = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(scene)
	_hud = scene.get_node("Hud")
	_barre = _hud.get_node("Racine/BarreObjets")
	_sorts_demandes = 0
	_hud.sort_demande.connect(func(_i): _sorts_demandes += 1)
	await _images()
	return scene


func _tester_place(scene: Node) -> void:
	var boss := BarreBoss.new()
	scene.add_child(boss)
	boss.visible = true
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = taille
		await _images()
		var ecran: Vector2 = _hud.get_node("Racine").size
		var barre := _barre.get_global_rect()
		var voisins := [_hud.barre_sorts, _hud.barre_experience, _hud.barre_actions,
			_hud.get_node("Racine/ZoneVitales"), boss.cadre]
		voisins.append_array(scene.get_node("Minimap").find_children("*", "Control", true, false))
		var couverts: Array = voisins.filter(func(c: Control) -> bool:
			return c.is_visible_in_tree() and c.size.x < ecran.x and barre.intersects(c.get_global_rect())
		).map(func(c): return c.name)
		_verifier(couverts.is_empty() and Rect2(Vector2.ZERO, ecran).encloses(barre),
			"%s : la barre ne couvre rien %s (%s)" % [taille, couverts, barre])
		# terminal_test.gd s'arrête à 130 px du bas.
		_verifier(barre.position.y >= ecran.y - 130.0, "%s : sous le terminal" % taille)
		var sorts: Rect2 = _hud.barre_sorts.get_global_rect()
		_verifier(barre.end.y <= sorts.position.y and absf(barre.get_center().x - sorts.get_center().x) < 1.0,
			"%s : centrée juste au-dessus des sorts" % taille)
	boss.free()


func _tester_glisser() -> void:
	_joueur.inventaire.ajouter(POTION, 3)
	_joueur.inventaire.ajouter("epee:rare:1:force")
	_hud.bouton_sac.pressed.emit()
	await _images()
	await _glisser(_centre(_case_du_sac(POTION)), _centre(_case(0)))
	_verifier(_joueur.barre_objets[0] == POTION, "du sac vers la barre : %s" % [_joueur.barre_objets])
	await _glisser(_centre(_case_du_sac("epee:rare:1:force")), _centre(_case(1)))
	await _glisser(_centre(_case(0)), _centre(_case(1)))
	_verifier(_joueur.barre_objets.slice(0, 2) == ["epee:rare:1:force", POTION],
		"une case sur l'autre : elles s'échangent %s" % [_joueur.barre_objets])
	await _glisser(_centre(_case(1)), _centre(_case(0)))
	await _glisser(_centre(_case_du_sac(POTION)), _centre(_case(3)))
	_verifier(_joueur.barre_objets[3] == POTION and _joueur.barre_objets[0] == "",
		"un objet n'est qu'une fois dans la barre %s" % [_joueur.barre_objets])
	await _glisser(_centre(_case(3)), _centre(_case(0)))
	await _glisser(_centre(_case(1)), Vector2(100, 300))
	_verifier(_joueur.barre_objets == [POTION, "", "", "", "", ""],
		"glissée dehors : la case se vide %s" % [_joueur.barre_objets])
	_hud._fermer_tous_les_panneaux()
	var case := _case(0)
	_verifier(case.tooltip_text.contains("Rend ") and case.tooltip_text.contains("Alt + 1"),
		"info-bulle : %s" % case.tooltip_text.replace("\n", " / "))


func _tester_usage() -> void:
	var p: Personnage = _joueur.personnage
	# Depuis le sac, la référence.
	p.modifier_pv(1 - p.obtenir_pv())
	_hud.objet_utilise.emit(POTION)
	var rendu := p.obtenir_pv() - 1
	_verifier(rendu > 0, "depuis le sac : %d PV rendus" % rendu)

	p.modifier_pv(1 - p.obtenir_pv())
	await _clic(_centre(_case(0)))
	_verifier(p.obtenir_pv() == 1 and _joueur.inventaire.compter(POTION) == 2,
		"au clic, trop tôt après celle du sac : rien n'est bu")
	_joueur.attente_potion = 0.0
	await _clic(_centre(_case(0)))
	_verifier(p.obtenir_pv() - 1 == rendu and _joueur.inventaire.compter(POTION) == 1,
		"au clic : %d PV, reste %d" % [p.obtenir_pv() - 1, _joueur.inventaire.compter(POTION)])
	await _images()
	_verifier(_case(0)._nombre.text == "1", "le nombre suit : %s" % _case(0)._nombre.text)

	p.modifier_pv(1 - p.obtenir_pv())
	_sorts_demandes = 0
	_joueur.attente_potion = 0.0
	await _touche(KEY_1, true)
	_verifier(p.obtenir_pv() - 1 == rendu and _sorts_demandes == 0,
		"Alt + 1 : %d PV, et aucun sort" % (p.obtenir_pv() - 1))
	await _touche(KEY_1, false)
	_verifier(_sorts_demandes == 1, "1 seul : le sort, comme avant")
	await _touche(KEY_2, true)
	_verifier(_sorts_demandes == 1, "Alt + 2 sur une case vide : aucun sort")


func _tester_epuise() -> void:
	var p: Personnage = _joueur.personnage
	await _images()
	var case := _case(0)
	_verifier(_joueur.barre_objets[0] == POTION and case._nombre.text == "0"
		and case._image.modulate != Color.WHITE and not case.disabled, "épuisé : la case reste, grisée")
	p.modifier_pv(1 - p.obtenir_pv())
	_joueur.attente_potion = 0.0
	await _clic(_centre(case))
	_verifier(p.obtenir_pv() == 1, "épuisé : rien n'est bu")
	_joueur.inventaire.ajouter(POTION, 2)
	await _images()
	_verifier(case._nombre.text == "2" and case._image.modulate == Color.WHITE, "retrouvé : elle se rallume")


func _tester_equipement() -> void:
	_joueur.poser_dans_barre(2, "epee:rare:1:force")
	await _images()
	var bleu := Color(Catalogue.obtenir_rarete("rare")["couleur"])
	_verifier(_case(2)._image.self_modulate.is_equal_approx(bleu), "cadre à la couleur de sa qualité")
	await _touche(KEY_3, true)
	_verifier(_joueur.personnage.equipement.obtenir("arme") == "epee:rare:1:force", "un équipement s'équipe")


func _tester_clics(scene: Node) -> void:
	var espion := Espion.new()
	scene.add_child(espion)
	await _clic(_centre(_case(0)))
	await _clic(_centre(_case(4)))
	await _clic(_centre(_case(4)), MOUSE_BUTTON_RIGHT)
	await _clic(Vector2(_case(3).get_global_rect().end.x + 2.0, _centre(_case(3)).y))
	_verifier(espion.clics == 0, "clics sur la barre : rien n'atteint le monde (%d)" % espion.clics)
	await _clic(Vector2(300, 300))
	_verifier(espion.clics == 1, "ailleurs, le monde reçoit toujours le clic")
	espion.free()


func _tester_sauvegarde() -> void:
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien_chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	var attendue: Array = _joueur.barre_objets.duplicate()
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	var relu := Joueur.new()
	sauvegarde.charger(relu)
	_verifier(relu.barre_objets == attendue, "sauvegardée puis relue : %s" % [relu.barre_objets])
	# Une sauvegarde d'avant la barre.
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	donnees["partie"]["joueur"].erase("barre_objets")
	FileAccess.open(CHEMIN, FileAccess.WRITE).store_string(JSON.stringify(donnees))
	var ancien := Joueur.new()
	_verifier(sauvegarde.charger(ancien)["reussite"] and ancien.barre_objets == ["", "", "", "", "", ""],
		"ancienne sauvegarde : barre vide, rien de perdu")
	ancien.free()
	relu.free()
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	sauvegarde.chemin = ancien_chemin


# La mort qui coûte l'équipement (joueur.perdre_l_equipement, carte d'essai) :
# les potions gardent leur case, l'équipement perdu la libère.
func _tester_mort() -> void:
	_joueur.reinitialiser()
	_joueur.inventaire.ajouter(POTION, 2)
	_joueur.inventaire.ajouter("epee:rare:1:force")
	_joueur.inventaire.ajouter("epee")
	_joueur.poser_dans_barre(0, POTION)
	_joueur.poser_dans_barre(1, "epee:rare:1:force")
	_joueur.poser_dans_barre(2, "epee")
	_joueur.poser_dans_barre(3, "potion_mana")  # épuisée
	_joueur.equiper("arme", "epee:rare:1:force")
	await _images()
	_verifier(_joueur.barre_objets.slice(0, 4) == [POTION, "epee:rare:1:force", "epee", "potion_mana"],
		"équipé ou dans le sac : chaque case reste %s" % [_joueur.barre_objets])
	_joueur.equiper("arme", "epee")
	await _images()
	_verifier(_joueur.barre_objets[1] == "epee:rare:1:force" and _joueur.barre_objets[2] == "epee",
		"changer d'arme ne vide aucune case")
	if _joueur.has_method("perdre_l_equipement"):
		_joueur.perdre_l_equipement()
	else:  # la même perte, tant que cette fonction n'est pas là
		_joueur.personnage.equipement.retirer_objet("arme")
		_joueur.inventaire.retirer("epee:rare:1:force")
	await _images()
	_verifier(_joueur.barre_objets == [POTION, "", "", "potion_mana", "", ""],
		"mort : les potions restent, l'équipement perdu part %s" % [_joueur.barre_objets])
	# La même règle en relisant une partie.
	var donnees: Dictionary = _joueur.vers_dictionnaire()
	donnees["barre_objets"] = [POTION, "epee", "potion_mana"]
	var relu := Joueur.new()
	relu.charger_dictionnaire(donnees)
	_verifier(relu.barre_objets == [POTION, "", "potion_mana", "", "", ""],
		"chargement : même règle %s" % [relu.barre_objets])
	relu.free()


func _case(i: int) -> Control:
	return _barre.get_child(i)


func _case_du_sac(cle: String) -> Control:
	return _hud.grille_objets.get_children().filter(func(c): return c.get("cle") == cle)[0]


func _centre(controle: Control) -> Vector2:
	return controle.get_global_rect().get_center()


func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouton(ou: Vector2, appui: bool, bouton: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = bouton
	evenement.pressed = appui
	_souris(evenement, ou)


func _bouger(ou: Vector2, masque: int) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.button_mask = masque
	evenement.relative = Vector2(20, 20)
	_souris(evenement, ou)


func _clic(ou: Vector2, bouton: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_bouger(ou, 0)
	_bouton(ou, true, bouton)
	_bouton(ou, false, bouton)
	await _images()


func _glisser(de: Vector2, vers: Vector2) -> void:
	_bouger(de, 0)
	_bouton(de, true)
	_bouger(de + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
	_bouger(vers, MOUSE_BUTTON_MASK_LEFT)
	_bouton(vers, false)
	await _images()


func _touche(code: Key, alt: bool) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.alt_pressed = alt
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


func _images() -> void:
	for i in 3:
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
