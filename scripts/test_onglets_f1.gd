extends SceneTree
## =============================================================================
## test_onglets_f1.gd — F1 rangé : rien de perdu, tout a sa place, un seul rechargement
## =============================================================================
##   godot --headless --path . -s res://scripts/test_onglets_f1.gd

const Cartes := preload("res://scripts/cartes.gd")
const Onglets := preload("res://scripts/onglets_f1.gd")
const Lancer := preload("res://scripts/onglet_lancer.gd")
const Fiches := preload("res://scripts/fiches_essais.gd")
const Reglages := preload("res://scripts/reglages_image.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const FICHIER := "user://essai_onglets_f1.cfg"
const SANS_PLACE := "%s n'a pas d'onglet dans F1. Dans sa fiche (scripts/bdd/data/fiches_essais/), écris \"f1\": \"onglet/groupe\", par exemple " \
	+ "\"f1\": \"combat/armes\". Les onglets et les groupes : scripts/bdd/data/panneau_f1.json"

var _echecs := 0
var _panneau: Node
var _onglets: Onglets


func _initialize() -> void:
	# Une erreur de script arrête _lancer() sans fermer Godot : sans ceci, il tournerait sans fin.
	create_timer(400.0, true, false, true).timeout.connect(func() -> void:
		print("  [ECHEC] pas fini en 400 s : une erreur de script plus haut ?")
		quit(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n := 5) -> void:
	for i in n:
		await process_frame


func _attendre_la_carte(avant: Node) -> void:
	for i in 1200:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(20)
	_panneau = current_scene.get_node_or_null("Essais/PanneauF1")
	_onglets = _panneau._onglets if _panneau != null else null


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _attendre_la_carte(avant)


# Le nom de chaque bouton et de chaque case sous [param noeud].
func _noms(noeud: Node) -> Array:
	var noms := [String(noeud.name)] if noeud is BaseButton else []
	for enfant in noeud.get_children():
		noms.append_array(_noms(enfant))
	return noms


func _lancer() -> void:
	DirAccess.remove_absolute(FICHIER)
	ThemeInterface.chemin_reglages = FICHIER
	Reglages.chemin_reglages = FICHIER
	root.get_node("Sauvegarde").actif = false

	print("\n-- Rien de perdu --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme(Lancer.SYSTEME, false)
	await _ouvrir("essai")
	_verifier(_onglets == null, "témoin : sans le système, l'ancienne colonne")
	var avant := _noms(_panneau)
	Catalogue.forcer_systeme(Lancer.SYSTEME, true)
	await _ouvrir("essai")
	_verifier(_onglets._entrees.all(func(e: Dictionary) -> bool: return e["sorte"] == "rangee"), "fermé : ni fiche lue, ni case construite")
	_panneau.basculer()
	await _images()
	var apres: Array = _onglets.noms_des_cases()
	for entree: Dictionary in _onglets._entrees:
		if entree["sorte"] == "rangee":
			apres.append_array(_noms(entree["noeud"]))
	var perdus := avant.filter(func(nom: String) -> bool: return nom not in apres)
	_verifier(avant.size() > 200 and perdus.is_empty(), "les %d boutons et cases d'avant sont tous là %s" % [avant.size(), perdus])

	print("\n-- Chacun a sa place --")
	for entree: Dictionary in _onglets._entrees:
		if not Onglets.place_connue(entree["place"]) or entree["place"] == Onglets.A_RANGER:
			_verifier(false, SANS_PLACE % ("« %s »" % (entree["technique"] if entree["technique"] != "" else entree["cle"])))
	var ids := Fiches.lire().map(func(f: Dictionary) -> String: return f["id"])
	for place: String in Onglets.table()["fiches"]:
		_verifier(Onglets.place_connue(place), "« %s » est un groupe" % place)
		var inconnues: Array = Onglets.table()["fiches"][place].filter(func(id: String) -> bool: return id not in ids)
		if not inconnues.is_empty():
			_verifier(false, "%s : fiches inconnues %s" % [place, inconnues])
	_verifier(Onglets.place_de_la_fiche({"id": "nouvelle", "f1": "combat/armes"}) == "combat/armes" and Onglets.place_de_la_fiche({"id": "nouvelle"}) == "",
		"une fiche nouvelle dit elle-même sa place")
	_verifier(_onglets._colonne.get_child_count() <= 11, "%d onglets" % _onglets._colonne.get_child_count())

	print("\n-- Un onglet à la fois --")
	_onglets.choisir("combat")
	await _images()
	_verifier(_onglets.find_child("Systeme_combats_dynamiques", true, false) != null and _onglets.find_child("Systeme_ciel_spatial", true, false) == null
		and not _onglets.lancer.visible, "« Combat et sorts » montre les siens seulement")
	_verifier((_onglets.find_child("Chiffres_100", true, false) as Button).is_visible_in_tree(), "la taille des chiffres y est, et agit tout de suite")
	_touche(KEY_PAGEDOWN)
	await _images()
	_verifier(_onglets._onglet == "ennemis" and Lancer.onglet_garde() == "ennemis", "Page bas : l'onglet suivant, retenu")
	for taille: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1017), Vector2i(2560, 1440)]:
		root.size = taille
		await _images()
		var cadre: Rect2 = (_onglets.get_parent() as Control).get_global_rect()
		_verifier(root.get_visible_rect().encloses(cadre) and _onglets._defilement.size.y > 350.0, "%s : la fenêtre tient à l'écran %s" % [taille, cadre])

	print("\n-- Chercher partout --")
	for mot: String in ["planeur", "planneur"]:
		_onglets.lancer.recherche.text = mot
		_onglets.lancer.filtrer()
		_onglets._montrer()
		await _images()
		_verifier(_onglets.find_child("Systeme_planeur", true, false) != null, "« %s » trouve le planeur, depuis un autre onglet" % mot)
	_onglets.lancer.recherche.text = "vague"
	_onglets.lancer.filtrer()
	_onglets._montrer()
	await _images()
	_verifier((_onglets._colonne.get_node("Onglet_tout") as Button).button_pressed and not (_onglets._colonne.get_node("Onglet_ennemis") as Button).button_pressed,
		"pendant une recherche, « Tout » est allumé")
	_verifier(_onglets.lancer.visible and _onglets.find_child("Systeme_vagues", true, false) != null, "« vague » : ce qui se lance et ce qui se règle")
	_onglets.choisir("tout")
	await _images()
	_verifier(_onglets.lancer.recherche.text == "" and _onglets._page.get_child_count() > 25, "« Tout » : %d groupes, repliés" % _onglets._page.get_child_count())

	var chat: Node = get_first_node_in_group("terminal")
	_verifier(chat._historique.modulate.a == 0.0, "F1 ouvert : les messages du chat ne passent plus par-dessus")
	_panneau.basculer()
	_verifier(chat._historique.modulate.a == 1.0, "F1 fermé : ils reviennent")
	_panneau.basculer()
	await _images()

	print("\n-- Favoris, modifiés par moi --")
	_onglets.epingler("systeme:nage")
	SecousseCamera.force_choisie = 0.0
	_onglets.choisir("essais")
	await _images()
	_verifier(_onglets.find_child("Systeme_nage", true, false) != null, "l'épinglé est dans « Essais en cours »")
	var modifies: Array = _onglets._modifiees()
	_verifier(modifies.size() == 1 and modifies[0]["maintenant"] == "Aucune" and modifies[0]["au_depart"] == "Normale", "la secousse est dans « Modifiés par moi » %s" % [modifies.map(func(e: Dictionary) -> String: return e["nom"])])
	modifies[0]["revenir"].call()
	_verifier(SecousseCamera.force_choisie == 1.0 and _onglets._modifiees().is_empty(), "« Revenir » remet la valeur de départ")

	print("\n-- Plusieurs choix, un seul rechargement --")
	_onglets.choisir("heros")
	await _images()
	(_onglets.find_child("Systeme_nage", true, false) as CheckBox).button_pressed = false
	_verifier(_onglets._barre.visible and Catalogue.systeme_actif("nage"), "décoché : il attend « Appliquer »")
	(_onglets.find_child("Systeme_nage", true, false) as CheckBox).button_pressed = true
	_verifier(not _onglets._barre.visible, "recoché : plus rien à appliquer")
	_onglets.demander_par_nom("Systeme_nage", false)
	_onglets.demander_par_nom("Systeme_planeur", false)
	_onglets.demander_par_nom("Reglage_vitesse_joueur", false)
	_verifier("3 choix" in _onglets._attente.text, _onglets._attente.text)
	var scene := current_scene
	_onglets.appliquer()
	await _attendre_la_carte(scene)
	_verifier(current_scene != scene and not Catalogue.systeme_actif("nage") and not Catalogue.systeme_actif("planeur")
		and Catalogue.est_ecarte("reglages.json", "vitesse_joueur"), "les trois sont appliqués, la carte rechargée")
	_panneau.basculer()
	await _images()
	_verifier(_onglets._onglet == "heros" and _onglets._modifiees().size() == 3, "F1 se rouvre sur le même onglet ; les trois sont « modifiés »")
	Catalogue.revenir_aux_differences()

	print("\n-- Jeanzantest --")
	await _ouvrir("jeanzantest")
	_verifier(_onglets == null and _panneau.find_child("Systeme_bois", true, false) != null, "son panneau reste une seule colonne")
	DirAccess.remove_absolute(FICHIER)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _touche(code: Key) -> void:
	var touche := InputEventKey.new()
	touche.keycode = code
	touche.physical_keycode = code
	touche.pressed = true
	root.push_input(touche)
