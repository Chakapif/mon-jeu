extends SceneTree
## =============================================================================
## test_sorts_par_l_arbre.gd — Un point dans chaque onglet, puis chaque sort à sa touche
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sorts_par_l_arbre.gd
## Comme un joueur, sans aucune commande : partie neuve, la fenêtre s'ouvre à la touche N,
## un clic sur chaque onglet puis sur un talent qui donne un sort. Le sort entre dans une
## case libre ; la barre pleine, il attend dans la rangée au-dessus d'elle. Puis chaque
## sort part à sa touche ; ceux de la rangée se rangent d'abord, survolés avec un chiffre.

const Cartes := preload("res://scripts/cartes.gd")
const BancTalents := preload("res://scripts/banc_talents.gd")
const TOUCHES: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]


class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie in ["sorts", "talents"]:
			lignes.append(message)

	func chemin_a_cote(_debut: String, _fin: String) -> String:
		return ""


var _echecs := 0
var _joueur: Node
var _perso: Personnage
var _talents: RefCounted
var _hud: CanvasLayer
var _combat: Node
var _scene: Node
var _journal := FauxJournal.new()
var _lances: Array = []
var _appris: Array = []  # les sorts donnés par les points, dans l'ordre


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Les sorts viennent de l'arbre ===")
	root.size = Vector2i(1920, 1017)
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	_talents = _joueur.talents
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	_joueur.reinitialiser()
	_talents.relire_les_arbres({})
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_hud = _scene.get_node("Hud")
	_combat = _scene.get_node("Player/CombatJoueur")
	_combat.capacite_lancee.connect(func(c: Dictionary) -> void: _lances.append(c["id"]))
	_perso.gagner_niveaux(59)
	_scene.get_node("Player/Regeneration").avancer_temps(30.0)  # la carte vient de s'ouvrir : il se croit au combat
	await _images()
	var depart: Array = Catalogue.arbre_talents().get("depart", [])
	_verifier(_barre().filter(func(s: String) -> bool: return s != "") == depart,
		"partie neuve : la barre du niveau 1 est celle des données %s" % [_barre()])
	_verifier(_talents.places_gardees().is_empty() and not _talents.changement_a_dire() and _talents.barre_montree() == _barre(),
		"partie neuve : rien de grisé, rien « à reprendre » %s" % [_talents.barre_montree()])
	await _touche(KEY_N)
	_verifier(_hud.panneau_talents.visible, "la touche N ouvre la fenêtre")
	for numero in range(1, _hud.panneau_talents._onglets.tab_count):
		await _un_point_dans_l_onglet(numero)
	_verifier(_appris.size() == _hud.panneau_talents._onglets.tab_count - 1, "un sort par onglet : %s" % [_appris])
	# Un sort de plus, la barre pleine : il attend dans la rangée au-dessus.
	_talents.mettre("soin")
	_appris.append("soin")
	await _reprendre_un_point()
	await _touche(KEY_N)
	_verifier(not _hud.panneau_talents.visible, "N referme la fenêtre")
	await _images()
	var rangee: Control = _hud.panneau_talents._rangee
	_verifier(rangee.is_visible_in_tree() and rangee.get_global_rect().end.y <= _hud.barre_sorts.get_global_rect().position.y,
		"fenêtre fermée : la rangée des sorts sans case se voit, au-dessus de la barre %s" % [_rangee()])
	_cacher_le_recit()
	await _lancer_chaque_sort()
	root.get_node("Debug")._modules.erase("log")
	_scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Un point par onglet ------------------------------------------------------

func _un_point_dans_l_onglet(numero: int) -> void:
	var panneau: Control = _hud.panneau_talents
	var onglets: TabBar = panneau._onglets
	await _clic(onglets.get_global_position() + onglets.get_tab_rect(numero).get_center())
	var branche: String = panneau.onglet()
	print("-- Onglet %s --" % onglets.get_tab_title(numero))
	BancTalents.ranger(panneau)
	var id := ""
	for t: Dictionary in _talents.talents(branche):
		if t.has("debloque") and _talents.refus(t["id"]) == "" and not _perso.sorts.a_appris(t["debloque"]):
			id = t["id"]
			break
	_verifier(id != "", "%s : un talent donne un sort" % branche)
	if id == "":
		return
	OS.delay_msec(500)
	var case: Control = panneau.find_child("Talent_" + id, true, false)
	_verifier(case != null and case.is_visible_in_tree(), "%s : sa case se voit" % id)
	if case == null:
		return
	var sort: String = _talents.talent(id)["debloque"]
	var pleine := not "" in _barre()
	_journal.lignes.clear()
	await _clic(case.get_global_rect().get_center())
	_verifier(_talents.rang(id) == 1, "un clic met le point dans %s" % id)
	_verifier(_perso.sorts.a_appris(sort), "%s est appris" % sort)
	_verifier(_journal.lignes.any(func(l: String) -> bool: return l.begins_with("point mis : ") or l.begins_with("choix pris : ")),
		"au journal, le point mis %s" % [_journal.lignes])
	if pleine:
		_verifier(not sort in _barre() and sort in _rangee(), "barre pleine : %s attend dans la rangée %s" % [sort, _rangee()])
		_verifier(_journal.lignes.any(func(l: String) -> bool: return l.begins_with("sans case : ") and sort in l),
			"au journal, le sort sans place : %s" % [_journal.lignes])
	else:
		var ou: int = _barre().find(sort)
		_verifier(ou >= 0, "%s entre dans la barre %s" % [sort, _barre()])
		_verifier(_journal.lignes.any(func(l: String) -> bool: return l == "sort entré dans la case %d : %s (appris)" % [ou + 1, sort]),
			"au journal, la case où il entre : %s" % [_journal.lignes])
		_verifier(_hud.emplacements_sorts[ou].get_node("Lisere").visible, "sa case brille")
	_appris.append(sort)
	_verifier(panneau.get_global_rect().size.x <= root.size.x and panneau.get_global_rect().size.y <= root.size.y,
		"la fenêtre tient à l'écran")


