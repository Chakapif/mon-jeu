extends SceneTree
## =============================================================================
## test_poser_un_sort.gd — Mettre un sort appris dans la case voulue de la barre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_poser_un_sort.gd
## Carte d'essai, fenêtre des talents ouverte, vrais clics et vraies touches : glisser,
## survoler et presser 1 à 6, clic droit puis clic. Barre pleine, sort de départ remplacé,
## case vidée, partie relue. Avec une fenêtre et `-- --image=/chemin.png` : l'écran.

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const CHEMIN := "user://test_poser_un_sort.json"
## Le sort à ranger : il s'apprend quand la barre est déjà pleine.
const SORT := "fleche_explosive"


class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "sorts":
			lignes.append(message)

	func chemin_a_cote(_debut: String, _fin: String) -> String:
		return ""


var _echecs := 0
var _joueur: Node
var _perso: Personnage
var _hud: CanvasLayer
var _journal := FauxJournal.new()
var _demandes: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.size = Vector2i(1920, 1017)
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	Catalogue.choisir_reglages("essai")
	_joueur.reinitialiser()
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	_hud = scene.get_node("Hud")
	_hud.sort_demande.connect(func(i: int) -> void: _demandes.append(i))
	BancTalents.savoir(_joueur)  # une barre à remplir ; ce qui s'apprend : test_arbre_entier.gd
	_perso.gagner_niveaux(59)
	await _images()
	await _touche(KEY_N)
	await _barre_pleine()
	await _glisser_une_case()
	await _survoler()
	await _clic_droit()
	await _sort_de_depart()
	await _vider_une_case()
	await _rater()
	await _rendre_le_point()
	await _tailles()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await _photographier(argument.trim_prefix("--image="))
	await _partie_relue()
	root.get_node("Debug")._modules.erase("log")
	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Les essais ---------------------------------------------------------------

func _barre_pleine() -> void:
	print("-- Un sort appris, la barre déjà pleine --")
	var t: RefCounted = _joueur.talents
	for passe in 2:
		for talent: Dictionary in t.talents("elfe") + t.talents("tous"):
			while _barre().has("") and talent["id"] != SORT and t.mettre(talent["id"]):
				pass
	for talent: Dictionary in t.talents("elfe"):
		while t.refus(SORT) != "" and not talent.has("debloque") and t.mettre(talent["id"]):
			pass
	await _images()
	_verifier(not _barre().has("") and t.refus(SORT) == "", "barre pleine, le sort peut s'apprendre %s" % [_barre()])
	var avant := _barre()
	_journal.lignes.clear()
	await _clic(_centre(_case(SORT)))
	_verifier(_perso.sorts.connait(SORT) and _barre() == avant, "appris, rien ne bouge dans la barre")
	_verifier("barre est pleine" in _message() and "1 à 6" in _message(), "la fenêtre dit quoi faire : « %s »" % _message())
	_verifier(_journal.lignes == ["sans case : %s, barre pleine" % SORT], "au journal %s" % [_journal.lignes])
	var claire := false
	for i in 30:
		await process_frame
		claire = claire or _hud.emplacements_sorts[0].self_modulate.r > 1.05
	_verifier(claire, "la barre clignote")
	await create_timer(1.2).timeout
	_verifier(_hud.emplacements_sorts.all(func(e: Control) -> bool: return e.self_modulate == Color.WHITE), "une fois, puis plus rien")
	var bulle: String = _case(SORT)._get_tooltip(Vector2.ZERO)
	_verifier("rendre le point\nGlisse-le dans ta barre, ou survole-le et appuie sur 1 à 6" in bulle, "sa bulle : %s" % bulle.replace("\n", " / "))
	_verifier(_libres() == [SORT], "il attend dans la rangée au-dessus de la barre %s" % [_libres()])


