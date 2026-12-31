extends SceneTree
## =============================================================================
## test_chat_lisible.gd — Le chat ne sort pas de l'écran, défile, et /aide se lit
## =============================================================================
##   godot --headless --path . -s res://scripts/test_chat_lisible.gd

const Cartes := preload("res://scripts/cartes.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const TAILLES := [Vector2i(1920, 1017), Vector2i(1280, 720)]

var _echecs := 0
var _terminal: CanvasLayer
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = appui
		root.push_input(e)


func _souris(bouton: MouseButton, ou: Vector2) -> void:
	for appui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = bouton
		e.position = ou
		e.global_position = ou
		e.pressed = appui
		root.push_input(e, true)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(30)
	var presents := root.get_children().filter(func(n: Node) -> bool: return n.get_script() == Terminal)
	_terminal = presents[0] if presents.size() == 1 else null


func _barre() -> VScrollBar:
	return _terminal._journal.get_v_scroll_bar()


func _zoom() -> float:
	return current_scene.get_node("Player/CameraPivot").spring_arm.spring_length


func _dans_l_ecran(zone: Rect2) -> bool:
	return root.get_visible_rect().encloses(zone)


func _demander(ligne: String) -> void:
	if not _terminal.est_ouvert():
		_touche(KEY_ENTER)
	_terminal._ligne.text = ligne
	_touche(KEY_ENTER)
	await _images(3)


func _oublier() -> void:
	if _terminal.est_ouvert():  # sinon Échap ouvre le menu
		_touche(KEY_ESCAPE)
	_terminal._fin_relecture = 0
	for ligne in _terminal._historique.get_children():
		ligne.free()
	await _images(3)


func _lancer() -> void:
	Terminal.fichier_chat = ""
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	# Le combat final éteint au départ, même dans une version qui l'allume : ce test vérifie qu'une
	# ligne l'allume. Le cas « déjà allumé » suit, dans _essayer_d_allumer().
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("boss_final", false)
	await _ouvrir("essai")
	_terminal.dossier = OS.get_cache_dir().path_join("test_chat_lisible_%d" % OS.get_process_id())
	for taille: Vector2i in TAILLES:
		root.size = taille
		await _images(3)
		print("\n-- Fenêtre de %d x %d --" % [taille.x, taille.y])
		await _essayer_ferme()
		await _essayer_longue_vue()
		await _essayer_ouvert()
	await _essayer_un_message_en_lisant()
	await _essayer_l_aide()
	await _essayer_les_refus()
	await _essayer_d_allumer()
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[terminal] défilement"))
		and _journal.any(func(l: String) -> bool: return l == "[terminal] commande cliquée : /aide combats"),
		"défilement et clic au journal de partie")
	if _terminal.est_ouvert():
		_touche(KEY_ESCAPE)
	await _essayer_jeanzantest()
	for fichier in DirAccess.get_files_at(_terminal.dossier):
		DirAccess.remove_absolute(_terminal.dossier.path_join(fichier))
	DirAccess.remove_absolute(_terminal.dossier)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _trente_lignes() -> void:
	_terminal._ajouter(0, "jeu", "\n".join(range(1, 31).map(func(i: int) -> String: return "ligne %d" % i)))


