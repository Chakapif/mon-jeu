extends SceneTree
## =============================================================================
## test_siege_outils.gd — Au grand siège, les outils de la carte d'essai : liste, F1, chat, /immortel
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_outils.gd
## N'écrit aucune partie. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const MOMENTS := ["attente", "echelles", "belier", "breche", "herse", "porte", "charge", "petite_charge", "crete_vide"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = appui
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	for i in 3:
		await process_frame


func _attendre_la_carte(avant: Node) -> void:
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(120)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	await _attendre_la_carte(null)
	var nuit: Node3D = current_scene.nuit
	var chat: Node = get_first_node_in_group("terminal")
	var joueur: Node = root.get_node("Joueur")

	# Un lieu de la carte d'essai, allumé là-bas, vient ici aussi s'il n'est pas éteint dans
	# mondes/grand_siege/systemes.json : ses places sont celles de l'autre carte.
	var venus := current_scene.get_children().filter(func(n: Node) -> bool:
		return n.get_script() != null and n.get_script().resource_path.begins_with("res://scripts/lieux/")).map(func(n: Node) -> String: return n.name)
	_verifier(venus.is_empty(), "aucun lieu de la carte d'essai au siège %s" % [venus])
	_verifier(not current_scene.has_node("Necromanciens"), "ni nécromancien, qui vient dans les vagues")

	print("-- La liste à tester --")
	var panneau: Node = current_scene.get_node("PanneauEssais")
	var lignes: Array = panneau.liste.lignes
	_verifier(panneau.liste.erreurs.is_empty(), "elle se lit sans faute %s" % [panneau.liste.erreurs])
	_verifier(lignes.size() == 12 and lignes.all(func(l: Dictionary) -> bool: return l["id"].begins_with("siege_")), "ses lignes sont celles du siège : %d" % lignes.size())
	if not panneau.est_ouvert():
		await _touche(KEY_F2)
	_verifier(panneau.est_ouvert() and panneau._cadre.get_global_rect().size.x > 100.0, "F2 la montre")
	_verifier(not current_scene.get_node("Minimap/ZoneMinimap/Cadre").is_visible_in_tree(), "sans la minimap, qui montrerait l'autre pays")
	for ligne: Dictionary in lignes:
		if not ligne["commande"].begins_with("/nuit"):
			continue
		var moment: String = ligne["commande"].get_slice(" ", 1)
		var bouton: Button = panneau._contenu.get_node(NodePath(ligne["id"] + "/Aller"))
		bouton.pressed.emit()
		await _images(30)
		var voulu: Dictionary = nuit.reglages["moments"][moment]
		var ou := Vector3(voulu["ou"][0], voulu["ou"][1], voulu["ou"][2])
		var lui: CharacterBody3D = current_scene.get_node("Player")
		_verifier(moment in MOMENTS and absf(nuit.heure - float(voulu["heure"])) < 2.0 and lui.global_position.distance_to(ou) < 3.0 and nuit.en_cours(),
			"« Y aller » : %s, à %d:%02d, le héros en %s" % [moment, int(nuit.heure) / 60, int(nuit.heure) % 60, lui.global_position.round()])
	_verifier(not nuit.vraie_mort(), "une nuit d'essai ne coûte pas la partie")

	print("-- Le chat --")
	_verifier("belier" in chat.lancer("/nuit nimporte", "test"), "un moment inconnu : il dit lesquels existent")
	_verifier("/nuit" in chat.lancer("/aide combats", "test"), "/aide connaît /nuit")
	chat.ouvrir()
	await process_frame
	var heure: float = nuit.heure
	for i in 60:
		await process_frame
	_verifier(chat.est_ouvert() and paused and nuit.heure == heure, "écrire arrête la nuit")
	chat.fermer()
	await _images(5)
	_verifier(not paused and nuit.heure > heure, "elle repart ensuite")
	chat.lancer("/nuit belier", "test")
	await _images(60)
	var dit: String = chat.lancer("/stop", "test")
	await _images(30)
	_verifier(dit != "" and nuit.en_cours() and is_instance_valid(nuit), "/stop répond, la nuit tient : « %s »" % dit.get_slice("\n", 0))
	chat.lancer("/nuit echelles", "test")
	await _images(60 * 20)
	_verifier(not nuit.vivants().is_empty(), "témoin : des ennemis sont là")
	current_scene.get_node("Player").global_position = nuit.vivants()[0].global_position + Vector3(0.5, 0, 0.5)
	var la: Array = nuit.vivants().duplicate()
	nuit.flot.ajouter(PackedVector3Array([la[0].global_position + Vector3(2.0, 0, 0)]))
	chat.lancer("/kill", "test")
	_verifier(nuit.flot.debout().is_empty(), "/kill abat aussi la foule simple")
	await _images(30)  # d'autres montent déjà
	_verifier(la.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not e.est_vivant()) and nuit.en_cours(), "/kill les abat, la nuit continue")

	print("-- F1 et les fenêtres --")
	var f1: Node = current_scene.get_node("PanneauF1")
	await _touche(KEY_F1)
	_verifier(f1.est_ouvert(), "F1 s'ouvre")
	await _touche(KEY_F1)
	_verifier(not f1.est_ouvert(), "et se ferme")
	var hud: Node = current_scene.get_node("Hud")
	for nom: String in ["BoutonSac", "BoutonProfil", "BoutonJournal"]:
		hud.find_child(nom, true, false).pressed.emit()
		await process_frame
		_verifier(hud.panneau_ouvert != null and hud.panneau_ouvert.is_visible_in_tree(), "%s ouvre sa fenêtre" % nom)
		hud._fermer_tous_les_panneaux()
	_verifier(hud.panneau_ouvert == null, "tout se referme")

	print("-- /immortel --")
	chat.lancer("/immortel", "test")
	await _images(3)
	_verifier(joueur.personnage.immortel, "allumé")
	var avant := current_scene
	reload_current_scene()
	await _attendre_la_carte(avant)
	_verifier(joueur.personnage.immortel and current_scene.has_node("Player/Immortel"), "la carte rouverte, il l'est toujours")
	joueur.personnage.modifier_pv(-10000000)
	_verifier(joueur.personnage.est_vivant(), "un coup mortel ne le tue pas")
	get_first_node_in_group("terminal").lancer("/immortel", "test")
	await _images(3)
	_verifier(not joueur.personnage.immortel, "et il s'éteint quand on le demande")

	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