func _glisser_une_case() -> void:
	print("-- Glisser jusqu'à la case 6 --")
	var avant := _barre()
	_journal.lignes.clear()
	await _glisser(_centre(_case(SORT)), _centre(_hud.emplacements_sorts[5]))
	_verifier(_barre() == avant.slice(0, 5) + [SORT], "il y est, les autres n'ont pas bougé %s" % [_barre()])
	_verifier(_perso.sorts.connait(avant[5]) and _libres() == [avant[5]], "%s quitte la barre, reste appris, se reprend dans la rangée" % avant[5])
	_verifier("quitte la barre" in _message() and "case 6" in _message(), "« %s »" % _message())
	_verifier(_journal.lignes == ["posé : %s, case 6, à la place de %s (glissé)" % [SORT, avant[5]]], "au journal %s" % [_journal.lignes])


func _survoler() -> void:
	print("-- Survoler et presser une touche --")
	var avant := _barre()
	_bouger(_centre(_case(SORT)), 0)
	await _images()
	_demandes.clear()
	_journal.lignes.clear()
	await _touche(KEY_3)
	_verifier(_barre()[2] == SORT and _barre()[5] == avant[2], "3 : il va en case 3, les deux s'échangent %s" % [_barre()])
	_verifier(_demandes.is_empty(), "rien n'est lancé %s" % [_demandes])
	_verifier(_journal.lignes == ["posé : %s, case 3, à la place de %s, vient de la case 6 (touche)" % [SORT, avant[2]]], "au journal %s" % [_journal.lignes])
	await _touche(KEY_6)
	_verifier(_barre() == avant and _demandes.is_empty(), "6 : il revient")
	_bouger(_centre(_case("econome")), 0)
	await _images()
	await _touche(KEY_6)
	_verifier(_barre() == avant and _demandes == [5], "sur un talent qui n'est pas un sort, la touche lance comme avant %s" % [_demandes])
	_bouger(Vector2(5, 500), 0)
	await _images()


func _clic_droit() -> void:
	print("-- Clic droit, puis la case --")
	var avant := _barre()
	_demandes.clear()
	await _clic(_centre(_case(SORT)), MOUSE_BUTTON_RIGHT)
	_verifier(_hud.emplacements_sorts.all(_brille) and "clique la case" in _message(), "les cases s'éclairent : « %s »" % _message())
	await _touche(KEY_ESCAPE)
	_verifier(not _hud.emplacements_sorts.any(_brille) and _hud.panneau_talents.visible and _barre() == avant, "Échap annule, la fenêtre reste")
	await _clic(_centre(_case(SORT)), MOUSE_BUTTON_RIGHT)
	await _clic(_centre(_hud.emplacements_sorts[0]))
	_verifier(_barre()[0] == SORT and _barre()[5] == avant[0] and _demandes.is_empty(), "la case 1 cliquée le reçoit, rien ne part %s" % [_barre()])
	_verifier(not _hud.emplacements_sorts.any(_brille), "les cases s'éteignent")
	await _clic(_centre(_case(SORT)), MOUSE_BUTTON_RIGHT)
	await _clic(Vector2(5, 500))
	_verifier(_barre()[0] == SORT and not _hud.emplacements_sorts.any(_brille), "cliqué à côté : annulé")


# Il n'a pas de talent : sans la rangée, il ne reviendrait jamais.
func _sort_de_depart() -> void:
	print("-- Un sort de départ remplacé --")
	await _touche(KEY_N)  # fenêtre fermée : la rangée au-dessus de la barre reste
	var recit := root.get_node_or_null("Histoire")  # ses phrases passent en bas, pas sous la souris du test
	for calque: Node in recit.find_children("*", "CanvasLayer", true, false) if recit != null else []:
		calque.visible = false
	_verifier(not _hud.panneau_talents.visible and _hud.panneau_talents._rangee.is_visible_in_tree(), "fenêtre fermée, la rangée se voit")
	var dehors: String = _libres()[0]
	var case := _barre().find("blocage")
	_verifier(case >= 0, "le bouclier est dans la barre")
	await _glisser(_centre(_libre(dehors)), _centre(_hud.emplacements_sorts[case]))
	_verifier(_barre()[case] == dehors and _libres() == ["blocage"], "%s prend sa case, il passe dans la rangée" % dehors)
	_bouger(_centre(_libre("blocage")), 0)
	await _images()
	await _touche(KEY_1 + case)
	_verifier(_barre()[case] == "blocage" and _libres() == [dehors], "survolé, touche %d : il revient" % (case + 1))
	_bouger(Vector2(5, 500), 0)
	await _touche(KEY_N)


