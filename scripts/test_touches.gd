extends SceneTree
## =============================================================================
## test_touches.gd — Changer ses touches : Échap > Options > Touches (touches.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_touches.gd
## Carte d'essai. Un fichier abîmé, puis à moitié abîmé : celles d'origine, sans planter.
## Dans le menu : changer une touche au clavier, Échap annule, une touche déjà prise propose
## l'échange, une autre d'un autre contexte se prend sans rien dire, un bouton de souris,
## une ligne remise d'origine. Chaque action jouée avec sa touche ; le journal, la carte et
## une case de sorts avec les nouvelles. Quitter et rouvrir : elles restent. La mort du héros
## et une vieille partie n'y touchent pas. Le thème Arme caché tant qu'on ne l'a pas eue en
## main. Tout remettre d'origine. Au journal. Le fichier du joueur n'est jamais touché.

const Cartes := preload("res://scripts/cartes.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const FICHIER := "user://test_touches.cfg"
const PARTIE := "res://scripts/parties_d_essai/avant_metiers_et_classes.json"
const COPIE := "user://test_touches_partie.json"

var _echecs := 0
var _notes: Array[String] = []
var _touches: Node
var _scene: Node
var _page: Control
var _hud: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Changer ses touches ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _notes.append(t))
	_touches = root.get_node("Touches")
	var chemin_du_joueur: String = _touches.chemin
	_touches.chemin = FICHIER
	DirAccess.remove_absolute(FICHIER)
	_touches.charger()
	_verifier(Catalogue.systeme_actif("touches_du_joueur") == false, "carte du jeu : le système est éteint")
	_verifier(Array(_touches.toutes()).all(_touches.d_origine), "sans fichier : toutes d'origine")
	_verifier(_note("aucun fichier " + FICHIER), "journal : aucun fichier, celles d'origine")
	_abime()
	# La fiche F1 et CARTE_D_ESSAI.md n'annoncent aucune surprise.
	var fiche := FileAccess.get_file_as_string("res://scripts/bdd/data/fiches_essais/touches_du_joueur.json")
	var carte := FileAccess.get_file_as_string("res://CARTE_D_ESSAI.md")
	var section := carte.substr(carte.find("## Changer ses touches"), 1500)
	_verifier(fiche != "" and not "arme" in fiche.to_lower() and not "eue en main" in fiche and not "vol" in fiche.to_lower(),
		"la fiche F1 ne dit rien de l'arme ni du vol")
	_verifier(section.begins_with("## Changer ses touches") and not "arme" in section.substr(0, section.find("\n## ", 5)).to_lower(),
		"CARTE_D_ESSAI.md non plus")
	await _ouvrir()
	await _menu()
	await _jouer()
	await _quitter_et_rouvrir()
	await _mort()
	await _vieille_partie()
	await _remettre_tout()
	_scene.free()
	await _images(2)
	DirAccess.remove_absolute(FICHIER)
	_touches.chemin = chemin_du_joueur
	_touches.charger()
	print("-- journal des touches --")
	for l in _notes.filter(func(l: String) -> bool: return "touches" in l):
		print("  " + l)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Un fichier abîmé ------------------------------------------------------------------

func _abime() -> void:
	print("-- fichier abîmé --")
	var f := FileAccess.open(FICHIER, FileAccess.WRITE)
	f.store_string("[touches]\nversion = {{{ \"\n@@ pas un fichier ]]]")
	f.close()
	_touches.charger()
	_verifier(Array(_touches.toutes()).all(_touches.d_origine), "fichier illisible : toutes d'origine, sans planter")
	_verifier(_note("abîmé"), "journal : le fichier abîmé est dit")
	var c := ConfigFile.new()
	c.set_value("touches", "version", 1)
	c.set_value("actions", "journal", "n'importe quoi")
	c.set_value("actions", "carte", [{"touche": KEY_K, "alt": false, "ctrl": false}])
	c.set_value("actions", "talents", [{"touche": "N"}])
	c.set_value("actions", "fouiller", [{"souris": MOUSE_BUTTON_MIDDLE}])
	c.set_value("actions", "action_d_une_autre_version", [{"touche": KEY_Z}])
	c.save(FICHIER)
	_touches.charger()
	_verifier(_touches.nom("carte") == "K", "à moitié abîmé : la ligne saine est prise (carte : %s)" % _touches.nom("carte"))
	_verifier(_touches.d_origine("journal") and _touches.d_origine("talents") and _touches.d_origine("fouiller"),
		"les lignes abîmées, ou une souris là où elle ne va pas : celles d'origine")
	_verifier(_note("action_d_une_autre_version (action inconnue"), "journal : l'action inconnue est écartée")
	DirAccess.remove_absolute(FICHIER)
	_touches.charger()


