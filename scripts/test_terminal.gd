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

	var erreurs := Erreurs.new()
	OS.add_logger(erreurs)
	terminal.ouvrir()
	reload_current_scene()
	await _images(30)
	OS.remove_logger(erreurs)
	_verifier(erreurs.vues.is_empty(), "terminal fermé en partant, sans erreur moteur %s" % [erreurs.vues])
	presents = root.get_children().filter(func(n): return n.get_script() == Terminal)
	_verifier(presents.size() == 1 and InputMap.action_get_events("avancer").size() == avancer,
		"carte recommencée, saisie ouverte : un seul terminal, touches rendues")

	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _images(30)
	_verifier(not root.get_children().any(func(n): return n.get_script() == Terminal),
		"carte de jeu sans --terminal : aucun terminal")
	_touche(KEY_ENTER)
	_verifier(InputMap.action_get_events("avancer").size() == avancer, "carte de jeu : Entrée sans effet")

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
