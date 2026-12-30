extends SceneTree
## =============================================================================
## test_maitre_d_armes.gd — Les trois arbres enregistrés et le maître d'armes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_maitre_d_armes.gd
## Le clic sur le maître, dans le monde, et ceux dans la fenêtre sont de vrais
## évènements.

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Talents := preload("res://scripts/talents.gd")
const CHEMIN := "user://test_maitre_d_armes.json"
const MAITRE := "pnj_maitre_d_armes"
const FENETRES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(800, 600)]


## Tient la place du module de journal (debug_log.gd) et garde ses lignes.
class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "talents":
			lignes.append(message)


## Vrai : tous les talents agissent (« toutes_les_branches »). Faux : la tenue choisit la branche.
var _melange := false
var _echecs := 0
var _scene: Node
var _joueur: Node
var _perso: Personnage
var _talents: RefCounted
var _hud: CanvasLayer
var _corps: CharacterBody3D
var _roland: Node3D
var _journal := FauxJournal.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le maître d'armes ===")
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	_talents = _joueur.talents
	root.add_child(_journal)
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(_scene.find_child("Roland", true, false) == null and not Talents.s_enregistre(),
		"carte de jeu : pas de maître d'armes, rien ne s'enregistre")
	_scene.free()

	for melange: bool in [false, true]:
		_melange = melange
		Catalogue.choisir_reglages("jeu")  # la carte se relit en entier, sans ce que la fois d'avant a forcé
		print("\n### %s" % ("Toutes les branches agissent" if melange else "La tenue choisit la branche"))
		await _tester_l_essai()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_l_essai() -> void:
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_roland = _scene.get_node_or_null("Essais/MaitreDArmes/Roland")
	if _roland == null:
		_verifier(false, "Roland est dans la cour")
	else:
		root.get_node("Debug")._modules["log"] = _journal
		await _tester_sa_place()
		await _tester_loin_de_lui()
		await _tester_chez_lui()
		await _tester_les_trois_arbres()
		await _tester_la_fenetre()
		_tester_la_mort()
		_tester_les_tenues()
		_tester_l_autre_mort()
		_tester_la_sauvegarde()
		_tester_eteint()
	_scene.free()


func _ouvrir(chemin: String) -> void:
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	# Les deux règles sont jouées ; ce que la nouvelle ajoute : test_toutes_les_branches.gd.
	Catalogue.arbre_talents()["toutes_les_branches"] = _melange  # relu à chaque carte
	_hud = _scene.get_node("Hud")
	_corps = _scene.get_node("Player")
	_joueur.reinitialiser()
	await _images(5)


# --- Lui ----------------------------------------------------------------------

func _tester_sa_place() -> void:
	print("-- Sa place --")
	_verifier(_roland.icone_carte() == _hud.bouton_talents.ICONE and _roland.donnees["nom"] == "Roland, maître d'armes" and _roland.is_in_group("pnj_amicaux")
		and not _roland.is_in_group("ennemis"), "on peut lui parler, pas l'attaquer, et la carte montre l'icône des talents")
	var repos: String = _roland.donnees["animations"]["repos"]
	var realiste := Catalogue.systeme_actif("habitants_realistes")  # son épée est alors sculptée avec lui
	_verifier(_roland.lecteur.is_playing() and _roland.lecteur.current_animation == "pnj/" + repos
		and (realiste or _roland.modele_racine.find_child("Sword", true, false) != null),
		"épée en main, il bouge : %s" % _roland.lecteur.current_animation)
	await physics_frame
	var espace := _roland.get_world_3d().direct_space_state
	var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
		_roland.global_position + Vector3.UP * 3.0, _roland.global_position + Vector3.DOWN * 3.0, 1, [_roland.get_rid()]))
	_verifier(not sol.is_empty() and absf(sol["position"].y - _roland.global_position.y) < 0.1, "les pieds au sol, à l'air libre")
	var forme := CapsuleShape3D.new()
	forme.radius = 0.6
	forme.height = 1.6
	for cas in [["autour de lui", _roland.global_position], ["devant lui", _devant()]]:
		var requete := PhysicsShapeQueryParameters3D.new()
		requete.shape = forme
		requete.transform = Transform3D(Basis.IDENTITY, cas[1] + Vector3.UP * 1.0)
		requete.exclude = [_roland.get_rid(), _corps.get_rid()]
		var genants := espace.intersect_shape(requete).map(func(t: Dictionary) -> String: return str(t["collider"]))
		_verifier(genants.is_empty(), "%s, rien ne gêne %s" % [cas[0], genants])