# --- Le menu ---------------------------------------------------------------------------

func _ouvrir() -> void:
	Catalogue.choisir_reglages("essai")
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(30)
	_hud = _scene.find_child("Hud", true, false)


# La page Options tient dans l'écran : « Touches » et « Retour » s'y cliquent, le reste défile.
func _options_dans_l_ecran() -> void:
	var menu := _scene.find_child("MenuPause", true, false)
	menu.ouvrir()
	menu.montrer_les_options(true)
	await _images(3)
	var ecran := root.get_visible_rect()
	for nom: String in ["Defile/Options/Touches", "Retour"]:
		var bouton := menu.find_child("PageOptions", true, false).get_node(nom) as Button
		_verifier(bouton.is_visible_in_tree() and ecran.encloses(bouton.get_global_rect()),
			"Options : « %s » est dans l'écran (%s dans %s)" % [bouton.text, bouton.get_global_rect(), ecran.size])
	var defile := menu.find_child("Defile", true, false) as ScrollContainer
	var options := defile.get_node("Options") as Control
	defile.scroll_vertical = 100000
	await _images(3)
	var dernier := options.get_child(-1) as Control
	_verifier(defile.get_global_rect().grow(2.0).encloses(dernier.get_global_rect()),
		"en bas de la page, le dernier réglage se voit en entier (%s)" % dernier.name)
	menu.fermer()
	await _images(2)


func _ouvrir_le_menu() -> Node:
	var menu := _scene.find_child("MenuPause", true, false)
	menu.ouvrir()
	menu.montrer_les_options(true)
	await _images(2)
	var options := menu.find_child("Options", true, false)
	(options.get_node("Touches") as Button).pressed.emit()
	await _images(3)
	_page = menu.find_child("PageTouches", true, false) as Control
	return menu


