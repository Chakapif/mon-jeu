extends RefCounted
## =============================================================================
## relance_rendu.gd — Nos cartes s'ouvrent dans le rendu où elles ont été réglées
## =============================================================================
## project.godot ne nomme aucun rendu : lancé depuis l'éditeur (F5), le jeu prend Forward+,
## alors que nos lanceurs, nos photos et nos réglages de lumière sont en gl_compatibility.
## En ouvrant une de nos cartes depuis l'accueil (scripts/accueil.gd), si le rendu n'est pas le
## bon, le jeu lance une nouvelle instance avec « --rendering-method <rendu> », qui rouvre la
## carte choisie, puis se ferme. Rien n'est ouvert à l'accueil : la carte d'avant a été écrite
## en y arrivant. En revenant à une carte du game designer, il se relance dans le rendu d'origine :
## l'image de ses cartes ne change pas. Valeurs : scripts/bdd/data/rendu.json.
##
## Rien ne se relance sans l'accord du joueur : la première fois, une question à deux boutons
## (« Relancer avec le bon rendu », « Continuer comme ça ») ; la réponse est retenue
## (user://rendu.cfg) et se change dans Échap > Options, sous la qualité de l'image.
##
## Jamais de boucle : le jeu relancé porte « --rendu-relance=<origine>,<voulu> » ; s'il n'a
## toujours pas le rendu voulu, il joue quand même et l'écrit au journal.
## Rien sans fenêtre (--headless), ni si le lancement nomme un rendu (--rendering-method ou
## --rendering-driver), ni si MON_JEU_RELANCE=non (essais du serveur, outils/godot-tour).
## L'essentiel ne dépend d'aucune lecture du système : --path (le vrai dossier du projet, sauf
## dans un jeu exporté), le rendu, le drapeau et la carte sont toujours donnés. Les autres options
## d'origine sont reprises quand on les retrouve (/proc sous Linux). Si la nouvelle instance ne part
## pas ou s'arrête aussitôt, on reste : une ligne à l'écran, une au journal, la carte s'ouvre.

