extends SceneTree
## Tests headless du terminal de test :
##   godot --headless --path . --script res://scripts/test_terminal.gd

const Cartes := preload("res://scripts/cartes.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")

# Les erreurs du moteur ne font échouer un test que si on les relève.
class Erreurs extends Logger:
	var vues: Array = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_prevenir: bool, _type: int, _piles: Array[ScriptBacktrace]) -> void:
		vues.append("%s:%d %s %s" % [fichier, ligne, code, raison])


var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _touche(code: Key, unicode := 0) -> void:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode
		e.pressed = appui
		root.push_input(e)


func _molette(bouton: MouseButton, position: Vector2) -> void:
	for appui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = bouton
		e.position = position
		e.global_position = position
		e.pressed = appui
		root.push_input(e, true)  # position dans le jeu, pas dans la fenêtre


func _lignes(chemin: String) -> Array:
	return Array(FileAccess.get_file_as_string(chemin).split("\n", false)).map(JSON.parse_string)


func _lancer() -> void:
	var dossier := OS.get_cache_dir().path_join("test_terminal_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dossier)
	await _images(2)
	_verifier(not root.get_children().any(func(n): return n.get_script() == Terminal),
		"accueil sans --terminal : aucun terminal")

	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(30)
	var presents := root.get_children().filter(func(n): return n.get_script() == Terminal)
	_verifier(presents.size() == 1, "carte d'essai : terminal d'office, un seul")
	var terminal: CanvasLayer = presents[0]
	terminal.dossier = dossier.path_join("messages")
	terminal._lu = -1
	var envois: String = terminal.dossier.path_join("du_joueur.jsonl")

	# Les chiffres lancent les sorts par la touche elle-même, sans action.
	var sorts := []
	current_scene.get_node("Hud").sort_demande.connect(func(case): sorts.append(case))
	_touche(KEY_1)
	await _images(2)
	_verifier(sorts.size() == 1, "témoin : « 1 » lance le sort hors saisie")
	sorts.clear()

	var avancer := InputMap.action_get_events("avancer").size()
	_touche(KEY_ENTER)
	_verifier(terminal.est_ouvert(), "Entrée ouvre la saisie")
	_verifier(InputMap.action_get_events("avancer").is_empty() \
		and InputMap.action_get_events("pause").is_empty(), "touches du jeu retirées pendant la saisie")
	for c in "été 1 m":
		_touche(KEY_A, c.unicode_at(0))
	await _images(2)
	_touche(KEY_TAB)
	_touche(KEY_1)  # sans caractère, comme une touche morte
	_touche(KEY_R, "r".unicode_at(0))
	_verifier(sorts.is_empty(), "taper « 1 » ou « r » n'agit pas sur le jeu : %s" % [sorts])
	terminal._ligne.text = "été 1 m"
	_touche(KEY_ENTER)
	_verifier(not terminal.est_ouvert(), "Entrée referme")
	_verifier(InputMap.action_get_events("avancer").size() == avancer, "touches rendues")
	_touche(KEY_ENTER)
	_touche(KEY_UP)
	_touche(KEY_ENTER)
	_touche(KEY_ENTER)
	_touche(KEY_ESCAPE)
	_verifier(not terminal.est_ouvert() and not paused, "Échap annule sans ouvrir le menu")
	var lignes := _lignes(envois)
	_verifier(lignes.size() == 2 and lignes[0]["texte"] == "été 1 m" and lignes[1]["texte"] == "été 1 m" \
		and lignes[1]["numero"] == 2 and lignes[0]["carte"] == "essai" and lignes[0]["position"] != null,
		"deux envois rapprochés, accents, contexte : %s" % [lignes])

	await _essayer_la_pause(terminal)

	var recu := []
	Commandes.ajouter("essai_test", "commande du test", func(arguments):
		recu.append(Array(arguments))
		return "fait")

	var reponses: String = terminal.dossier.path_join("reponses.jsonl")
	terminal.lire_reponses()
	var f := FileAccess.open(reponses, FileAccess.WRITE)
	f.store_string("pas du json\n[1]\n{\"texte\": 3}\n{\"texte\": \"/essai_test [b]été[/b]\"}\n{\"texte\": \"coup")
	f.close()
	terminal.lire_reponses()
	var affiches: Array = terminal._historique.get_children().map(func(l): return l.text)
	_verifier(affiches.back() == "/essai_test [b]été[/b]", "réponse affichée telle quelle, fichier abîmé ignoré")
	_verifier(recu.is_empty(), "une réponse ne lance aucune commande")

	terminal.envoyer("/aide")
	terminal.envoyer("/nimporte")
	terminal.envoyer("/essai_test 3 loin")
	lignes = _lignes(envois)
	_verifier("/essai_test : commande du test" in lignes[-3]["resultat"], "/aide liste les commandes")
	_verifier("inconnue" in lignes[-2]["resultat"], "commande inconnue : message clair")
	_verifier(recu == [["3", "loin"]] and lignes[-1]["resultat"] == "fait",
		"commande ajoutée à la table, arguments et résultat écrits")

	terminal.envoyer("/print sans écran")
	await _images(5)
	lignes = _lignes(envois)
	_verifier(lignes[-1]["texte"] == "sans écran" and lignes[-1]["image"] == null \
		and terminal._historique.get_children().back().text.begins_with("Capture impossible"),
		"/print sans image : erreur affichée, message gardé")
	_verifier("/print" in "\n".join(Commandes.lister()), "/print dans /aide")

	terminal.prendre_image = func(): return Image.create_empty(1920, 1080, false, Image.FORMAT_RGB8)
	_touche(KEY_ENTER)
	terminal._ligne.text = "/print le dragon est mal tourné"
	_touche(KEY_ENTER)
	for i in 31:
		await _images(3)
		terminal._finir_capture()
		await _images(3)
		if i < 30:
			terminal.envoyer("/print")
	lignes = _lignes(envois)
	var avec_image := lignes.filter(func(l): return l["image"] != null)
	var derniere: String = avec_image[-1]["image"]
	_verifier(avec_image.size() == 31 and avec_image[0]["texte"] == "le dragon est mal tourné" \
		and avec_image[-1]["texte"] == "", "une ligne par /print, avec son image : %d" % avec_image.size())
	_verifier(FileAccess.file_exists(derniere) \
		and Image.load_from_file(derniere).get_size() == Vector2i(1280, 720), "capture entière et réduite")
	var captures := Array(DirAccess.get_files_at(terminal.dossier)).filter(
		func(n): return n.ends_with(".png"))
	_verifier(captures.size() == 30, "30 captures gardées : %d" % captures.size())
	_verifier(terminal._historique.get_children().back().text == "Capture enregistrée", "retour en jeu")
	terminal.envoyer("bonjour")
	_verifier(terminal._historique.get_children().back().text == "Message enregistré",
		"message : aucune réponse promise")

	for cas in [["/p", ""], ["/P  un  arbre", "un  arbre"], ["/print", ""], ["-print", ""],
			["&print le mur", "le mur"], ["/printq", ""], ["/printq le mur", "le mur"]]:
		_verifier(Commandes.commentaire_de_capture(cas[0]) == cas[1], "« %s » : capture" % cas[0])
	for texte in ["print", "print le mur", "le /print marche mal", "pprint", "1print", "-printq", "/pas",
			"/vague 10", "-- print", ""]:
		_verifier(Commandes.commentaire_de_capture(texte) == null, "« %s » : pas une capture" % texte)
	var avant_p := _lignes(envois).size()
	terminal.envoyer("/p abrégé")
	await _images(3)
	terminal._finir_capture()
	terminal.envoyer("le print marche mal")
	lignes = _lignes(envois)
	_verifier(lignes.size() == avant_p + 2 and lignes[-2]["texte"] == "abrégé" and lignes[-2]["image"] != null \
		and lignes[-1]["texte"] == "le print marche mal" and lignes[-1]["image"] == null,
		"/p envoie une capture commentée, un message avec « print » reste un message")
	_verifier("/p :" in "\n".join(Commandes.lister()) and "F3" in "\n".join(Commandes.lister()),
		"/aide montre /p et la touche F3")

	await _essayer_la_touche(terminal, envois)
	await _essayer_le_journal(terminal)

	# La carte se recharge pendant un commentaire : la capture part quand même.
	_touche(KEY_F3)
	await _images(3)
	terminal._ligne.text = "tapé à moitié"
	var erreurs := Erreurs.new()
	OS.add_logger(erreurs)
	reload_current_scene()
	await _images(30)
	OS.remove_logger(erreurs)
	_verifier(erreurs.vues.is_empty(), "terminal fermé en partant, sans erreur moteur %s" % [erreurs.vues])
	presents = root.get_children().filter(func(n): return n.get_script() == Terminal)
	_verifier(presents.size() == 1 and InputMap.action_get_events("avancer").size() == avancer,
		"carte recommencée, saisie ouverte : un seul terminal, touches rendues")
	lignes = _lignes(envois)
	_verifier(lignes[-1]["texte"] == "tapé à moitié" and lignes[-1]["image"] != null,
		"carte recommencée pendant un commentaire : capture gardée avec le début du texte")
	_verifier("réponse 60" in presents[0]._journal.get_parsed_text(), "carte recommencée : journal gardé")

	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _images(30)
	_verifier(not root.get_children().any(func(n): return n.get_script() == Terminal),
		"carte de jeu sans --terminal : aucun terminal")
	_touche(KEY_ENTER)
	_touche(KEY_F3)
	await _images(3)
	_verifier(InputMap.action_get_events("avancer").size() == avancer, "carte de jeu : Entrée et F3 sans effet")

	# Le terminal est parti avec la carte d'essai : on reprend son dossier.
	var messages := dossier.path_join("messages")
	for fichier in DirAccess.get_files_at(messages):
		DirAccess.remove_absolute(messages.path_join(fichier))
	DirAccess.remove_absolute(messages)
	for fichier in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(fichier))
	DirAccess.remove_absolute(dossier)
	print("%d vérifications, %d échec(s)" % [_nb, _echecs])
	quit(1 if _echecs else 0)