func _essayer_ferme() -> void:
	await _oublier()
	_trente_lignes()
	await _images(3)
	var historique: Control = _terminal._historique
	_verifier(_dans_l_ecran(historique.get_global_rect()) and historique.get_child_count() == 2
		and historique.get_child(0).get_visible_line_count() == 3 and "la suite" in historique.get_child(1).text,
		"fermé, trente lignes : trois, puis « la suite », dans l'écran %s" % historique.get_global_rect())
	var zoom := _zoom()
	var dessus: Vector2 = historique.get_child(0).global_position + Vector2(20.0, 10.0)
	_souris(MOUSE_BUTTON_WHEEL_UP, dessus)
	await _images(3)
	var debut := _barre().value
	_verifier(_terminal._cadre.visible and not _terminal.est_ouvert() and not paused and _dans_l_ecran(_terminal._cadre.get_global_rect())
		and debut < _barre().max_value - _barre().page - 100.0, "molette dessus : rouvert au début du message, sans pause")
	_souris(MOUSE_BUTTON_WHEEL_DOWN, dessus)
	await _images(2)
	_verifier(_barre().value > debut and _zoom() == zoom, "cran suivant, sans bouger la souris : il défile, pas de zoom")
	await _oublier()
	for i in 8:
		_terminal._ajouter(0, "claude", "Un message de plusieurs lignes, écrit pendant le combat, numéro %d. " % i + "Encore des mots. ".repeat(12))
	await _images(4)
	_verifier(_dans_l_ecran(historique.get_global_rect()) and historique.size.y <= Aide.donnees()["hauteur_ferme"] + 1.0
		and historique.get_child_count() == 4 and historique.get_child(0).text != Terminal.SUITE,
		"huit longs messages : hauteur tenue, %.0f, pas de « la suite » sans son message" % historique.size.y)


## Le cas du 29 décembre : curseur caché, la molette ne pouvait pas aller au chat.
func _essayer_longue_vue() -> void:
	await _oublier()
	var equipement = root.get_node("Joueur").personnage.equipement
	var arme: String = equipement.obtenir("arme")
	equipement.equiper_objet("arme", "longue_vue")
	_trente_lignes()
	await _images(3)
	_touche(KEY_PAGEUP)
	await _images(3)
	var debut := _barre().value
	_verifier(_terminal._cadre.visible and not _terminal.est_ouvert(), "longue-vue en main : Page haut rouvre le message")
	_touche(KEY_PAGEDOWN)
	await _images(2)
	_verifier(_barre().value > debut, "longue-vue en main : Page bas défile")
	equipement.equiper_objet("arme", arme)
	await _images(3)


func _essayer_ouvert() -> void:
	await _oublier()
	_trente_lignes()
	_touche(KEY_ENTER)
	await _images(3)
	var cadre: Rect2 = _terminal._cadre.get_global_rect()
	var zoom := _zoom()
	var valeurs := [_barre().value]
	_verifier(_dans_l_ecran(cadre) and _barre().is_visible_in_tree(), "ouvert : dans l'écran, avec sa barre %s" % cadre)
	for geste in [func(): _souris(MOUSE_BUTTON_WHEEL_DOWN, cadre.get_center()), func(): _touche(KEY_PAGEDOWN),
			func(): _touche(KEY_PAGEUP), func(): _souris(MOUSE_BUTTON_WHEEL_UP, root.get_visible_rect().get_center())]:
		geste.call()
		await _images(2)
		valeurs.append(_barre().value)
	_verifier(valeurs[1] > valeurs[0] and valeurs[2] > valeurs[1] and valeurs[3] < valeurs[2] and valeurs[4] < valeurs[3]
		and _zoom() == zoom, "molette, Page bas, Page haut, molette : il défile, pas de zoom %s" % [valeurs])
	_terminal._ligne.text = "/"
	_terminal._proposer("/")
	await _images(3)
	_verifier(_terminal._cadre.get_global_rect() == cadre, "avec les propositions : même place, même hauteur")
	_terminal._onglets.creer()
	_terminal._ajouter(1, "moi", "ligne\n".repeat(30))
	await _images(3)
	_essayer_un_autre_onglet()
	_terminal._onglets.fermer(1)
	_touche(KEY_ESCAPE)


func _essayer_un_message_en_lisant() -> void:
	await _oublier()
	_trente_lignes()
	_touche(KEY_ENTER)
	await _images(3)
	var lue := _barre().value
	_terminal._ajouter(0, "claude", "arrivé pendant la lecture")
	await _images(3)
	_verifier(_barre().value == lue and _terminal._plus_bas.is_visible_in_tree(),
		"un message arrive pendant la lecture : la ligne lue ne bouge pas, « Nouveaux messages » s'affiche")
	_terminal._proposer("/")
	await _images(3)
	_verifier(_barre().value == lue and _terminal._propositions.is_visible_in_tree()
		and _terminal._journal.get_global_rect().encloses(_terminal._propositions.get_global_rect()),
		"les propositions se posent sur le bas du journal, sans le décaler")
	_terminal._plus_bas.pressed.emit()
	await _images(2)
	_verifier(_terminal._en_bas() and not _terminal._plus_bas.visible, "le bouton mène en bas, puis s'en va")