func _vider_une_case() -> void:
	print("-- Vider une case --")
	var sort: String = _barre()[3]
	_demandes.clear()
	await _touche(KEY_N)
	await _clic(_centre(_hud.emplacements_sorts[3]), MOUSE_BUTTON_RIGHT)
	_verifier(_barre()[3] == sort and _demandes.is_empty(), "fenêtre fermée : un clic droit de travers ne vide rien")
	await _touche(KEY_N)
	_journal.lignes.clear()
	await _clic(_centre(_hud.emplacements_sorts[3]), MOUSE_BUTTON_RIGHT)
	_verifier(_barre()[3] == "" and _perso.sorts.connait(sort) and sort in _libres(), "fenêtre ouverte : la case 4 est vide, %s reste appris" % sort)
	_verifier(_journal.lignes == ["case 4 vidée : " + sort], "au journal %s" % [_journal.lignes])
	_joueur.talents.mettre("econome")
	_verifier(_barre()[3] == "", "un point ailleurs ne la remplit pas")
	var nouveau := ""
	for talent: Dictionary in _joueur.talents.talents("tous") + _joueur.talents.talents("elfe"):
		if nouveau == "" and talent.has("debloque") and _joueur.talents.rang(talent["id"]) == 0 and _joueur.talents.refus(talent["id"]) == "":
			nouveau = talent["id"]
	_verifier(nouveau != "", "il reste un sort à apprendre : " + nouveau)
	await _clic(_centre(_case(nouveau)))
	_verifier(_barre()[3] == _joueur.talents.talent(nouveau)["debloque"] and "case 4" in _message(), "un nouveau sort prend la case vide : « %s »" % _message())
	await _clic(_centre(_hud.emplacements_sorts[3]), MOUSE_BUTTON_RIGHT)


func _rater() -> void:
	print("-- Un glissement raté --")
	var avant := _barre()
	_journal.lignes.clear()
	await _glisser(_centre(_case(SORT)), Vector2(5, 500))
	_verifier(_barre() == avant and _journal.lignes == ["glissement raté : %s, lâché hors de la barre" % SORT], "à côté %s" % [_journal.lignes])
	_journal.lignes.clear()
	await _glisser(_centre(_hud.emplacements_sorts[0]), Vector2(5, 500))
	_verifier(_barre() == avant and _journal.lignes.size() == 1, "depuis la barre aussi %s" % [_journal.lignes])
	_journal.lignes.clear()
	await _glisser(_centre(_case("foudre")), _centre(_hud.emplacements_sorts[1]))
	_verifier(_barre() == avant and _journal.lignes == ["glissement raté : foudre, pas encore appris"], "pas appris %s" % [_journal.lignes])


func _rendre_le_point() -> void:
	print("-- Un second clic rend le point --")
	var avant := _barre()
	var t: RefCounted = _joueur.talents
	var points: int = t.points_restants()
	OS.delay_msec(500)  # le double clic se mesure en temps réel
	_hud.get_parent().get_node("Player/Regeneration").avancer_temps(30.0)  # la carte vient de s'ouvrir : il se croit au combat
	var refus: String = t.refus_de_reprise(SORT)
	await _clic(_centre(_case(SORT)))
	_verifier(t.rang(SORT) == 0 and t.points_restants() == points + 1 and not _barre().has(SORT),
		"rendu, il quitte la barre %s (rang %d, refus « %s », « %s »)" % [_barre(), t.rang(SORT), refus, _message()])
	await _clic(_centre(_case(SORT)))
	_verifier(t.rang(SORT) == 1 and _barre() == avant, "repris, il retrouve sa case %s" % [_barre()])
	await _clic(_centre(_case(SORT)))
	_verifier(t.rang(SORT) == 1, "un double clic ne le rend pas")