## F3 : l'image tout de suite, puis un commentaire facultatif.
func _essayer_la_touche(terminal: CanvasLayer, envois: String) -> void:
	var nombre := _lignes(envois).size()
	var images := []  # la saisie était-elle ouverte au moment de l'image ?
	terminal.prendre_image = func():
		images.append(terminal.est_ouvert() or terminal.visible or paused)
		return Image.create_empty(64, 36, false, Image.FORMAT_RGB8)
	_touche(KEY_F3)
	_touche(KEY_F3)
	await _images(3)
	_verifier(images == [false] and terminal.est_ouvert() and terminal.visible and paused,
		"F3 : une image du jeu sans le terminal, puis la saisie et la pause")
	_verifier("Échap" in terminal._ligne.placeholder_text, "F3 : la saisie explique quoi faire")
	terminal._finir_capture()
	_verifier(_lignes(envois).size() == nombre, "F3 : rien n'est envoyé avant la fin du commentaire")
	terminal._ligne.text = "l'arbre vole"
	_touche(KEY_ENTER)
	var lignes := _lignes(envois)
	_verifier(lignes.size() == nombre + 1 and lignes[-1]["texte"] == "l'arbre vole" \
		and FileAccess.file_exists(str(lignes[-1]["image"])) and not terminal.est_ouvert(),
		"F3 puis Entrée : capture et commentaire sur une seule ligne")

	# Commentaire fini avant l'écriture de l'image : la ligne attend l'image.
	_touche(KEY_F3)
	await process_frame
	await process_frame
	terminal._ligne.text = "à jeter"
	_touche(KEY_ESCAPE)
	await _images(3)
	terminal._finir_capture()
	lignes = _lignes(envois)
	_verifier(lignes.size() == nombre + 2 and lignes[-1]["texte"] == "" and lignes[-1]["image"] != null \
		and not paused and not terminal.est_ouvert(), "F3 puis Échap : capture envoyée sans commentaire")

	_touche(KEY_F3)
	await _images(3)
	terminal._ligne.text = "/p par habitude"
	_touche(KEY_ENTER)
	terminal._finir_capture()
	_verifier(_lignes(envois)[-1]["texte"] == "par habitude", "« /p » tapé dans le commentaire : retiré")
	_touche(KEY_ENTER)
	_verifier(terminal.est_ouvert() and terminal._ligne.placeholder_text == terminal.INVITE,
		"ensuite, Entrée ouvre la saisie normale")
	_touche(KEY_ESCAPE)
	_verifier(_lignes(envois).size() == nombre + 3, "Échap hors capture n'envoie rien")

	# Pour les autres systèmes (la longue-vue).
	var acces: Node = get_first_node_in_group("terminal")
	_verifier(acces.capturer_et_commenter({"vise": [1.0, 2.0, 3.0]}) and not acces.capturer_et_commenter(),
		"capture demandée par un autre système, une seule à la fois")
	await _images(3)
	terminal._ligne.text = "ici"
	_touche(KEY_ENTER)
	terminal._finir_capture()
	lignes = _lignes(envois)
	_verifier(lignes[-1]["vise"] == [1.0, 2.0, 3.0] and lignes[-1]["texte"] == "ici" and lignes[-1]["image"] != null,
		"ses informations sont sur la même ligne")