func _essayer_un_autre_onglet() -> void:
	var avant := _barre().value
	_touche(KEY_PAGEDOWN)
	_verifier(_terminal._conversations.courant == 1 and _barre().value > avant and _terminal.est_ouvert(),
		"un autre onglet défile pareil")


# L'aide par familles : celle de Jeanzantest. Les douze commandes ont leur test.
func _essayer_l_aide() -> void:
	print("\n-- /aide --")
	Catalogue.forcer_systeme("commandes_groupees", false)
	await _oublier()
	await _demander("/aide")
	var texte: String = _terminal._conversations.onglets[0]["messages"].back()["texte"]
	var familles: Array = Aide.donnees()["familles"].map(func(f: Dictionary) -> String: return f["id"])
	_verifier(_terminal.est_ouvert() and paused and texte.count("\n") == familles.size()
		and familles.all(func(f: String) -> bool: return "/aide %s : " % f in texte), "/aide : les familles, le chat reste ouvert")
	# Le vrai clic, sur le texte lui-même.
	var journal: RichTextLabel = _terminal._journal
	var rang := journal.get_paragraph_count() - familles.size() + familles.find("combats")
	var ou := journal.global_position + Vector2(20.0, journal.get_paragraph_offset(rang) - _barre().value + 14.0)
	var bouge := InputEventMouseMotion.new()
	bouge.position = ou
	bouge.global_position = ou
	root.push_input(bouge, true)
	_souris(MOUSE_BUTTON_LEFT, ou)
	await _images(2)
	_verifier(_terminal._ligne.text == "/aide combats" and root.gui_get_focus_owner() == _terminal._ligne,
		"un clic l'écrit dans la ligne : « %s »" % _terminal._ligne.text)
	_touche(KEY_ENTER)
	await _images(3)
	var reponse: String = _terminal._conversations.onglets[0]["messages"].back()["texte"]
	_verifier("/vague 5 : " in reponse and "/kill : " in reponse and not "/teleporter" in reponse, "Entrée : les combats, avec un exemple")

	var tout := Commandes.commencant_par("").filter(func(nom: String) -> bool: return nom != "aide")
	var fiches: Dictionary = Aide.donnees()["commandes"]
	var oubliees := tout.filter(func(nom: String) -> bool: return not fiches.has(nom))
	_verifier(oubliees.is_empty(), "chaque commande a sa famille et son exemple (chat_lisible.json) %s" % [oubliees])
	var fausses := fiches.keys().filter(func(nom: String) -> bool:
		return fiches[nom]["exemple"].get_slice(" ", 0) != "/" + nom or not fiches[nom]["famille"] in familles)
	_verifier(fausses.is_empty(), "les exemples sont ceux de leur commande %s" % [fausses])
	var montrees := []
	for famille: String in familles:
		montrees.append_array(Aide.commandes_de(famille))
	# « cachee » : voulu, une par une. Une de plus se décide, elle ne se glisse pas ici.
	var hors_aide := Aide.noms().filter(func(nom: String) -> bool: return Aide.marche_ici(nom) and Aide.cachee(nom))
	# « facon » s'écrit « /heros style … » ; « hostile » et « avion » vont avec une surprise (scripts/soldat/) ;
	# « gloire » est la commande d'essai de titres.gd, privée ; « son » fait entendre un son provisoire (« À tester ») ;
	# « cale » et « forme_minute » ont leur bouton sous « Essais ».
	_verifier(hors_aide == ["avion", "cale", "facon", "forme_minute", "gloire", "hostile", "son"], "cachées exprès : %s" % [hors_aide])
	_verifier(montrees.size() == Aide.noms().filter(Aide.marche_ici).size() - 1 - hors_aide.size() and "print" in montrees and "heros" in montrees,
		"rien d'autre d'allumé ne manque : %d commandes" % montrees.size())
	_verifier(Commandes.executer("/aide se déplacer") == Commandes.executer("/aide deplacer")
		and "/teleporter" in Commandes.executer("/aide Déplacer") and "Pas de famille" in Commandes.executer("/aide zzz"),
		"accents et majuscules acceptés, famille inconnue dite")

	var elfe := Commandes.executer("/aide personnage")
	_verifier(not "/niveau" in elfe and not "/style" in elfe and _terminal._completions("/niv").is_empty(),
		"ce qui n'existe que sur Jeanzantest ne s'affiche pas")
	_verifier("/plateforme feu : " in Commandes.executer("/aide boss") and "/lieu chateau : " in Commandes.executer("/aide deplacer")
		and "/sauron : " in Commandes.executer("/aide boss")
		and "plateforme" in _terminal._completions("/pla") and not "/chrono" in Commandes.executer("/aide combats"),
		"/plateforme, éteinte mais prête à s'allumer, /sauron et /lieu sont montrées")
	_verifier(Aide.allumee("kill"), "témoin : /kill allumé")
	Catalogue._reglages["kill_rayon_m"] = 0.0
	_verifier(not "/kill" in Commandes.executer("/aide combats") and not "kill" in _terminal._completions("/ki")
		and "/reglage kill_rayon_m oui : " in Aide.expliquer("/kill"), "/kill éteint : caché, et il dit comment l'allumer")
	Catalogue.recharger()
	var cachees := tout.filter(func(nom: String) -> bool: return Commandes.a_une_fonction(nom) and not Aide.marche_ici(nom))
	_verifier(cachees.is_empty(), "aucune commande qui marche n'est cachée %s" % [cachees])