func _reprendre_un_point() -> void:
	print("-- Un point repris --")
	var id := ""
	for t: Dictionary in _talents.talents():
		if _talents.rang(t["id"]) == 1 and t.get("debloque", "") == _appris[0]:
			id = t["id"]
	var case: Control = BancTalents.case(_hud.panneau_talents, id)
	OS.delay_msec(500)  # pas un double clic, il se mesure en temps réel
	_journal.lignes.clear()
	await _clic(case.get_global_rect().get_center())
	_verifier(_talents.rang(id) == 0 and not _appris[0] in _barre(), "un second clic : le point revient, %s quitte la barre %s %s" % [_appris[0], _barre(), _journal.lignes])
	OS.delay_msec(500)
	await _clic(case.get_global_rect().get_center())
	_verifier(_talents.rang(id) == 1 and _perso.sorts.a_appris(_appris[0]), "remis : %s revient" % _appris[0])


# --- Chaque sort à sa touche --------------------------------------------------

func _lancer_chaque_sort() -> void:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_arbaletrier"
	ennemi.position = _scene.get_node("Player").position + Vector3(0.0, 0.0, 5.0)
	(_scene.get_node("Ennemis") if _scene.has_node("Ennemis") else _scene).add_child(ennemi)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.personnage.definir_pv_max(1000000)  # il doit tenir jusqu'au dernier sort
	ennemi.personnage.definir_pv(1000000)
	await _images()
	for sort: String in _appris.slice(1) + _appris.slice(0, 1):
		print("-- %s --" % sort)
		if sort == "coup_puissant":  # un coup au contact : il vient tout près
			_scene.get_node("Player").global_position = ennemi.global_position - Vector3(0.0, 0.0, 1.5)
			_scene.get_node("Player/Ciblage").choisir(ennemi)  # il lui faut une cible choisie
			await _physique(5)
		var ou: int = _barre().find(sort)
		if ou < 0:
			# Dans la rangée : survolé, la touche 1 le range dans la première case.
			var bouton: Control = _bouton_de_la_rangee(sort)
			_verifier(bouton != null and bouton.is_visible_in_tree(), "%s se voit dans la rangée" % sort)
			if bouton == null:
				continue
			_bouger(bouton.get_global_rect().get_center())
			await _images()
			var dessus: Control = root.gui_get_hovered_control()
			_verifier(dessus == bouton, "la souris est sur lui : %s" % [dessus.get_path() if dessus != null else "rien"])
			await _touche(TOUCHES[0])
			ou = _barre().find(sort)
			_verifier(ou == 0, "survolé, 1 le range en case 1 %s" % [_barre()])
			_verifier(_journal.lignes.any(func(l: String) -> bool: return l.begins_with("posé : ") and sort in l),
				"au journal, le sort rangé par le joueur")
			_bouger(Vector2(root.size) * 0.5)
			await _images()
		await _attendre_le_repos()
		_perso.definir_mana(_perso.obtenir_mana_max())
		_perso.definir_pv(_perso.obtenir_pv_max() / 2)  # le soin a de quoi soigner
		_lances.clear()
		await _touche(TOUCHES[ou])
		await _physique(150)  # une incantation dure une seconde
		_verifier(sort in _lances, "la touche %d lance %s %s" % [ou + 1, sort, _lances])
	ennemi.queue_free()


# --- Outils -------------------------------------------------------------------

# Les phrases du récit (histoire.gd) passent en bas de l'écran : pas sous la souris du test.
func _cacher_le_recit() -> void:
	var recit := root.get_node_or_null("Histoire")
	for calque: Node in recit.find_children("*", "CanvasLayer", true, false) if recit != null else []:
		calque.visible = false

func _barre() -> Array:
	return _perso.sorts.obtenir_barre()


func _rangee() -> Array:
	return _hud.panneau_talents._libres.get_children().filter(func(c: Node) -> bool: return c.get("id_sort") != null) \
		.map(func(c: Node) -> String: return c.id_sort)


func _bouton_de_la_rangee(sort: String) -> Control:
	for c: Node in _hud.panneau_talents._libres.get_children():
		if c.get("id_sort") == sort:
			return c
	return null


func _attendre_le_repos() -> void:
	for i in 600:
		if not _combat.en_action() and _appris.all(func(id: String) -> bool: return _combat.recharge_restante(id) == 0.0):
			break
		await physics_frame
	await _images()


func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouger(ou: Vector2) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.relative = Vector2(20, 20)
	_souris(evenement, ou)


func _clic(ou: Vector2, lequel := MOUSE_BUTTON_LEFT) -> void:
	_bouger(ou)
	for appui in [true, false]:
		var evenement := InputEventMouseButton.new()
		evenement.button_index = lequel
		evenement.pressed = appui
		_souris(evenement, ou)
		await _images(1)
	await _images()


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


func _physique(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await _images()


func _images(n := 3) -> void:
	for i in n:
		await process_frame