const Cartes := preload("res://scripts/cartes.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const CHEMIN := "res://scripts/bdd/data/rendu.json"
const DRAPEAU := "--rendu-relance="
## Après une relance faite pour la découverte guidée (accueil.gd l'ouvre).
const DECOUVERTE := "--rendu-decouverte"
const EXPRES := ["--rendering-method", "--rendering-driver"]
const ECHEC := "Le redémarrage n'a pas marché : on joue avec l'image de ce lancement."
## Secondes pendant lesquelles la nouvelle instance doit tenir avant qu'on se ferme.
const TENIR_S := 2.0
## Le dernier échec de relance, montré par l'accueil sur l'écran de chargement ; "" sinon.
static var echec := ""
## Le choix retenu du joueur : "" (demander), "relancer" ou "continuer". Un test le déplace.
static var chemin_choix := "user://rendu.cfg"
const CHOIX := {"": "Me demander", "relancer": "Relancer avec le bon rendu", "continuer": "Continuer comme ça"}
const QUESTION := "Cette carte a été réglée pour un autre rendu de l'image : ici, elle sera moins belle.\nAvec le bon rendu, la fenêtre du jeu va se fermer puis se rouvrir toute seule sur cette carte."
const MESSAGE := "Le jeu redémarre une fois pour avoir la même image que chez l'équipe.\n\nIl revient tout seul sur la carte choisie. Laisse faire, cela prend quelques secondes."


static func reglages() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return lu if lu is Dictionary else {"actif": false}


## Le rendu que veut [param carte] : celui des données pour nos cartes, "" pour les autres.
static func rendu_voulu(carte: String, r: Dictionary) -> String:
	if carte in r.get("cartes", []):
		return r["rendu"]
	if r.get("mondes_comme_essai", false) and Cartes.CARTES.has(carte) \
			and String(Cartes.CARTES[carte].get("reglages", "")).begins_with("essai+" + Monde.PREFIXE):
		return r["rendu"]
	return ""


## [origine, voulu] du drapeau d'une relance déjà faite, ou [] .
static func drapeau(utilisateur: PackedStringArray) -> PackedStringArray:
	for a in utilisateur:
		if a.begins_with(DRAPEAU):
			var p := a.substr(DRAPEAU.length()).split(",")
			if p.size() == 2:
				return p
	return PackedStringArray()


## Ce qu'il faut faire en ouvrant [param carte]. Rend {relancer, rendu, pourquoi}.
## Fonction pure : le test lui donne tout ce qu'elle lit.
static func decider(carte: String, actuel: String, moteur: PackedStringArray,
		utilisateur: PackedStringArray, ecran: String, env_relance: String, r: Dictionary) -> Dictionary:
	var non := func(pourquoi: String) -> Dictionary: return {"relancer": false, "rendu": actuel, "pourquoi": pourquoi}
	if not r.get("actif", false):
		return non.call("relance coupée dans rendu.json")
	if ecran == "headless":
		return non.call("sans fenêtre (--headless)")
	if env_relance == "non":
		return non.call("relance coupée par MON_JEU_RELANCE=non")
	var d := drapeau(utilisateur)
	var voulu := rendu_voulu(carte, r)
	if voulu == "" and not d.is_empty():
		voulu = d[0]  # retour à une carte du game designer : le rendu d'origine
	if voulu == "":
		return non.call("carte %s : elle garde le rendu du lancement" % carte)
	if voulu == actuel:
		return non.call("déjà le bon rendu")
	if d.is_empty():
		for a in moteur:
			if a in EXPRES or a.begins_with("--rendering-method=") or a.begins_with("--rendering-driver="):
				return non.call("rendu choisi exprès au lancement (%s)" % a)
	elif d[1] == voulu:
		return non.call("toujours %s après une relance vers %s : on joue quand même" % [actuel, voulu])
	return {"relancer": true, "rendu": voulu, "pourquoi": "%s au lieu de %s" % [actuel, voulu]}


## Les arguments du jeu relancé : ceux d'origine, sans ce qui reliait à l'éditeur ni notre
## ancien choix de rendu, plus le rendu voulu, la carte et le drapeau.
static func arguments(carte: String, actuel: String, voulu: String, moteur: PackedStringArray,
		utilisateur: PackedStringArray, decouverte: bool, r: Dictionary, dossier: String) -> PackedStringArray:
	var d := drapeau(utilisateur)
	var origine := actuel if d.is_empty() else d[0]
	var editeur: Dictionary = r.get("editeur", {})
	var sortie := PackedStringArray()
	if dossier != "":
		sortie.append_array(["--path", dossier])
	var i := 0
	while i < moteur.size():
		var a := moteur[i]
		if a == "--path":
			i += 2  # remis plus haut, avec le vrai dossier
			continue
		if editeur.has(a):
			i += 1 + int(editeur[a])
			continue
		if not d.is_empty() and a == "--rendering-method":
			i += 2  # le nôtre : une relance ne part que d'un lancement qui n'en nommait pas
			continue
		sortie.append(a)
		i += 1
	if voulu != origine:
		sortie.append_array(["--rendering-method", voulu])
	sortie.append("--")
	for a in utilisateur:
		if not (a.begins_with("--carte=") or a.begins_with(DRAPEAU) or a == DECOUVERTE):
			sortie.append(a)
	sortie.append(DECOUVERTE if decouverte else "--carte=" + carte)
	sortie.append("%s%s,%s" % [DRAPEAU, origine, voulu])
	return sortie


## Le jeu lancé depuis l'éditeur (F5 lui passe ces options), pour le journal : le jeu relancé
## n'est plus relié à lui. (« editor_runtime » ne le dit pas : vrai aussi hors de l'éditeur, essai 032623.)
static func depuis_l_editeur(moteur: PackedStringArray) -> bool:
	return moteur.has("--editor-pid") or moteur.has("--remote-debug")


## Les options du moteur au lancement, avant « -- ». OS.get_cmdline_args() n'a plus celles que
## Godot a déjà lues (--path, --audio-driver, --quit-after... : essai 032623) ; sous Linux, on les
## relit dans /proc/self/cmdline. Ailleurs, on garde ce qu'il rend. Rend [options, source].
static func options_du_lancement() -> Array:
	var brut := PackedByteArray()
	var f := FileAccess.open("/proc/self/cmdline", FileAccess.READ) if OS.get_name() == "Linux" else null
	if f != null:
		brut = f.get_buffer(1 << 16)  # la taille d'un fichier de /proc se lit 0 : on lit sans elle
	if not brut.is_empty():
		var tout := _morceaux(brut)
		var options := PackedStringArray()
		for i in range(1, tout.size()):
			if tout[i] == "--" or tout[i] == "++":
				break
			options.append(tout[i])
		return [options, "/proc/self/cmdline"]
	return [OS.get_cmdline_args(), "OS.get_cmdline_args (sans les options déjà lues par Godot)"]


## Le vrai dossier du projet ; "" dans un jeu exporté, qui n'en a pas.
static func dossier_du_projet() -> String:
	return "" if OS.has_feature("template") else ProjectSettings.globalize_path("res://").trim_suffix("/")


static func _morceaux(brut: PackedByteArray) -> PackedStringArray:
	var sortie := PackedStringArray()
	var debut := 0
	for i in brut.size():
		if brut[i] == 0:
			sortie.append(brut.slice(debut, i).get_string_from_utf8())
			debut = i + 1
	if debut < brut.size():
		sortie.append(brut.slice(debut).get_string_from_utf8())
	return sortie


## Une ligne au journal au démarrage d'un jeu relancé : le rendu obtenu.
static func noter_le_depart(debug: Node) -> void:
	var d := drapeau(OS.get_cmdline_user_args())
	if d.is_empty():
		return
	var actuel := RenderingServer.get_current_rendering_method()
	debug.noter("rendu", "après relance : rendu %s (avant %s, voulu %s), arguments %s -- %s" % [
		actuel, d[0], d[1], " ".join(options_du_lancement()[0]), " ".join(OS.get_cmdline_user_args())])
	if actuel != d[1]:
		debug.noter("rendu", "toujours %s au lieu de %s après la relance : on joue quand même" % [actuel, d[1]])


static func choix_retenu() -> String:
	var f := ConfigFile.new()
	f.load(chemin_choix)  # absent : on demandera
	var c := String(f.get_value("rendu", "choix", ""))
	return c if CHOIX.has(c) else ""


static func retenir(choix: String, debug: Node, d_ou: String) -> void:
	var f := ConfigFile.new()
	f.load(chemin_choix)
	f.set_value("rendu", "choix", choix)
	var e := f.save(chemin_choix)
	debug.noter("rendu", "choix retenu (%s) : %s%s" % [d_ou, CHOIX[choix], "" if e == OK else ", NON ENREGISTRÉ (erreur %d)" % e])


## La question, sur [param parent]. Rend "relancer" ou "continuer" (fermer la fenêtre : continuer).
static func demander(parent: Node) -> String:
	var boite := ConfirmationDialog.new()
	boite.name = "QuestionRendu"
	boite.title = "L'image du jeu"
	boite.dialog_text = QUESTION
	boite.dialog_autowrap = true
	boite.ok_button_text = CHOIX["relancer"]
	boite.cancel_button_text = CHOIX["continuer"]
	boite.exclusive = true
	var reponse := [""]
	boite.confirmed.connect(func() -> void: reponse[0] = "relancer")
	boite.canceled.connect(func() -> void:
		if reponse[0] == "":
			reponse[0] = "continuer")
	parent.add_child(boite)
	boite.popup_centered(Vector2i(640, 200))
	boite.get_ok_button().grab_focus()
	while reponse[0] == "":
		await parent.get_tree().process_frame
	boite.queue_free()
	return reponse[0]


## La rangée d'Échap > Options : trois boutons, celui du choix retenu enfoncé.
static func creer_le_reglage(debug: Node) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.name = "RenduDesCartes"
	var titre := Label.new()
	titre.theme_type_variation = &"Titre"
	titre.add_theme_font_size_override("font_size", 20)
	titre.text = "Rendu de nos cartes"
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(titre)
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", 8)
	colonne.add_child(rangee)
	var groupe := ButtonGroup.new()
	for c: String in CHOIX:
		var bouton := Button.new()
		bouton.name = "Rendu_" + (c if c != "" else "demander")
		bouton.text = CHOIX[c]
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouton.custom_minimum_size.y = 40
		BoutonCadre.habiller([bouton])  # l'allure des autres boutons d'Options, enfoncé compris
		rangee.add_child(bouton)
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.set_pressed_no_signal(c == choix_retenu())
		bouton.pressed.connect(retenir.bind(c, debug, "Échap > Options"))
	return colonne


## Appelé par l'accueil avant d'ouvrir [param carte]. Vrai : le jeu va se relancer, ne rien ouvrir.
static func avant_d_ouvrir(arbre: SceneTree, carte: String, decouverte: bool, ecrit: Label) -> bool:
	var debug := arbre.root.get_node("Debug")
	echec = ""
	var r := reglages()
	var actuel := RenderingServer.get_current_rendering_method()
	var lu := options_du_lancement()
	var moteur: PackedStringArray = lu[0]
	var utilisateur := OS.get_cmdline_user_args()
	var vues := moteur
	if lu[1] != "/proc/self/cmdline" and actuel != ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus"):
		vues = moteur + PackedStringArray(["--rendering-method", actuel])  # pas celui du projet : choisi exprès
	var choix := decider(carte, actuel, vues, utilisateur, DisplayServer.get_name(),
			OS.get_environment("MON_JEU_RELANCE"), r)
	if not choix["relancer"]:
		debug.noter("rendu", "carte %s, rendu %s, pas de relance : %s" % [carte, actuel, choix["pourquoi"]])
		return false
	var retenu := choix_retenu()
	debug.noter("rendu", "carte %s : rendu trouvé %s, voulu %s, choix retenu : %s" % [carte, actuel, choix["rendu"], CHOIX[retenu]])
	if retenu == "":
		retenu = await demander(arbre.root)
		retenir(retenu, debug, "question à l'accueil")
	if retenu == "continuer":
		debug.noter("rendu", "carte %s ouverte en %s : le joueur continue comme ça" % [carte, actuel])
		return false
	var args := arguments(carte, actuel, choix["rendu"], moteur, utilisateur, decouverte, r, dossier_du_projet())
	var editeur := depuis_l_editeur(moteur)
	var fichier: String = Cartes.CARTES[carte]["sauvegarde"] if Cartes.CARTES.has(carte) else ""
	debug.noter("rendu", "relance : carte %s%s, rendu %s -> %s (%s)%s, partie %s, arguments %s" % [
		carte, " (découverte)" if decouverte else "", actuel, choix["rendu"], choix["pourquoi"],
		", depuis l'éditeur : le jeu relancé ne sera plus relié à lui" if editeur else "",
		fichier if FileAccess.file_exists(fichier) else "pas encore commencée", " ".join(args)])
	debug.noter("rendu", "options d'origine (%s) : %s" % [lu[1], " ".join(moteur)])
	if ecrit != null:
		ecrit.text = MESSAGE
	for i in 3:
		await arbre.process_frame
	var DossierDeTest := load("res://scripts/dossier_de_test.gd")
	DossierDeTest.passer_la_main(arbre, true)
	var pid := OS.create_instance(args)
	var tenu := pid > 0
	if tenu:
		await arbre.create_timer(TENIR_S).timeout
		tenu = OS.is_process_running(pid)
	if not tenu:
		DossierDeTest.passer_la_main(arbre, false)
		echec = ECHEC
		debug.noter("rendu", "relance ratée (%s) : on reste en %s, carte %s ouverte dans ce lancement" % [
			"nouvelle instance refusée" if pid <= 0 else "pid %d arrêté en moins de %.0f s" % [pid, TENIR_S], actuel, carte])
		return false
	debug.noter("rendu", "nouvelle instance pid %d, toujours là après %.0f s : ce lancement se ferme" % [pid, TENIR_S])
	arbre.quit()
	return true