func _tester_loin_de_lui() -> void:
	print("-- Loin de lui --")
	_poser(Vector3(0, 0.1, 0))
	_perso.gagner_niveaux(4)
	await _touche(KEY_N)
	for i in 3:
		await _clic(_centre(_case("vigueur")))
	await _clic(_centre(_case("pied_leger")))
	_verifier(_talents.rang("vigueur") == 3 and _talents.rang("pied_leger") == 1 and _talents.points_restants() == 1,
		"mettre un point est libre partout")
	_verifier(_talents.arbres == [["vigueur", "vigueur", "vigueur", "pied_leger"], [], []],
		"et s'enregistre dans l'arbre 1 : %s" % [_talents.arbres])
	_verifier(_bouton_d_arbre(1).text == "Arbre 1 (4)" and _bouton_d_arbre(1).button_pressed
		and _bouton_d_arbre(2).text == "Arbre 2 (0)" and not _bouton_d_arbre(2).button_pressed, "un bouton par arbre")
	_journal.lignes.clear()
	await _clic(_centre(_case("pied_leger")), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("pied_leger") == 1 and _message() == Talents.CHEZ_LE_MAITRE,
		"reprendre un point est refusé : « %s »" % _message())
	await _clic(_centre(_hud.panneau_talents._tout_reprendre))
	_verifier(_talents.points_mis() == 4 and _message() == Talents.CHEZ_LE_MAITRE, "« Tout reprendre » aussi")
	await _clic(_centre(_bouton_d_arbre(2)))
	_verifier(_talents.utilise == 0 and _bouton_d_arbre(1).button_pressed and not _bouton_d_arbre(2).button_pressed,
		"changer d'arbre aussi, et le bouton de l'arbre 1 reste enfoncé")
	_verifier(_journal.lignes == ["reprise refusée : pied_leger (Pied léger), " + Talents.CHEZ_LE_MAITRE,
		"tout reprendre refusé : " + Talents.CHEZ_LE_MAITRE, "changement refusé : arbre 2, " + Talents.CHEZ_LE_MAITRE],
		"journal : %s" % " | ".join(_journal.lignes))
	await _touche(KEY_N)


func _tester_chez_lui() -> void:
	print("-- Chez lui --")
	_poser(_devant())
	await _images(5)
	_journal.lignes.clear()
	await _clic_droit_sur(_roland)
	_verifier(_hud.panneau_ouvert == _hud.panneau_talents and _hud.panneau_talents.is_visible_in_tree()
		and _hud.panneau_talents._titre.text == "Talents — Roland",
		"un clic droit sur lui ouvre la fenêtre : « %s »" % _hud.panneau_talents._titre.text)
	_verifier(_journal.lignes == ["fenêtre ouverte chez %s : 4 points mis, 1 à placer" % MAITRE],
		"journal : %s" % " | ".join(_journal.lignes))
	await _clic(_centre(_case("pied_leger")), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("pied_leger") == 0 and _talents.points_restants() == 2
		and _talents.arbres[0] == ["vigueur", "vigueur", "vigueur"], "un point se reprend, l'arbre enregistré suit")
	await _clic(_centre(_case("vigueur")))
	_verifier(_talents.rang("vigueur") == 4 and _talents.points_restants() == 1, "et se met ailleurs")
	_poser(_roland.global_position + Vector3(-9, 0.1, -9))
	await _images(5)
	_verifier(_hud.panneau_ouvert == null and not _hud.panneau_talents.visible and not _talents.chez_le_maitre,
		"s'éloigner ferme la fenêtre")
	_verifier(not _talents.reprendre("vigueur") and not _talents.vider() and not _talents.utiliser(1),
		"et plus rien ne se change")
	_poser(_devant())
	await _touche(KEY_N)
	_verifier(_hud.panneau_talents._titre.text == "Talents" and not _talents.reprendre("vigueur"),
		"N ouvre la fenêtre ordinaire, même à côté de lui")
	await _touche(KEY_N)


