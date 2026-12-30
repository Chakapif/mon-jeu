extends SceneTree
## =============================================================================
## test_barre_de_sorts.gd — Déplacer un sort dans la barre, à la souris
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barre_de_sorts.gd
## Avec une fenêtre et `-- --image=/chemin.png`, enregistre aussi l'écran.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const CHEMIN := "user://test_barre_de_sorts.json"
const DEPART := ["coup_puissant", "blocage", "dash", "lancer_poignards", "boule_de_feu", "foudre"]
const TOUCHES: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]

## Reçoit les clics que l'interface n'a pas pris (comme la caméra et le ciblage).
class Espion extends Node:
	var clics := 0
	func _unhandled_input(evenement: InputEvent) -> void:
		if evenement is InputEventMouseButton and evenement.pressed:
			clics += 1

var _echecs := 0
var _joueur: Node
var _hud: CanvasLayer
var _combat: Node
var _demandes: Array = []  # cases demandées
var _lances: Array = []    # capacités vraiment parties


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Déplacer les sorts dans la barre ===")
	_joueur = root.get_node("Joueur")

	var scene := await _ouvrir("jeu")
	var avant := _barre()
	await _glisser(_centre(_case(0)), _centre(_case(3)))
	_verifier(_barre() == avant and _demandes.is_empty(), "carte de jeu : rien ne se déplace %s" % [_barre()])
	await _clic(_centre(_case(2)))
	_verifier(_demandes == [2], "carte de jeu : un clic lance toujours %s" % [_demandes])
	scene.free()
	_joueur.reinitialiser()

	# L'arbre de talents a sa propre barre de départ (test_arbre_talents.gd).
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("arbre_talents", false)
	_joueur.relire_donnees()
	scene = await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(_barre() == DEPART, "carte d'essai : la barre de départ %s" % [_barre()])
	await _tester_echange()
	await _tester_touches()
	await _tester_clic()
	await _tester_a_cote(scene)
	await _tester_case_vide()
	await _tester_barre_objets()
	await _tester_recharge()
	await _tester_arc()
	await _tester_pendant_le_glissement()
	_tester_sauvegarde()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await _photographier(argument.trim_prefix("--image="))
	scene.free()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> Node:
	var scene: Node = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(scene)
	_hud = scene.get_node("Hud")
	_combat = scene.get_node("Player/CombatJoueur")
	_demandes.clear()
	_hud.sort_demande.connect(func(i): _demandes.append(i))
	_combat.capacite_lancee.connect(func(c): _lances.append(c["id"]))
	await _images()
	return scene


func _tester_echange() -> void:
	print("-- D'une case à l'autre --")
	await _glisser(_centre(_case(0)), _centre(_case(3)))
	_verifier(_barre() == ["lancer_poignards", "blocage", "dash", "coup_puissant", "boule_de_feu", "foudre"],
		"1 sur 4 : les deux sorts s'échangent, les autres restent %s" % [_barre()])
	_verifier(_case(3).tooltip_text == "Coup puissant" and _case(0).tooltip_text == "Lancer de poignards",
		"l'écran suit : %s / %s" % [_case(0).tooltip_text, _case(3).tooltip_text])
	_verifier(_case(3).etiquette_numero.text == "4", "le numéro de la case ne bouge pas")
	_verifier(_demandes.is_empty(), "un glisser ne lance rien %s" % [_demandes])
	await _glisser(_centre(_case(3)), _centre(_case(3)))
	_verifier(_barre()[3] == "coup_puissant" and _demandes.is_empty(),
		"lâché sur sa propre case : rien ne change, rien ne part %s" % [_demandes])
	await _glisser(_centre(_case(3)), _centre(_case(0)))
	_verifier(_barre() == DEPART, "et dans l'autre sens %s" % [_barre()])


# Le dash part sans cible : c'est lui qui montre ce que lance une touche.
func _tester_touches() -> void:
	print("-- La touche suit la case --")
	await _glisser(_centre(_case(2)), _centre(_case(5)))
	await _touche(TOUCHES[5])
	_verifier(_demandes == [5] and _lances == ["dash"], "6 lance le dash posé en 6 %s %s" % [_demandes, _lances])
	await _attendre_le_repos()
	await _touche(TOUCHES[2])
	_verifier(_demandes == [2] and not "dash" in _lances, "3 ne lance plus le dash %s %s" % [_demandes, _lances])
	await _attendre_le_repos()
	await _glisser(_centre(_case(5)), _centre(_case(2)))