func _menu() -> void:
	print("-- le menu --")
	await _options_dans_l_ecran()
	var menu := await _ouvrir_le_menu()
	_verifier(_page != null and _page.is_visible_in_tree(), "Échap > Options > Touches : la page est là")
	var themes := _page.get_node("Themes")
	var noms: Array = themes.get_children().map(func(b: Button) -> String: return b.text)
	_verifier(noms == ["Bouger", "Combattre", "Barre de sorts", "Fenêtres", "Essais"],
		"les thèmes, sans l'arme jamais eue en main : %s" % [noms])
	_verifier(not _touches.vus.get("arme", false), "l'arme n'a pas été vue")
	# Partie neuve : aucune ligne d'une surprise pas encore trouvée, dans aucun thème.
	var surprises: PackedStringArray = []
	for theme: Dictionary in _touches.themes():
		_page.choisir_le_theme(theme["id"])
		await _images(2)
		for ligne in _page.find_children("Touche_*", "Button", true, false):
			if _touches.cachee(String(ligne.name).trim_prefix("Touche_")):
				surprises.append(ligne.name)
	_verifier(surprises.is_empty() and _touches.cachee("arme_ranger") and _touches.cachee("vue_libre"),
		"partie neuve : aucune ligne cachée (arme, vue libre en vol) ne se montre %s" % [surprises])
	var titres: Array = _page.get_node("Themes").get_children().map(func(b: Button) -> String: return b.text)
	_verifier(not "En vol" in titres and not "Arme" in titres, "ni leur thème")
	# Une touche qu'une surprise tient : le joueur la prend, la surprise cède, et rien ne le dit.
	_page.choisir_le_theme("bouger")
	await _images(2)
	var avant_les_notes := _notes.size()
	_clic("Touche_avancer")
	await _appui(_touche(KEY_T))
	var dit: String = (_page.get_node("Message") as Label).text
	_verifier(_touches.nom("avancer") == "T" and not _page.attend() and not (_page.get_node("Conflit") as Control).visible
		and not "prise" in dit, "partie neuve, T pour Avancer : pris, sans refus ni échange (« %s »)" % dit)
	_verifier(_touches.nom("arme_ranger") != "T" and _touches.evenements("arme_ranger").size() == 1
		and _touches.conflits("arme_ranger", _touches.evenements("arme_ranger")[0]).is_empty(),
		"la surprise a cédé T pour une touche libre (%s)" % _touches.nom("arme_ranger"))
	var bavardes := _notes.slice(avant_les_notes).filter(func(l: String) -> bool:
		return "arme" in l or "Ranger" in l or "cach" in l or "surprise" in l or "2 changées" in l)
	_verifier(bavardes.is_empty(), "le journal de partie n'en dit rien %s" % [bavardes])
	_ligne("Origine_avancer").pressed.emit()
	await _images(2)
	_verifier(_touches.d_origine("avancer"), "Avancer remis d'origine")

	# Changer : clic sur la ligne, la touche suivante est prise.
	_page.choisir_le_theme("fenetres")
	await _images(2)
	_clic("Touche_journal")
	_verifier(_page.attend(), "clic sur « Journal » : la ligne attend sa touche")
	await _appui(_touche(KEY_K))
	_verifier(_touches.nom("journal") == "K" and not _page.attend(), "Journal : K (était J)")
	_verifier(_ligne("Touche_journal").text == "K", "la ligne écrit K")
	_verifier(not _ligne("Origine_journal").disabled, "« ↺ » s'allume pour la ligne changée")
	_verifier(_lu("journal") == [{"touche": KEY_K, "alt": false, "ctrl": false}], "écrite dans le fichier")

	# Échap annule ; le menu reste ouvert.
	_page.choisir_le_theme("bouger")
	await _images(2)
	_clic("Touche_avancer")
	await _appui(_touche(KEY_ESCAPE))
	_verifier(_touches.d_origine("avancer") and not _page.attend(), "Échap annule : Avancer garde sa touche")
	_verifier(_page.is_visible_in_tree() and menu.est_ouvert(), "Échap n'a pas fermé la page")
	_verifier(_note("avancer : annulé (Échap)"), "journal : l'annulation")

	# Une touche déjà prise : il le dit, et propose d'échanger.
	_page.choisir_le_theme("fenetres")
	await _images(2)
	_clic("Touche_carte")
	await _appui(_touche(KEY_K))
	var message: String = (_page.get_node("Message") as Label).text
	_verifier((_page.get_node("Conflit") as Control).visible and "sert déjà à « Journal »" in message,
		"K pour la carte : « %s »" % message)
	_verifier(_touches.nom("carte") == "M", "rien ne change avant la réponse")
	(_page.get_node("Conflit/Echanger") as Button).pressed.emit()
	await _images(2)
	_verifier(_touches.nom("carte") == "K" and _touches.nom("journal") == "M", "échangées : carte K, journal M")
	_verifier(_note("échange : carte M → K ; journal K → M"), "journal : l'échange")
	# Échap refuse un échange proposé.
	_clic("Touche_inventaire")
	await _appui(_touche(KEY_K))
	await _appui(_touche(KEY_ESCAPE))
	_verifier(_touches.nom("inventaire") == "B" and _touches.nom("carte") == "K", "Échap refuse l'échange : rien ne change")

	# Une touche d'un autre contexte se prend sans rien dire : T est à l'arme.
	_page.choisir_le_theme("barre")
	await _images(2)
	_clic("Touche_sort_1")
	await _appui(_touche(KEY_T))
	_verifier(_touches.nom("sort_1") == "T" and not (_page.get_node("Conflit") as Control).visible,
		"case 1 : T, sans conflit (T est à l'arme, ailleurs)")
	# Un bouton de la souris.
	_clic("Touche_sort_2")
	await _appui(_bouton(MOUSE_BUTTON_MIDDLE))
	_verifier(_touches.nom("sort_2") == "Clic milieu", "case 2 : le clic milieu (%s)" % _touches.nom("sort_2"))
	# Le clic gauche reste à la caméra : il annule.
	_clic("Touche_sort_3")
	await _appui(_bouton(MOUSE_BUTTON_LEFT))
	_verifier(_touches.nom("sort_3") == "3" and not _page.attend(), "clic gauche : annulé, la case 3 garde 3")
	# Une ligne remise d'origine.
	_ligne("Origine_sort_1").pressed.emit()
	await _images(2)
	_verifier(_touches.nom("sort_1") == "1" and _ligne("Origine_sort_1").disabled, "« ↺ » : la case 1 reprend 1")
	_verifier(_note("sort_1 remise d'origine : T → 1"), "journal : la remise d'origine")
	# Une touche lue touche par touche ne prend pas la souris.
	_page.choisir_le_theme("combattre")
	await _images(2)
	_clic("Touche_fouiller")
	await _appui(_bouton(MOUSE_BUTTON_MIDDLE))
	_verifier(_page.attend() and _touches.nom("fouiller") == "F", "Parler, fouiller : le clic milieu refusé, la ligne attend encore")
	await _appui(_touche(KEY_ESCAPE))
	menu.fermer()
	await _images(2)