func _tester_les_trois_arbres() -> void:
	print("-- Trois arbres --")
	_joueur.reinitialiser()
	_oublier_tout()
	_perso.gagner_niveaux(9)
	_talents.mettre("lancer_poignards")
	_talents.mettre("vigueur")
	_perso.sorts.deplacer_dans_barre(0, "lancer_poignards")
	var barre: Array = _barre()
	await _clic_droit_sur(_roland)
	_journal.lignes.clear()
	await _clic(_centre(_bouton_d_arbre(2)))
	_verifier(_talents.utilise == 1 and _talents.points_mis() == 0 and _talents.points_restants() == 10
		and not _perso.sorts.connait("lancer_poignards"), "l'arbre 2 est vide : 10 points à placer")
	_verifier(_journal.lignes == ["arbre changé : 2, 0 point mis, 10 à placer"], "journal : %s" % " | ".join(_journal.lignes))
	for i in 4:
		await _clic(_centre(_case("vigueur")))
	await _clic(_centre(_bouton_d_arbre(3)))
	await _clic(_centre(_case("vigueur")))
	await _clic(_centre(_bouton_d_arbre(1)))
	_verifier(_talents.arbres.map(func(a: Array) -> int: return a.size()) == [2, 4, 1],
		"les trois arbres : %s" % [_talents.arbres])
	_verifier(_talents.rang("vigueur") == 1 and _talents.rang("lancer_poignards") == 1 and _barre() == barre,
		"revenir à l'arbre 1 rend ses points et sa barre %s" % [_barre()])
	await _clic(_centre(_bouton_d_arbre(2)))
	_verifier(_talents.rang("vigueur") == 4 and _talents.points_mis() == 4, "et l'arbre 2 les siens")
	await _clic(_centre(_hud.panneau_talents._tout_reprendre))
	_verifier(_talents.arbres.map(func(a: Array) -> int: return a.size()) == [2, 0, 1],
		"« Tout reprendre » ne vide que l'arbre utilisé")
	_hud._fermer_tous_les_panneaux()


func _tester_la_fenetre() -> void:
	print("-- Tout tient dans la fenêtre --")
	_joueur.reinitialiser()
	_oublier_tout()
	_talents.relire_les_arbres({"utilise": 2, "arbres": [_tout_vigueur(), [], _tout_vigueur()]})
	_talents.remettre_l_arbre()
	var avant := root.size
	await _clic_droit_sur(_roland)
	for taille: Vector2i in FENETRES:
		root.size = taille
		await _images(3)
		var panneau: Panel = _hud.panneau_talents
		var cadre := panneau.get_global_rect()
		var dehors := panneau.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
			return c.is_visible_in_tree() and not cadre.grow(0.5).encloses(c.get_global_rect()))
		_verifier(dehors.is_empty() and panneau.visible, "%s : « %s » %s" % [taille, panneau._points.text,
			dehors.map(func(c: Control) -> String: return "%s %s" % [c.name, c.get_global_rect()])])
	root.size = avant
	await _images(3)
	_verifier(_hud.panneau_talents._points.text == "0 point à placer, 3 en attente",
		"l'arbre qui attend se voit : « %s »" % _hud.panneau_talents._points.text)
	_hud._fermer_tous_les_panneaux()


# --- Ce qui survit ------------------------------------------------------------

func _tester_la_mort() -> void:
	print("-- La mort --")
	_joueur.reinitialiser()
	_oublier_tout()
	_perso.gagner_niveaux(9)
	for id in ["vigueur", "lancer_poignards", "vigueur", "vigueur", "pied_leger"]:
		_talents.mettre(id)
	var arbres: Array = _talents.arbres.duplicate(true)
	_journal.lignes.clear()
	_joueur.reinitialiser()
	_verifier(_talents.arbres == arbres and _perso.obtenir_niveau() == 1, "l'arbre enregistré survit")
	var suite: Array = []
	for i in 6:
		suite.append([_talents.rang("vigueur"), _talents.rang("lancer_poignards"), _talents.rang("pied_leger"), _talents.points_restants()])
		_perso.gagner_niveaux(1)
	_verifier(suite == [[1, 0, 0, 0], [1, 1, 0, 0], [2, 1, 0, 0], [3, 1, 0, 0], [3, 1, 1, 0], [3, 1, 1, 1]],
		"un point par niveau, dans l'ordre où ils avaient été mis : %s" % [suite])
	_verifier("lancer_poignards" in _barre(), "les poignards appris reviennent dans la barre")
	_verifier(_journal.lignes.size() == 5 and _journal.lignes[0] == "arbre 1 remis : 1 de plus, 4 en attente"
		and _journal.lignes[4] == "arbre 1 remis : 1 de plus, 0 en attente", "journal : %s" % " | ".join(_journal.lignes))
	_joueur.reinitialiser()
	_perso.gagner_niveaux(59)
	_verifier(_talents.points_mis() == 5 and _talents.points_restants() == 55, "60 niveaux d'un coup : les 5 points d'un coup")