func _tester_clic() -> void:
	print("-- Le clic simple --")
	await _clic(_centre(_case(2)))
	_verifier(_demandes == [2] and _lances == ["dash"], "un clic lance le sort %s %s" % [_demandes, _lances])
	await _attendre_le_repos()
	# La main tremble : moins que le seuil de Godot (10 px), c'est encore un clic.
	var ici := _centre(_case(2))
	_bouger(ici, 0)
	_bouton(ici, true)
	_bouger(ici + Vector2(4, 0), MOUSE_BUTTON_MASK_LEFT, Vector2(4, 0))
	_bouton(ici + Vector2(4, 0), false)
	await _images()
	_verifier(_demandes == [2] and _barre() == DEPART, "un clic qui tremble lance aussi %s" % [_demandes])
	await _attendre_le_repos()


func _tester_a_cote(scene: Node) -> void:
	print("-- Lâché à côté --")
	var espion := Espion.new()
	scene.add_child(espion)
	var entre_deux := Vector2(_case(3).get_global_rect().end.x + 4.0, _centre(_case(3)).y)
	for ou in [Vector2(300, 300), entre_deux, _centre(_hud.bouton_sac)]:
		_bouger(_centre(_case(4)), 0)
		_bouton(_centre(_case(4)), true)
		_bouger(_centre(_case(4)) + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
		var pale: bool = _case(4).modulate.a < 1.0
		_bouger(ou, MOUSE_BUTTON_MASK_LEFT)
		_bouton(ou, false)
		await _images()
		_verifier(_barre() == DEPART and _demandes.is_empty() and pale and _case(4).modulate.a == 1.0,
			"en %s : le sort reste, la case pâlit puis revient %s" % [ou, _barre()])
	_verifier(espion.clics == 0 and _hud.panneau_ouvert == null, "le monde n'a rien reçu (%d)" % espion.clics)
	espion.free()


func _tester_case_vide() -> void:
	print("-- Une case vide --")
	var sorts: CarnetSorts = _joueur.personnage.sorts
	sorts.retirer_de_la_barre(5)
	await _images()
	await _glisser(_centre(_case(5)), _centre(_case(0)))
	_verifier(_barre()[0] == "coup_puissant", "une case vide ne se glisse pas")
	await _glisser(_centre(_case(0)), _centre(_case(5)))
	_verifier(_barre() == ["", "blocage", "dash", "lancer_poignards", "boule_de_feu", "coup_puissant"],
		"sur une case vide : le sort y va, la sienne se vide %s" % [_barre()])
	await _touche(TOUCHES[0])
	_verifier(_demandes.is_empty(), "la touche de la case vidée ne fait rien")
	await _glisser(_centre(_case(5)), _centre(_case(0)))
	sorts.placer_dans_barre(5, "foudre")
	await _images()
	_verifier(_barre() == DEPART, "remise en ordre")


func _tester_barre_objets() -> void:
	print("-- La barre des potions --")
	var objets: Array = _joueur.barre_objets.duplicate()
	var a1: Control = _hud.get_node("Racine/BarreObjets").get_child(0)
	await _glisser(_centre(_case(1)), _centre(a1))
	_verifier(_joueur.barre_objets == objets and _barre() == DEPART, "un sort n'y entre pas")
	_joueur.inventaire.ajouter("potion_vie", 2)
	_joueur.poser_dans_barre(0, "potion_vie")
	await _images()
	_hud.bouton_sac.pressed.emit()
	await _images()
	var potion: Control = _hud.grille_objets.get_children().filter(
		func(c): return c.get("cle") == "potion_vie")[0]
	await _glisser(_centre(potion), _centre(_case(1)))
	_verifier(_barre() == DEPART and _joueur.barre_objets[0] == "potion_vie",
		"une potion n'entre pas dans les sorts")
	_hud._fermer_tous_les_panneaux()


func _tester_recharge() -> void:
	print("-- La recharge --")
	await _touche(TOUCHES[2])
	await _glisser(_centre(_case(2)), _centre(_case(0)))
	await _physique(2)
	_verifier(_case(0).voile.visible and not _case(2).voile.visible,
		"le voile suit le dash, de 3 à 1 (reste %.1f s)" % _combat.recharge_restante("dash"))
	_demandes.clear()
	_lances.clear()
	await _physique(40)  # le geste est fini, la recharge non
	await _touche(TOUCHES[0])
	_verifier(_demandes == [0] and _lances.is_empty(), "déplacer ne recharge pas le sort %s" % [_lances])
	await _attendre_le_repos()
	_verifier(not _case(0).voile.visible, "prêt : plus de voile")
	await _glisser(_centre(_case(0)), _centre(_case(2)))


func _tester_arc() -> void:
	print("-- L'arc --")
	_joueur.inventaire.ajouter("arc")
	_joueur.equiper("arme", "arc")
	_hud.rafraichir_barre()
	await _images()
	var tir := String(Catalogue.obtenir_capacite("tir_puissant")["nom"])
	_verifier(_case(0).tooltip_text == tir, "arc en main, 1 : %s" % _case(0).tooltip_text)
	await _glisser(_centre(_case(0)), _centre(_case(4)))
	_verifier(_case(4).tooltip_text == tir and _barre()[4] == "coup_puissant",
		"le tir se déplace comme le coup qu'il remplace : 5 = %s" % _case(4).tooltip_text)
	_joueur.desequiper("arme")
	_hud.rafraichir_barre()
	await _images()
	_verifier(_case(4).tooltip_text == "Coup puissant", "sans arc, 5 redevient le coup")
	await _glisser(_centre(_case(4)), _centre(_case(0)))


# Mort ou partie rechargée pendant que le sort est au bout de la souris.
func _tester_pendant_le_glissement() -> void:
	print("-- La barre change pendant le glissement --")
	await _glisser(_centre(_case(0)), _centre(_case(5)))
	_bouger(_centre(_case(5)), 0)
	_bouton(_centre(_case(5)), true)
	_bouger(_centre(_case(5)) + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
	_joueur.reinitialiser()
	await _images()
	_bouger(_centre(_case(1)), MOUSE_BUTTON_MASK_LEFT)
	_bouton(_centre(_case(1)), false)
	await _images()
	var triee := _barre()
	triee.sort()
	var attendue := DEPART.duplicate()
	attendue.sort()
	_verifier(triee == attendue, "aucun sort perdu ni doublé %s" % [_barre()])
	_verifier(_barre()[1] == "coup_puissant", "c'est bien le sort tenu qui est posé")
	_joueur.reinitialiser()
	await _images()


func _tester_sauvegarde() -> void:
	print("-- La sauvegarde --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien_chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	var sorts: CarnetSorts = _joueur.personnage.sorts
	sorts.deplacer_dans_barre(4, "coup_puissant")
	sorts.deplacer_dans_barre(0, "dash")
	sorts.retirer_de_la_barre(3)
	var attendue := _barre()
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.personnage.sorts.obtenir_barre() == attendue,
		"l'ordre est relu, case vide comprise %s" % [relu.personnage.sorts.obtenir_barre()])
	relu.free()
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	sauvegarde.chemin = ancien_chemin
	_joueur.reinitialiser()


func _photographier(chemin: String) -> void:
	await _images()
	_bouger(_centre(_case(4)), 0)
	_bouton(_centre(_case(4)), true)
	_bouger(_centre(_case(4)) + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
	_bouger(_centre(_case(1)), MOUSE_BUTTON_MASK_LEFT)
	await _images()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(chemin)
	_bouton(_centre(_case(1)), false)
	await _images()


func _barre() -> Array:
	return _joueur.personnage.sorts.obtenir_barre()


func _case(i: int) -> EmplacementSort:
	return _hud.emplacements_sorts[i]


func _centre(controle: Control) -> Vector2:
	return controle.get_global_rect().get_center()


func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouton(ou: Vector2, appui: bool) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = MOUSE_BUTTON_LEFT
	evenement.pressed = appui
	_souris(evenement, ou)


func _bouger(ou: Vector2, masque: int, relatif := Vector2(20, 20)) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.button_mask = masque
	evenement.relative = relatif
	_souris(evenement, ou)


func _clic(ou: Vector2) -> void:
	_oublier()
	_bouger(ou, 0)
	_bouton(ou, true)
	_bouton(ou, false)
	await _images()


func _glisser(de: Vector2, vers: Vector2) -> void:
	_oublier()
	_bouger(de, 0)
	_bouton(de, true)
	_bouger(de + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
	_bouger(vers, MOUSE_BUTTON_MASK_LEFT)
	_bouton(vers, false)
	await _images()


func _touche(code: Key) -> void:
	_oublier()
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


func _oublier() -> void:
	_demandes.clear()
	_lances.clear()


# Plus de geste ni de recharge en cours.
func _attendre_le_repos() -> void:
	for i in 1200:
		if not _combat.en_action() and not _combat.bouclier_leve() \
				and DEPART.all(func(id): return _combat.recharge_restante(id) == 0.0):
			break
		await physics_frame
	await _images()
	_oublier()


func _physique(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await _images()


func _images() -> void:
	for i in 3:
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
