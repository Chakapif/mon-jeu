extends SceneTree
## =============================================================================
## test_relance_rendu.gd — Nos cartes se rouvrent dans leur rendu, sans boucle (relance_rendu.gd)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_relance_rendu.gd
## Les choix et les arguments du jeu relancé, puis le vrai appel de l'accueil sans fenêtre :
## pas de relance, et sa ligne au journal. La vraie relance, avec une fenêtre :
## outils/rendu/relance_reelle.sh.

const Relance := preload("res://scripts/relance_rendu.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Relance dans le rendu de nos cartes ===")
	var r := Relance.reglages()
	_verifier(r.get("actif", false) and r.get("rendu") == "gl_compatibility", "rendu.json lu : %s" % r.get("rendu"))
	var gl := "gl_compatibility"
	var fp := "forward_plus"
	var moteur := PackedStringArray(["--path", "/jeu"])
	var rien := PackedStringArray()

	# Les cartes : les nôtres veulent gl_compatibility, celles du game designer rien.
	_verifier(Relance.rendu_voulu("essai", r) == gl, "carte d'essai : gl_compatibility")
	_verifier(Relance.rendu_voulu("grand_siege", r) == gl, "grand siège : gl_compatibility")
	_verifier(Relance.rendu_voulu("jeu", r) == "", "carte de jeu : aucun rendu imposé")
	_verifier(Relance.rendu_voulu("jeanzantest", r) == "", "jeanzantest : aucun rendu imposé")

	# Les choix.
	var c := Relance.decider("essai", fp, moteur, rien, "x11", "", r)
	_verifier(c["relancer"] and c["rendu"] == gl, "F5 (forward_plus) puis carte d'essai : relance (%s)" % c["pourquoi"])
	c = Relance.decider("essai", gl, moteur, rien, "x11", "", r)
	_verifier(not c["relancer"], "déjà gl_compatibility : rien (%s)" % c["pourquoi"])
	c = Relance.decider("essai", fp, moteur, rien, "headless", "", r)
	_verifier(not c["relancer"], "--headless : rien (%s)" % c["pourquoi"])
	c = Relance.decider("essai", fp, moteur + PackedStringArray(["--rendering-method", fp]), rien, "x11", "", r)
	_verifier(not c["relancer"], "rendu choisi exprès : rien (%s)" % c["pourquoi"])
	c = Relance.decider("essai", fp, moteur + PackedStringArray(["--rendering-driver", "vulkan"]), rien, "x11", "", r)
	_verifier(not c["relancer"], "pilote choisi exprès : rien (%s)" % c["pourquoi"])
	c = Relance.decider("essai", fp, moteur, rien, "x11", "non", r)
	_verifier(not c["relancer"], "MON_JEU_RELANCE=non : rien (%s)" % c["pourquoi"])
	c = Relance.decider("jeu", fp, moteur, rien, "x11", "", r)
	_verifier(not c["relancer"], "carte de jeu lancée en forward_plus : elle le garde (%s)" % c["pourquoi"])
	var coupe := r.duplicate()
	coupe["actif"] = false
	_verifier(not Relance.decider("essai", fp, moteur, rien, "x11", "", coupe)["relancer"], "coupé dans les données : rien")

	# Jamais de boucle : relancé vers gl_compatibility et toujours en forward_plus, on joue.
	var relance_moteur := moteur + PackedStringArray(["--rendering-method", gl])
	var drapeau := PackedStringArray(["--carte=essai", "--rendu-relance=forward_plus,gl_compatibility"])
	c = Relance.decider("essai", fp, relance_moteur, drapeau, "x11", "", r)
	_verifier(not c["relancer"] and "on joue quand même" in c["pourquoi"], "toujours le mauvais rendu après une relance : pas de seconde (%s)" % c["pourquoi"])

	# Le retour aux cartes du game designer : leur rendu d'origine.
	c = Relance.decider("jeu", gl, relance_moteur, drapeau, "x11", "", r)
	_verifier(c["relancer"] and c["rendu"] == fp, "retour à la carte de jeu : relance en forward_plus (%s)" % c["pourquoi"])
	var a := Relance.arguments("jeu", gl, fp, relance_moteur, drapeau, false, r, "/jeu")
	_verifier(not a.has("--rendering-method") and a.has("--carte=jeu") and a.has("--rendu-relance=forward_plus,forward_plus")
			and not a.has("--carte=essai"), "retour : sans notre rendu, %s" % " ".join(a))
	# Lancée directement en gl_compatibility (nos lanceurs), la carte de jeu ne bouge pas.
	c = Relance.decider("jeu", gl, moteur + PackedStringArray(["--rendering-method", gl]), rien, "x11", "", r)
	_verifier(not c["relancer"], "carte de jeu lancée en gl_compatibility par nos lanceurs : rien")

	# Les arguments : ceux d'origine gardés, ceux de l'éditeur retirés, un seul rendu, le drapeau.
	var f5 := PackedStringArray(["--path", "/jeu", "--remote-debug", "tcp://127.0.0.1:6007", "--editor-pid", "42",
		"--position", "10,10", "--verbose"])
	var utilisateur := PackedStringArray(["--sauvegarde=x.json", "--carte=jeu"])
	a = Relance.arguments("essai", fp, gl, f5, utilisateur, false, r, "/vrai/jeu")
	var attendu := PackedStringArray(["--path", "/vrai/jeu", "--position", "10,10", "--verbose", "--rendering-method", gl,
		"--", "--sauvegarde=x.json", "--carte=essai", "--rendu-relance=forward_plus,gl_compatibility"])
	_verifier(a == attendu, "arguments du jeu relancé : %s" % " ".join(a))
	a = Relance.arguments("essai", fp, gl, PackedStringArray(), rien, false, r, "/vrai/jeu")
	_verifier(a.slice(0, 2) == PackedStringArray(["--path", "/vrai/jeu"]) and a.has("--carte=essai") and a.has(gl),
		"aucune option retrouvée (Windows, Mac) : --path, le rendu, la carte et le drapeau quand même, %s" % " ".join(a))
	a = Relance.arguments("essai", fp, gl, PackedStringArray(["--verbose"]), rien, false, r, "")
	_verifier(not a.has("--path"), "jeu exporté : pas de --path, %s" % " ".join(a))
	a = Relance.arguments("essai", fp, gl, moteur, rien, true, r, "/jeu")
	_verifier(a.has(Relance.DECOUVERTE) and not a.has("--carte=essai"), "découverte : rouverte par son drapeau, %s" % " ".join(a))
	_verifier(Relance.depuis_l_editeur(f5) and not Relance.depuis_l_editeur(moteur), "lancé depuis l'éditeur : reconnu")
	_verifier(Relance.dossier_du_projet() != "" and DirAccess.dir_exists_absolute(Relance.dossier_du_projet()),
		"le vrai dossier du projet : %s" % Relance.dossier_du_projet())

	var lignes: Array[String] = []
	var debug := root.get_node("Debug")
	debug.ligne_notee.connect(func(l: String) -> void: lignes.append(l))

	# Le choix retenu : rien au départ (on demande), puis gardé.
	Relance.chemin_choix = "user://test_relance_rendu.cfg"
	DirAccess.remove_absolute(Relance.chemin_choix)
	_verifier(Relance.choix_retenu() == "", "au départ : on demandera")
	Relance.retenir("continuer", debug, "test")
	_verifier(Relance.choix_retenu() == "continuer", "« Continuer comme ça » retenu")
	_verifier(lignes.any(func(l: String) -> bool: return "choix retenu (test) : Continuer comme ça" in l), "journal : le choix retenu")

	# La question : « Relancer avec le bon rendu » pressé.
	var reponses: Array[String] = []
	var demander := func() -> void: reponses.append(await Relance.demander(root))
	demander.call()
	await process_frame
	var boite := root.get_node_or_null("QuestionRendu") as ConfirmationDialog
	_verifier(boite != null and boite.visible and boite.dialog_text.count(".") == 2, "la question s'affiche, en deux phrases")
	if boite != null:
		_verifier(boite.get_ok_button().text == "Relancer avec le bon rendu" and boite.get_cancel_button().text == "Continuer comme ça",
			"ses deux boutons : %s / %s" % [boite.get_ok_button().text, boite.get_cancel_button().text])
		boite.get_ok_button().pressed.emit()
	await process_frame
	await process_frame
	_verifier(reponses == ["relancer"], "le bouton « Relancer » répond relancer : %s" % [reponses])
	demander.call()
	await process_frame
	await process_frame
	boite = root.get_node_or_null("QuestionRendu") as ConfirmationDialog
	if boite != null:
		boite.get_cancel_button().pressed.emit()
	await process_frame
	await process_frame
	_verifier(reponses == ["relancer", "continuer"], "le bouton « Continuer » répond continuer : %s" % [reponses])

	# Échap > Options : rien de retenu, « Me demander » enfoncé.
	DirAccess.remove_absolute(Relance.chemin_choix)
	var neuf := Relance.creer_le_reglage(debug)
	root.add_child(neuf)
	await process_frame
	var b_demander := neuf.find_child("Rendu_demander", true, false) as Button
	_verifier(b_demander != null and b_demander.button_pressed, "Options, rien de retenu : « Me demander » enfoncé")
	neuf.queue_free()
	Relance.retenir("continuer", debug, "test")

	# Échap > Options : trois boutons, le choix retenu enfoncé, un clic le change.
	var reglage := Relance.creer_le_reglage(debug)
	root.add_child(reglage)
	var b_continuer := reglage.find_child("Rendu_continuer", true, false) as Button
	var b_relancer := reglage.find_child("Rendu_relancer", true, false) as Button
	_verifier(b_continuer != null and b_continuer.button_pressed and reglage.find_child("Rendu_demander", true, false) != null,
		"Options : trois boutons, « Continuer » enfoncé")
	if b_relancer != null:
		b_relancer.pressed.emit()
	_verifier(Relance.choix_retenu() == "relancer", "Options : un clic retient « Relancer »")
	_verifier(lignes.any(func(l: String) -> bool: return "choix retenu (Échap > Options) : Relancer" in l), "journal : le choix des options")
	reglage.queue_free()
	DirAccess.remove_absolute(Relance.chemin_choix)

	# L'accueil sans fenêtre : pas de relance, ni question, une ligne au journal.
	var relance: bool = await Relance.avant_d_ouvrir(self, "essai", false, null)
	_verifier(not relance, "sans fenêtre : le jeu ne se relance pas")
	var vue := lignes.filter(func(l: String) -> bool: return "pas de relance" in l and "sans fenêtre" in l)
	_verifier(not vue.is_empty(), "journal : %s" % (vue[0] if not vue.is_empty() else "aucune ligne « rendu » (%s)" % [lignes]))

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