# Un point dont la tenue manque attend, sans retenir les suivants.
func _tester_les_tenues() -> void:
	print("-- La tenue qui manque --")
	_joueur.reinitialiser()
	_oublier_tout()
	_perso.gagner_niveaux(9)
	_joueur.inventaire.ajouter("robe_magicien")
	_joueur.equiper("torse", "robe_magicien")
	_talents.mettre("foudre")
	_talents.mettre("vigueur")
	_joueur.reinitialiser()
	_perso.gagner_niveaux(2)
	if _melange:
		_verifier(_talents.rang("foudre") == 1 and _talents.rang("vigueur") == 1 and _talents.points_en_attente() == 0,
			"sans la robe, la foudre revient aussi")
	else:
		_verifier(_talents.rang("foudre") == 0 and _talents.rang("vigueur") == 1 and _talents.points_restants() == 2
			and _talents.points_en_attente() == 1, "sans la robe, la foudre attend et Vigueur passe devant")
	_joueur.inventaire.ajouter("robe_magicien")
	_joueur.equiper("torse", "robe_magicien")
	_verifier(_talents.rang("foudre") == 1 and "foudre" in _barre() and _talents.points_en_attente() == 0,
		"la robe remise : la foudre revient toute seule")


# Le réglage où la mort ne reprend que les niveaux.
func _tester_l_autre_mort() -> void:
	print("-- La mort qui reprend les niveaux --")
	_joueur.reinitialiser()
	_oublier_tout()
	_perso.gagner_niveaux(3)
	for i in 4:
		_talents.mettre("vigueur")
	_perso.perdre_les_niveaux()
	_talents.perdre_les_points()
	_verifier(_talents.rang("vigueur") == 1 and _talents.points_restants() == 0 and _talents.points_en_attente() == 3,
		"niveau 1 : un point remis, trois en attente")


func _tester_la_sauvegarde() -> void:
	print("-- Le fichier --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: String = sauvegarde.chemin
	var actif: bool = sauvegarde.actif
	sauvegarde.chemin = CHEMIN
	_joueur.reinitialiser()
	_oublier_tout()
	_perso.gagner_niveaux(9)
	_talents.mettre("vigueur")
	_talents.chez_le_maitre = true
	_talents.utiliser(2)
	_talents.chez_le_maitre = false
	for i in 3:
		_talents.mettre("vigueur")
	_talents.mettre("pied_leger")
	var arbres: Array = _talents.arbres.duplicate(true)
	var points: Dictionary = _talents.vers_dictionnaire()
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	_tout_oublier(sauvegarde)
	_verifier(_talents.arbres == [[], [], []], "quitter la carte n'en laisse rien en mémoire")
	sauvegarde.demarrer()
	_verifier(_talents.arbres == arbres and _talents.utilise == 2 and _talents.vers_dictionnaire() == points,
		"relus : arbre %d, %s" % [_talents.utilise + 1, _talents.arbres])

	# La vraie mort : la partie écrite est neuve, le compte reste.
	sauvegarde.actif = true
	_verifier(sauvegarde.perdre_la_partie(Vector3.ZERO), "tout est perdu à la mort")
	_tout_oublier(sauvegarde)
	sauvegarde.demarrer()
	_verifier(_perso.obtenir_niveau() == 1 and _talents.arbres == arbres and _talents.utilise == 2
		and _talents.rang("vigueur") == 1 and _talents.points_en_attente() == 3,
		"relancé après la mort : niveau %d, l'arbre 3 revient (%d mis, %d en attente)" % [
			_perso.obtenir_niveau(), _talents.points_mis(), _talents.points_en_attente()])

	var texte := FileAccess.get_file_as_string(CHEMIN)
	var contenu: Dictionary = JSON.parse_string(texte)
	contenu.erase("partie")
	_ecrire(JSON.stringify(contenu))
	_tout_oublier(sauvegarde)
	sauvegarde.demarrer()
	_verifier(_talents.arbres == arbres and _talents.points_mis() == 1, "sans partie dans le fichier : les arbres aussi")

	for abime in ["?", {"arbres": 3, "utilise": "?"}, {"arbres": [["inconnu", 4, null], "x"], "utilise": 99.0},
			{"arbres": [[], [], [], ["vigueur"]], "utilise": -5}]:
		_talents.relire_les_arbres(abime if abime is Dictionary else {})
		_talents.remettre_l_arbre()
		contenu["compte"] = {"talents": abime}
		_ecrire(JSON.stringify(contenu))
		_tout_oublier(sauvegarde)
		sauvegarde.demarrer()
		_verifier(_talents.arbres == [[], [], []] and _talents.utilise in [0, 2], "abîmé %s : trois arbres vides" % [abime])
	_talents.talent("geant")["pret"] = false  # tous sont faits : le temps du test
	_talents.relire_les_arbres({"arbres": [["vigueur", "vigueur", "vigueur", "vigueur", "vigueur", "geant"]]})
	_talents.talent("geant")["pret"] = true
	_verifier(_talents.arbres[0].size() == 4, "trop de rangs, ou un talent « Bientôt » : oubliés")

	sauvegarde.actif = actif
	sauvegarde._minuterie.stop()
	sauvegarde.chemin = ancien
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file()):
			DirAccess.remove_absolute("user://" + fichier)
	_joueur.reinitialiser()
	_oublier_tout()