## L'historique, et la molette qui ne zoome pas en même temps.
func _essayer_le_journal(terminal: CanvasLayer) -> void:
	var bras: SpringArm3D = current_scene.get_node("Player/CameraPivot").spring_arm
	var barre: VScrollBar = terminal._journal.get_v_scroll_bar()
	bras.spring_length = 5.0
	var milieu := root.get_visible_rect().size / 2.0
	_molette(MOUSE_BUTTON_WHEEL_UP, milieu)
	_verifier(bras.spring_length < 5.0, "témoin : la molette zoome hors saisie")

	for i in range(1, 61):
		terminal.afficher("réponse %d [b]brute[/b]" % i)
	_touche(KEY_ENTER)
	await _images(3)
	var texte: String = terminal._journal.get_parsed_text()
	_verifier(terminal._cadre.is_visible_in_tree() and "réponse 1 [b]brute[/b]" in texte and "réponse 60" in texte \
		and "> bonjour" in texte, "saisie ouverte : messages et réponses gardés, texte brut")
	var bas := barre.max_value - barre.page
	_verifier(bas > 0.0 and absf(barre.value - bas) < 2.0, "le journal s'ouvre sur les dernières lignes")
	var zoom := bras.spring_length
	for i in 3:
		_molette(MOUSE_BUTTON_WHEEL_UP, milieu)
	await _images(2)
	var remonte := barre.value
	_verifier(remonte < bas - 10.0 and bras.spring_length == zoom,
		"molette vers le haut : le journal remonte, la caméra ne zoome pas")
	terminal.afficher("arrivée pendant la lecture")
	await _images(2)
	_verifier(absf(barre.value - remonte) < 2.0, "une réponse qui arrive ne fait pas perdre la ligne lue")
	for i in 20:
		_molette(MOUSE_BUTTON_WHEEL_DOWN, milieu)
	await _images(2)
	_verifier(absf(barre.value - (barre.max_value - barre.page)) < 2.0 and bras.spring_length == zoom,
		"molette vers le bas : retour à la fin")
	_molette(MOUSE_BUTTON_WHEEL_UP, milieu)
	_touche(KEY_ESCAPE)
	await _images(2)
	_verifier(not terminal._cadre.visible and terminal._historique.visible, "saisie refermée : journal caché")

	# Hors saisie : sur une ligne affichée, la molette rouvre le journal.
	var ligne: Label = terminal._historique.get_children().back()
	var dessus := ligne.global_position + Vector2(8.0, ligne.size.y / 2.0)
	_molette(MOUSE_BUTTON_WHEEL_UP, ligne.global_position + Vector2(ligne.size.x - 5.0, ligne.size.y / 2.0))
	_verifier(bras.spring_length < zoom and not terminal._cadre.visible, "à droite du texte, la molette zoome")
	zoom = bras.spring_length
	_molette(MOUSE_BUTTON_WHEEL_UP, dessus)
	await _images(2)
	_verifier(terminal._cadre.visible and not terminal.est_ouvert() and bras.spring_length == zoom,
		"molette sur une ligne affichée : journal rouvert sans saisie, pas de zoom")
	_molette(MOUSE_BUTTON_WHEEL_UP, terminal._cadre.global_position + Vector2(50.0, 50.0))
	_verifier(bras.spring_length == zoom, "molette sur le journal rouvert : pas de zoom")
	terminal._fin_relecture = 0
	await _images(2)
	_verifier(not terminal._cadre.visible, "le journal rouvert se referme seul")

	await create_timer(terminal.DUREE_AFFICHAGE + 0.5).timeout
	_verifier(terminal._historique.get_child_count() == 0, "hors saisie, les réponses s'effacent après 8 s")
	for i in terminal.LIGNES_GARDEES + 20:
		terminal.afficher("ligne\ndouble %d" % i)
	_verifier(terminal._journal.get_paragraph_count() == terminal.LIGNES_GARDEES * 2 \
		and terminal._journal.get_parsed_text().begins_with("ligne\ndouble 20"), "journal borné, le plus ancien part")
	for i in range(1, 61):
		terminal.afficher("réponse %d" % i)