# --- Jouer ----------------------------------------------------------------------------

func _jouer() -> void:
	print("-- jouer --")
	# Le journal à M, la carte à K, la case 2 au clic milieu.
	_hud._fermer_tous_les_panneaux()
	await _images(2)
	await _appui(_touche(KEY_M))
	_verifier(_hud.panneau_ouvert == _hud.panneau_journal, "M ouvre le journal")
	await _appui(_touche(KEY_M))
	_verifier(_hud.panneau_ouvert == null, "M le ferme")
	await _appui(_touche(KEY_J))
	_verifier(_hud.panneau_ouvert == null, "J n'ouvre plus rien")
	var carte := [false]
	_hud.carte_demandee.connect(func() -> void: carte[0] = true)
	await _appui(_touche(KEY_K))
	_verifier(carte[0], "K demande la carte")
	var grande := _scene.get_node_or_null("Carte")
	if grande != null and grande.est_ouverte():
		await _appui(_touche(KEY_ESCAPE))
	var cases := [-1]
	_hud.sort_demande.connect(func(i: int) -> void: cases[0] = i)
	await _appui(_bouton(MOUSE_BUTTON_MIDDLE))
	_verifier(cases[0] == 1, "le clic milieu déclenche la case 2 (%d)" % cases[0])
	_verifier(_hud.emplacements_sorts[1].etiquette_numero.text == "Clic milieu", "la case 2 écrit « Clic milieu »")
	_verifier(NomsDeTouches.dans("Le journal : {journal}, la carte : {carte}", []) == "Le journal : M, la carte : K",
		"les textes écrivent les nouvelles touches")
	_hud._fermer_tous_les_panneaux()
	await _images(2)


# --- Quitter, rouvrir ----------------------------------------------------------------

func _quitter_et_rouvrir() -> void:
	print("-- quitter et rouvrir --")
	_scene.free()
	await _images(2)
	for action in _touches.toutes():
		_touches._poser(action, _touches.origine(action))  # comme un jeu qui vient de s'ouvrir
	_touches.charger()
	_verifier(_touches.nom("journal") == "M" and _touches.nom("carte") == "K" and _touches.nom("sort_2") == "Clic milieu",
		"rouvert : journal M, carte K, case 2 clic milieu")
	_verifier(_touches.d_origine("avancer") and _touches.d_origine("sort_1"), "les autres d'origine")
	# Sans carte : chaque touche n'ouvre rien, elle dit seulement son action.
	# Chaque action, avec sa touche du moment.
	var muettes: PackedStringArray = []
	for action in _touches.toutes():
		for e: InputEvent in _touches.evenements(action):
			var appui := e.duplicate() as InputEvent
			_presser(appui, true)
			Input.flush_buffered_events()
			if not Input.is_action_pressed(action):
				muettes.append("%s (%s)" % [action, _touches.nom_de(e)])
			_presser(appui.duplicate(), false)
			Input.flush_buffered_events()
			Input.action_release(action)
	_verifier(muettes.is_empty(), "chaque action répond à sa touche (%d actions) %s" % [_touches.toutes().size(), muettes])
	await _ouvrir()
	await _appui(_touche(KEY_M))
	_verifier(_hud.panneau_ouvert == _hud.panneau_journal, "rouvert : M ouvre le journal")
	_hud._fermer_tous_les_panneaux()
	await _images(2)


# --- La mort du héros, une vieille partie --------------------------------------------

func _mort() -> void:
	print("-- la mort du héros --")
	var avant := FileAccess.get_file_as_string(FICHIER)
	var joueur := _scene.find_child("Player", true, false)
	joueur.get_node("CombatJoueur").tuer(true)
	await _images(240)
	_verifier(not root.get_node("Joueur").personnage.est_vivant() or _note("mort"), "le héros est mort")
	_verifier(_touches.nom("journal") == "M" and _touches.nom("carte") == "K", "après la mort : journal M, carte K")
	_verifier(FileAccess.get_file_as_string(FICHIER) == avant, "la mort ne touche pas au fichier des touches")
	for reste: Variant in [_scene, current_scene]:
		if is_instance_valid(reste):
			(reste as Node).free()
	await _images(2)