func _derniere_reponse() -> String:
	return _terminal._conversations.onglets[0]["messages"].back()["texte"]


## Ce qui ne peut pas marcher ici dit quoi écrire à la place.
func _essayer_les_refus() -> void:
	print("\n-- Commandes d'ailleurs, inconnues ou mal écrites --")
	for cas in [["/niveau 60", ["que sur : Jeanzantest", "\n/heros niveau=60 : "]],
			["/chrono", ["D'abord", "\n/phase 1 : "]], ["/lac", ["n'existe pas", "\n/teleporter lac : "]],
			["/zzzz", ["n'existe pas", "\n/aide combats : "]], ["/", ["\n/aide combats : "]]]:
		await _demander(cas[0])
		var reponse := _derniere_reponse()
		_verifier(_terminal.est_ouvert() and cas[1].all(func(mot: String) -> bool: return mot in reponse),
			"« %s » : %s" % [cas[0], reponse.replace("\n", " | ")])
	for cas in [["/platforme foudre", "/plateforme foudre"], ["/klil", "/kill"], ["/utli", "/ulti"], ["/vagues 5", "/vague 5"], ["/imortel", "/immortel"],
			["/sorcier", "/lieu sorcier"], ["/sauron", "/phase 1"], ["/lieu Sauron", "/phase 1"], ["/lieu foudr", "/plateforme foudre"], ["/zzzz 3", "/zzzz 3"], ["/lac", "/lac"], ["bonjour", "bonjour"]]:
		_verifier(Aide.corriger(cas[0]) == cas[1], "%s est compris : %s" % [cas[0], Aide.corriger(cas[0])])
	var niveau: int = root.get_node("Joueur").personnage.obtenir_niveau()
	await _demander("/heros niveau=%d" % (niveau + 3))
	_verifier(root.get_node("Joueur").personnage.obtenir_niveau() == niveau + 3 and not _terminal.est_ouvert(),
		"la commande donnée à la place de /niveau marche, et le chat se ferme")