func _tester_eteint() -> void:
	print("-- Système éteint --")
	Catalogue.forcer_systeme("maitre_d_armes", false)
	var coin: Node3D = load("res://scenes/maitre_d_armes.tscn").instantiate()
	root.add_child(coin)
	_verifier(coin.get_child_count() == 0, "ni maître, ni mannequins")
	coin.free()
	_verifier(_talents.mettre("vigueur") and _talents.reprendre("vigueur") and _talents.arbres == [[], [], []],
		"les points se reprennent partout, rien ne s'enregistre")
	Catalogue.forcer_systeme("maitre_d_armes", true)


# --- Outils -------------------------------------------------------------------

func _devant() -> Vector3:
	return _roland.global_position + _roland.global_basis.z * 2.5 + Vector3.UP * 0.1


func _poser(ou: Vector3) -> void:
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _oublier_tout() -> void:
	_talents.relire_les_arbres({})
	_talents.perdre_les_points()


# Comme en quittant la carte.
func _tout_oublier(sauvegarde: Node) -> void:
	sauvegarde._lire_compte({})
	_joueur.reinitialiser()


func _ecrire(texte: String) -> void:
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string(texte)
	fichier.close()


func _tout_vigueur() -> Array:
	return ["vigueur", "vigueur", "vigueur", "vigueur"]


func _barre() -> Array:
	return _perso.sorts.obtenir_barre()


func _case(id: String) -> Button:
	return BancTalents.case(_hud.panneau_talents, id)


func _bouton_d_arbre(numero: int) -> Button:
	return _hud.panneau_talents.find_child("Arbre_%d" % numero, true, false)


func _message() -> String:
	return _hud.panneau_talents._message.text


func _centre(controle: Control) -> Vector2:
	return controle.get_global_rect().get_center()


# Le joueur devant lui et la caméra vers lui, puis un clic droit bref.
func _clic_droit_sur(pnj: Node3D) -> void:
	_poser(_devant())
	var pivot: Node3D = _corps.get_node("CameraPivot")
	var vers := pnj.global_position - _corps.global_position
	pivot.rotation.y = atan2(-vers.x, -vers.z)
	pivot.aligner_le_heros()
	await _images(10)
	await _clic(root.get_camera_3d().unproject_position(pnj.global_position + Vector3.UP * 1.6), MOUSE_BUTTON_RIGHT)


func _clic(ou: Vector2, lequel := MOUSE_BUTTON_LEFT) -> void:
	var evenements: Array = [InputEventMouseMotion.new()]
	for appui in [true, false]:
		var bouton := InputEventMouseButton.new()
		bouton.button_index = lequel
		bouton.pressed = appui
		evenements.append(bouton)
	for evenement: InputEventMouse in evenements:
		evenement.position = ou
		evenement.global_position = ou
		root.push_input(evenement, true)
	await _images(3)


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images(3)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
