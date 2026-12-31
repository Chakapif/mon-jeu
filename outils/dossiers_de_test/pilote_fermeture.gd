extends Node
## pilote_fermeture.gd : ferme le jeu pour de vrai, avec une fenêtre, et regarde ce que voit le testeur.
## Un essai ciblé, pas une preuve que le jeu se joue : il ouvre la carte en pressant le bouton de l'accueil,
## écrit dans le chat aux touches, prend une capture (F3), puis ferme. Aucune commande du jeu.
## Il entre comme autoload par override.cfg (essai_reel.sh) : le jeu ne tourne donc pas avec « -s ».
##   -- --dossier-de-test --fermeture=quitter|croix|mort|apres-mort|plantage|accueil|regarder --photos=<dossier> [--carte-essayee=<carte>]
## « mort » : le héros meurt (la seule aide de ce pilote), puis la croix en pleine scène ; « apres-mort » : il revient, puis le menu.
## [--messages=N] [--captures=N]. « regarder » n'ouvre rien : il attend la fenêtre d'une partie coupée.

var _o := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		_o[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_lancer.call_deferred()


func _dire(ok: bool, texte: String) -> void:
	print("[fermeture] ", "OK " if ok else "ECHEC ", texte)


func _attendre(condition: Callable, secondes: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await get_tree().process_frame
	return condition.call()


func _touche(code: Key, signe := 0) -> void:
	for appuyee in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = signe if appuyee else 0
		e.pressed = appuyee
		Input.parse_input_event(e)
		await get_tree().process_frame


# Sans dessin pendant la frappe : une image du serveur, sans carte graphique, prend des secondes.
func _ecrire(texte: String) -> void:
	RenderingServer.render_loop_enabled = false
	for c in texte:
		await _touche(KEY_SPACE if c == " " else KEY_A, c.unicode_at(0))
	RenderingServer.render_loop_enabled = true


func _photo(nom: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(str(_o["--photos"]).path_join(nom + ".png"))


func _nous() -> Node:
	return get_tree().get_first_node_in_group("dossier_de_test")


func _lancer() -> void:
	var comment: String = _o["--fermeture"]
	await _attendre(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.has_method("choisir"), 120.0)
	_dire(_nous() != null, "l'accueil est ouvert, le dossier de test veille")
	if comment == "regarder":
		var vue: bool = await _attendre(func() -> bool: return _nous()._boite != null, 60.0)
		_dire(vue, "la partie coupée est annoncée à l'accueil, à %d ms de l'ouverture" % Time.get_ticks_msec())
		await _photo("coupee")
		get_tree().quit()
		return
	if comment != "accueil":
		await _jouer(_o.get("--carte-essayee", "essai"))
	if comment == "plantage":
		_nous()._battre()
		print("[fermeture] coupé net")
		OS.kill(OS.get_process_id())
		return
	if _o.has("--plein"):
		_dire(OS.execute("prlimit", ["--pid", str(OS.get_process_id()), "--fsize=" + _o["--plein"]]) == 0, "plus aucun fichier au-delà de %s octets" % _o["--plein"])
	var t := Time.get_ticks_msec()
	if comment in ["mort", "apres-mort"]:
		get_node("/root/Joueur").personnage.definir_pv(0)
		for i in 5:
			await get_tree().process_frame
		_dire(not get_node("/root/Joueur").personnage.est_vivant(), "le héros est mort")
		if comment == "apres-mort":
			RenderingServer.render_loop_enabled = false
			var revenu: bool = await _attendre(func() -> bool:
				var s := get_tree().current_scene
				var retour := s.get_node_or_null("Player/RetourAuSpawn") if s != null else null
				return get_node("/root/Joueur").personnage.est_vivant() and retour != null and not retour.en_cours() and not get_tree().paused, 300.0)
			RenderingServer.render_loop_enabled = true
			_dire(revenu, "le héros est revenu, on quitte par le menu")
		t = Time.get_ticks_msec()
	if comment in ["croix", "mort"]:
		# Ce que fait Godot quand on clique la croix : la notification, puis le signal que l'arbre écoute.
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		get_tree().root.close_requested.emit()
	elif comment == "accueil":
		get_tree().current_scene.get_node("Centre/Panneau/Marge/Colonne/Quitter").pressed.emit()
	else:
		await _touche(KEY_ESCAPE)
		await get_tree().process_frame
		for b in get_tree().current_scene.get_node("MenuPause").find_children("*", "Button", true, false):
			if b.text.begins_with("Quitter"):
				b.pressed.emit()
	var montree: bool = await _attendre(func() -> bool: return _nous()._boite != null, 40.0)
	_dire(montree, "la fenêtre est là %d ms après la demande" % (Time.get_ticks_msec() - t))
	if not montree:
		return
	print("[fermeture] texte : ", _nous()._boite.dialog_text.replace("\n", " | "))
	await _photo("fenetre-" + comment)
	print("[fermeture] fermer à %d" % int(Time.get_unix_time_from_system() * 1000))
	_nous()._boite.get_ok_button().pressed.emit()


func _jouer(carte: String) -> void:
	get_tree().current_scene.choisir(carte)
	RenderingServer.render_loop_enabled = false  # la carte s'ouvre sans se dessiner
	if carte == "jeanzantest":
		var la: bool = await _attendre(func() -> bool:
			var s := get_tree().current_scene
			return s != null and s.has_node("Player") and get_tree().get_first_node_in_group("prechauffage") == null and not get_tree().paused, 600.0)
		RenderingServer.render_loop_enabled = true
		_dire(la and get_tree().get_nodes_in_group("terminal").all(func(c: Node) -> bool: return not c.sans_commandes), "Jeanzantest ouverte : aucun chat ajouté")
		return
	var prete: bool = await _attendre(func() -> bool:
		var s := get_tree().current_scene
		return s != null and s.has_node("Player") and get_tree().get_first_node_in_group("terminal") != null \
			and get_tree().get_first_node_in_group("prechauffage") == null and not get_tree().paused, 600.0)
	RenderingServer.render_loop_enabled = true
	var chat := get_tree().get_first_node_in_group("terminal")
	_dire(prete and chat.sans_commandes == (carte in ["jeu"] or OS.has_feature("testeur")), "carte %s ouverte, le chat est là%s" % [carte, ", sans commande" if prete and chat.sans_commandes else ""])
	if not prete:
		return
	for i in int(_o.get("--messages", "1")):
		await _touche(KEY_ENTER)
		if i == 0:
			_dire(chat.est_ouvert(), "Entrée ouvre le chat")
		await _ecrire("message numero %d du pilote" % i)
		await _touche(KEY_ENTER)
	for i in int(_o.get("--captures", "1")):
		await _touche(KEY_F3)
		await _attendre(chat.est_ouvert, 30.0)
		await _ecrire("capture %d" % i)
		await _touche(KEY_ENTER)
		await _attendre(func() -> bool: return not chat.saisie_en_cours() and chat._tache < 0, 30.0)
	# Un onglet privé : rien ne doit en sortir.
	chat._conversations.creer()
	chat._conversations.choisir(1)
	await _touche(KEY_ENTER)
	await _ecrire("secret de l onglet deux")
	await _touche(KEY_ENTER)
	chat._conversations.choisir(0)
	await _photo("partie-" + carte)