## Ce qu'il a tapé le 29 décembre : une seule ligne, système éteint, et ça marche.
func _essayer_d_allumer() -> void:
	print("\n-- Une ligne allume le système, recharge et part --")
	await _demander("/immortel")
	_verifier(root.get_node("Joueur").personnage.immortel and not Catalogue.systeme_actif("boss_final"), "témoin : immortel, boss_final éteint")
	_verifier("Compris : /plateforme foudre" in await _taper_et_recharger("/platforme foudre"), "/platforme foudre est compris")
	var combat: Node = current_scene.find_children("*", "Node", true, false).filter(
		func(n: Node) -> bool: return n.get_script() == load("res://scripts/boss_final/ossature/combat_final.gd"))[0]
	_verifier(combat.en_cours() and "Plateforme : foudre" in _derniere_reponse(), "carte rechargée : le héros est sur la plateforme (%s)" % _derniere_reponse())
	_verifier(root.get_node("Joueur").personnage.immortel and current_scene.has_node("Player/Immortel"), "il est toujours immortel")
	_verifier(_journal.any(func(l: String) -> bool: return l == "[terminal] système « boss_final » allumé pour /plateforme foudre"), "au journal de partie")
	await _demander("/phase 0")
	var carte := current_scene.get_instance_id()
	await _demander("/chrono")
	_verifier("Aucun chrono" in _derniere_reponse(), "déjà allumé : /chrono répond, sans renvoyer à /phase 1 (%s)" % _derniere_reponse())
	await _demander("/plateforme feu")
	await _images(5)
	_verifier(current_scene.get_instance_id() == carte and "Plateforme : feu" in _derniere_reponse(), "déjà allumé : /plateforme feu part sans recharger la carte (%s)" % _derniere_reponse())
	await _demander("/phase 0")
	await _demander("/sorcier")  # allumé sur cette carte : rien à recharger
	_verifier(Catalogue.systeme_actif("lieu_sorcier") and "Tu es devant" in _derniere_reponse(), "/sorcier mène au lieu du sorcier : %s" % _derniere_reponse())
	await _demander("/lieu")
	_verifier("sorcier : " in _derniere_reponse(), "/lieu les liste : %s" % _derniere_reponse())
	Catalogue._forces.clear()
	Catalogue.recharger()


# Renvoie la première réponse, puis attend celle d'après le rechargement.
func _taper_et_recharger(ligne: String) -> String:
	var avant := current_scene.get_instance_id()
	var dossier: String = _terminal.dossier
	await _demander(ligne)
	# La carte se charge pendant ces trois images : la commande a pu déjà répondre.
	var messages: Array = _terminal._conversations.onglets[0]["messages"].slice(-3)
	var premiere := " | ".join(messages.map(func(m: Dictionary) -> String: return m["texte"]))
	var fin := Time.get_ticks_msec() + 40000
	while (current_scene == null or current_scene.get_instance_id() == avant or not Terminal._a_lancer.is_empty()) and Time.get_ticks_msec() < fin:
		await process_frame
	await _images(5)
	_terminal = root.get_children().filter(func(n: Node) -> bool: return n.get_script() == Terminal and not n.is_queued_for_deletion())[0]
	_terminal.dossier = dossier
	return premiere


# Une autre carte : le terminal est refait, son dossier d'essai est à redire.
func _ouvrir_encore(carte: String) -> void:
	var dossier: String = _terminal.dossier
	await _ouvrir(carte)
	_terminal.dossier = dossier


## Rien ne change pour Jeanzantest.
func _essayer_jeanzantest() -> void:
	print("\n-- Jeanzantest --")
	await _ouvrir_encore("jeanzantest")
	_verifier(not Aide.actif(), "système éteint")
	_trente_lignes()
	await _images(3)
	_verifier(_terminal._historique.get_child_count() == 1 and _terminal._historique.get_child(0).get_visible_line_count() == 30,
		"chat fermé : comme avant")
	await _demander("/aide")
	_verifier(not _terminal.est_ouvert() and "/vague : " in _terminal._historique.get_children().back().text, "/aide : la liste d'avant")
	await _demander("/utli")
	_verifier(not _terminal.est_ouvert() and "Commande inconnue : /utli" in _derniere_reponse(), "une faute : la réponse d'avant")
	_touche(KEY_ENTER)
	await _images(3)
	_verifier(_terminal._journal.custom_minimum_size == Terminal.TAILLE_JOURNAL
		and _terminal._journal.mouse_filter == Control.MOUSE_FILTER_IGNORE, "chat ouvert : comme avant")
	_touche(KEY_ESCAPE)