func _tailles() -> void:
	print("-- La fenêtre laisse voir la barre --")
	for taille: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(2560, 1080), Vector2i(1920, 1017)]:
		root.size = taille
		await _images()
		var fenetre: Rect2 = _hud.panneau_talents.get_global_rect()
		var rangee: Control = _hud.panneau_talents._rangee
		var dessus: Rect2 = rangee.get_global_rect()
		_verifier(not _hud.emplacements_sorts.any(func(e: Control) -> bool: return fenetre.intersects(e.get_global_rect())),
			"%s : aucune case couverte par la fenêtre" % taille)
		_verifier(not rangee.visible or (dessus.end.y <= _hud.barre_sorts.get_global_rect().position.y
			and _hud.get_node("Racine").get_global_rect().encloses(dessus)),
			"%s : la rangée des sorts sans case tient à l'écran, au-dessus de la barre %s dans %s, barre %s" % [taille, dessus,
				_hud.get_node("Racine").get_global_rect(), _hud.barre_sorts.get_global_rect()])


func _partie_relue() -> void:
	print("-- Partie quittée puis relue --")
	var avant := _barre()
	var libres := _libres()
	var auto: Node = root.get_node("Sauvegarde")
	var ancien: String = auto.chemin
	auto.chemin = CHEMIN
	_verifier(avant.has("") and auto.sauvegarder(Vector3.ZERO, _joueur), "enregistrée avec une case vide %s" % [avant])
	for fois in 2:
		_joueur.reinitialiser()
		_verifier(auto.charger(_joueur)["reussite"] and _barre() == avant, "relue, fois %d : la même barre, la case vide aussi %s" % [fois + 1, _barre()])
		auto.sauvegarder(Vector3.ZERO, _joueur)
	await _images()
	_verifier(_libres().size() == libres.size(), "les mêmes sorts sans case")
	auto.chemin = ancien
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


func _photographier(chemin: String) -> void:
	await _clic(_centre(_case(SORT)), MOUSE_BUTTON_RIGHT)
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(chemin)
	await _touche(KEY_ESCAPE)


# --- Outils -------------------------------------------------------------------

func _barre() -> Array:
	return _perso.sorts.obtenir_barre()


func _message() -> String:
	return _hud.panneau_talents._message.text


func _case(id: String) -> Button:
	return BancTalents.case(_hud.panneau_talents, id)


func _libre(id: String) -> Button:
	return _hud.panneau_talents._libres.get_children().filter(func(c: Node) -> bool: return c.get("id_sort") == id)[0]


func _libres() -> Array:
	return _hud.panneau_talents._libres.get_children().slice(1).map(func(c: Button) -> String: return c.id_sort)


func _brille(case: Control) -> bool:
	var lisere := case.get_node_or_null("Lisere") as Panel
	return lisere != null and lisere.visible


func _centre(controle: Control) -> Vector2:
	return controle.get_global_rect().get_center()


func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouton(ou: Vector2, appui: bool, lequel := MOUSE_BUTTON_LEFT) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = lequel
	evenement.pressed = appui
	_souris(evenement, ou)


func _bouger(ou: Vector2, masque: int) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.button_mask = masque
	evenement.relative = Vector2(20, 20)
	_souris(evenement, ou)


func _clic(ou: Vector2, lequel := MOUSE_BUTTON_LEFT) -> void:
	_bouger(ou, 0)
	_bouton(ou, true, lequel)
	_bouton(ou, false, lequel)
	await _images()


func _glisser(de: Vector2, vers: Vector2) -> void:
	_bouger(de, 0)
	_bouton(de, true)
	_bouger(de + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
	_bouger(vers, MOUSE_BUTTON_MASK_LEFT)
	_bouton(vers, false)
	await _images()


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


func _images() -> void:
	for i in 3:
		await process_frame