func _vieille_partie() -> void:
	print("-- une vieille partie --")
	DirAccess.remove_absolute(COPIE)
	DirAccess.copy_absolute(PARTIE, COPIE)
	var auto: Node = root.get_node("Sauvegarde")
	var chemin: String = auto.chemin
	auto.chemin = COPIE
	auto.demarrer()
	await _ouvrir()
	await _images(30)
	_verifier(auto.actif, "la vieille partie est relue")
	_verifier(_touches.nom("journal") == "M" and _touches.nom("carte") == "K", "avec la vieille partie : journal M, carte K")
	_scene.free()
	await _images(2)
	var ecrite := FileAccess.get_file_as_string(COPIE)
	_verifier(ecrite != "" and not "sort_2" in ecrite and not "test_touches" in ecrite,
		"la partie écrite ne garde pas les touches : elles sont à part")
	auto.actif = false
	auto._automatique = false
	auto.chemin = chemin
	DirAccess.remove_absolute(COPIE)
	await _ouvrir()


# --- L'arme, tout d'origine ----------------------------------------------------------

func _remettre_tout() -> void:
	print("-- l'arme, puis tout d'origine --")
	_touches.voir("arme")
	var menu := await _ouvrir_le_menu()
	var themes: Array = _page.get_node("Themes").get_children().map(func(b: Button) -> String: return b.text)
	_verifier("Arme" in themes, "eue en main : le thème Arme se montre (%s)" % [themes])
	_page.choisir_le_theme("arme")
	await _images(2)
	var libre: String = _touches.nom("arme_ranger")
	_verifier(_ligne("Touche_arme_ranger").text == libre and libre != "T" and _ligne("Touche_arme_lancer").text == "G ou 2",
		"l'arme trouvée : ranger sur %s (T était prise), G ou 2 pour lancer" % libre)
	var montre: String = (_page.get_node("Message") as Label).text
	_verifier("« Ranger ou reprendre » : %s" % libre in montre, "la page le montre : « %s »" % montre)
	_verifier(_note("se montre avec %s : sa touche d'avant était prise" % libre), "journal, une fois trouvée : la touche reçue")
	var fichier := ConfigFile.new()
	fichier.load(FICHIER)
	_verifier(fichier.get_value("vus", "arme", false) == true, "« vue » est gardée dans le fichier des touches")
	(_page.find_child("ToutRemettre", true, false) as Button).pressed.emit()
	await _images(2)
	_verifier(Array(_touches.toutes()).all(_touches.d_origine), "tout remettre d'origine : toutes d'origine")
	fichier = ConfigFile.new()
	fichier.load(FICHIER)
	_verifier(not fichier.has_section("actions"), "le fichier n'a plus aucune touche changée")
	_verifier(_note("toutes remises d'origine : "), "journal : tout d'origine")
	_verifier(_note("Options > Touches ouvert") and _note("page ouverte, thèmes"), "journal : la page ouverte")
	menu.fermer()
	await _images(2)


# --- Outils ----------------------------------------------------------------------------

func _touche(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	return e


func _bouton(index: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.position = Vector2(640, 360)
	e.global_position = e.position
	return e


func _presser(e: InputEvent, oui: bool) -> void:
	if e is InputEventKey:
		e.pressed = oui
	elif e is InputEventMouseButton:
		e.pressed = oui
		if oui:
			e.button_mask = 1 << (e.button_index - 1)
	Input.parse_input_event(e)


func _appui(e: InputEvent) -> void:
	_presser(e, true)
	Input.flush_buffered_events()
	await _images(2)
	var relache := e.duplicate() as InputEvent
	_presser(relache, false)
	Input.flush_buffered_events()
	await _images(2)


func _ligne(nom: String) -> Button:
	return _page.find_child(nom, true, false) as Button


func _clic(nom: String) -> void:
	var b := _ligne(nom)
	if b == null:
		_verifier(false, "la ligne %s existe" % nom)
		return
	b.pressed.emit()


func _lu(action: String) -> Variant:
	var f := ConfigFile.new()
	f.load(FICHIER)
	return f.get_value("actions", action, null)


func _note(morceau: String) -> bool:
	return _notes.any(func(l: String) -> bool: return morceau in l)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