## Saisie ouverte : le jeu s'arrête, le terminal continue. Jamais la pause d'un autre.
func _essayer_la_pause(terminal: CanvasLayer) -> void:
	var camera: Node = current_scene.get_node("Player/CameraPivot")
	var musique: AudioStreamPlayer = root.get_node("Sons")._lecteurs[0]
	musique.stream = AudioStreamGenerator.new()
	musique.play()
	camera.clic_droit = true
	camera._cacher_curseur()
	_touche(KEY_ENTER)
	_verifier(paused and terminal.est_ouvert(), "saisie ouverte : jeu en pause")
	_verifier(musique.stream_paused, "saisie ouverte : le son aussi")
	_verifier(not camera.curseur_cache and not camera.en_rotation(), "saisie ouverte en tournant la caméra : souris rendue")
	var f := FileAccess.open(terminal.dossier.path_join("reponses.jsonl"), FileAccess.WRITE)
	f.store_line(JSON.stringify({"texte": "réponse pendant la pause"}))
	f.close()
	terminal._lu = 0
	await create_timer(1.5).timeout
	_verifier("réponse pendant la pause" in terminal._journal.get_parsed_text(), "les réponses arrivent pendant la pause")
	_touche(KEY_ESCAPE)
	_verifier(not paused and not musique.stream_paused, "Échap : le jeu et le son repartent")
	musique.stop()

	var en_pause := []
	Commandes.ajouter("essai_pause", "commande du test", func(_arguments):
		en_pause.append(paused)
		return "fait")
	_touche(KEY_ENTER)
	terminal._ligne.text = "/essai_pause"
	_touche(KEY_ENTER)
	_verifier(en_pause == [false], "une commande s'exécute le jeu relancé")
	_touche(KEY_ENTER)
	terminal._ligne.text = "/print"
	_touche(KEY_ENTER)
	await _images(3)
	_verifier(not paused and terminal.visible, "/print : le jeu relancé, le terminal de retour après l'image")

	var menu: Node = current_scene.get_node("MenuPause")
	menu.ouvrir()
	_touche(KEY_F3)  # pas Entrée : elle presse « Reprendre »
	await _images(3)
	_verifier(paused and not terminal.est_ouvert(), "menu ouvert : pas de capture, sa pause reste")
	terminal.ouvrir()
	terminal.fermer()
	_verifier(paused, "la pause d'un autre n'est jamais levée")
	menu.fermer()
	DirAccess.remove_absolute(terminal.dossier.path_join("reponses.jsonl"))
	terminal._lu = -1
