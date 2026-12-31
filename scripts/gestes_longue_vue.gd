extends RefCounted
## =============================================================================
## gestes_longue_vue.gd — Les gestes d'un joueur avec sa longue-vue, pour les tests
## =============================================================================
## De vraies touches, de vrais clics, un vrai glisser, sur la carte ouverte. Partagé par
## test_longue_vue_gestes.gd et test_longue_vue_partout.gd.
## Ne se sert que de ce qui existait déjà le 30/12 à midi (version 8b631b21e) : copié dans une
## version d'avant, il y rejoue les mêmes gestes.
##   var gestes := Gestes.new(arbre, verifier)   # verifier : func(ok: bool, texte: String)
##   await gestes.comme_dans_son_journal("grand siège")

const VUE := "longue_vue"
const CASE := 4  # la cinquième : Alt + 5
const LARGEUR := 1100  # largeur des photos

var photos := ""  # dossier où ranger une image de chaque moment ; "" : aucune
var _arbre: SceneTree
var _verifier: Callable


func _init(arbre: SceneTree, verifier: Callable) -> void:
	_arbre = arbre
	_verifier = verifier


func joueur() -> Node:
	return _arbre.root.get_node("Joueur")


func hud() -> CanvasLayer:
	return _arbre.current_scene.get_node("Hud")


func heros() -> CharacterBody3D:
	return _arbre.current_scene.get_node("Player")


func vol() -> Node:
	return heros().get_node("VolMJ")


func vue() -> Node:
	return _arbre.current_scene.get_node("LongueVue")


# --- Les touches et la souris -------------------------------------------------------------

func images(n := 4) -> void:
	for i in n:
		await _arbre.process_frame


## Attend que [param vrai] le devienne, en pas de physique ; en images si le jeu est en pause.
func jusqu_a(vrai: Callable, au_plus := 600) -> bool:
	for i in au_plus:
		if vrai.call():
			return true
		if _arbre.paused:
			await _arbre.process_frame
		else:
			await _arbre.physics_frame
	return vrai.call()


func tenir(code: Key, appuyee: bool, alt := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.alt_pressed = alt
	e.pressed = appuyee
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await images()


func appuyer(code: Key, alt := false) -> void:
	await tenir(code, true, alt)
	await tenir(code, false, alt)
	await images()


func _bouger(ou: Vector2, masque := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = masque
	e.position = ou
	e.global_position = ou
	e.relative = Vector2(20, 20)
	_arbre.root.push_input(e, true)


func _bouton(ou: Vector2, bouton: MouseButton, appuye: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = appuye
	e.position = ou
	e.global_position = ou
	_arbre.root.push_input(e, true)


func cliquer(sur: Control, bouton: MouseButton) -> void:
	var ou := sur.get_global_rect().get_center()
	_bouger(ou)
	_bouton(ou, bouton, true)
	await images(2)
	_bouton(ou, bouton, false)
	await images()


func glisser(de: Control, vers: Control) -> void:
	var depart := de.get_global_rect().get_center()
	var but := vers.get_global_rect().get_center()
	_bouger(depart)
	_bouton(depart, MOUSE_BUTTON_LEFT, true)
	_bouger(depart + Vector2(14, -14), MOUSE_BUTTON_MASK_LEFT)
	await images(2)
	_bouger(but, MOUSE_BUTTON_MASK_LEFT)
	_bouton(but, MOUSE_BUTTON_LEFT, false)
	await images()


## Le clic droit, comme le système l'annonce : la visée regarde s'il est encore tenu.
func droit(appuye: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = appuye
	e.position = _arbre.root.get_final_transform() * Vector2(640, 300)
	Input.parse_input_event(e)
	Input.flush_buffered_events()


# --- Où elle est à l'écran ----------------------------------------------------------------

func case_du_sac() -> Control:
	for case: Control in hud().grille_objets.get_children():
		if case.get("cle") == VUE and case.is_visible_in_tree():
			return case
	return null


func case_du_profil() -> Control:
	return hud().panneau_equipement.find_child(VUE, true, false).get_child(0)


func case_de_la_barre() -> Control:
	return hud()._barre_objets.get_child(CASE)


## B, un clic droit sur elle, B.
func clic_dans_le_sac() -> void:
	await appuyer(KEY_B)
	var case := case_du_sac()
	if case != null:
		await cliquer(case, MOUSE_BUTTON_RIGHT)
	await appuyer(KEY_B)


## C, un clic sur elle, C.
func clic_dans_le_profil(bouton: MouseButton) -> void:
	await appuyer(KEY_C)
	await cliquer(case_du_profil(), bouton)
	await appuyer(KEY_C)


## C, on la tire du profil jusqu'à la cinquième case de la barre, C.
func poser_dans_la_barre() -> void:
	await appuyer(KEY_C)
	await glisser(case_du_profil(), case_de_la_barre())
	await appuyer(KEY_C)


# --- Les gestes ---------------------------------------------------------------------------

func debout() -> bool:
	return heros().is_on_floor() and heros().is_physics_processing() and not vol().actif()


## Rien en main, rien d'ouvert, les pieds au sol.
func au_repos() -> void:
	joueur().tenir_la_longue_vue(false)
	hud()._fermer_tous_les_panneaux()
	await jusqu_a(debout, 1200)


func _etat() -> String:
	return "en main %s, au sol %s, physique %s, vol %s, pause %s, en %s" % [joueur().longue_vue_en_main, heros().is_on_floor(),
		heros().is_physics_processing(), vol().etat, _arbre.paused, heros().global_position.snappedf(0.1)]


## Espace tenu jusqu'à deux mètres plus haut. Vrai s'il vole.
func voler(photo := "") -> bool:
	await jusqu_a(debout, 1200)
	await tenir(KEY_SPACE, true)
	var envole := await jusqu_a(vol().actif, 120)
	var bas := heros().global_position.y
	var monte := envole and await jusqu_a(func() -> bool: return heros().global_position.y > bas + 2.0, 120)
	if photo != "":
		await photographier(photo)
	if not monte:
		print("        pas de vol : ", _etat())
	await tenir(KEY_SPACE, false)
	return monte


## Clic droit tenu, cinq crans de molette, clic gauche : une remarque avec son image, Entrée.
func viser(photo := "") -> bool:
	droit(true)
	if not await jusqu_a(vue().est_ouverte, 120):
		print("        pas de visée : ", _etat())
		droit(false)
		return false
	var avant: float = vue().zoom()
	for i in 5:
		_bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP, true)
		_bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP, false)
	await images(30)
	var ok: bool = vue().zoom() > avant * 2.0 and _arbre.paused
	# Le zoom est gardé d'une visée à l'autre (longue_vue.gd) : après beaucoup de visées, il
	# bute sur sa borne, là où il n'y a plus rien à voir de plus près. Il répond alors en reculant.
	if not ok and _arbre.paused:
		var au_bout: float = vue().zoom()
		for i in 5:
			_bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_DOWN, true)
			_bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_DOWN, false)
		await images(30)
		ok = vue().zoom() < au_bout / 2.0
		print("        zoom à sa borne (×%.1f) : en reculant, ×%.1f" % [au_bout, vue().zoom()])
	if photo != "":
		await photographier(photo)
	if not ok:
		print("        zoom de ×%.1f à ×%.1f, pause %s" % [avant, vue().zoom(), _arbre.paused])
	ok = await _envoyer_une_remarque() and ok
	droit(false)
	return await jusqu_a(func() -> bool: return not vue().est_ouverte() and not _arbre.paused, 240) and ok


func _envoyer_une_remarque() -> bool:
	var chat := _arbre.get_first_node_in_group("terminal")
	if chat == null:  # la carte de jeu n'a pas de chat : on vise, sans remarque
		return true
	chat.dossier = OS.get_cache_dir().path_join("test_gestes_longue_vue")
	chat._numero = -1
	if DisplayServer.get_name() == "headless":
		chat.prendre_image = func() -> Image: return Image.create(64, 36, false, Image.FORMAT_RGB8)
	_bouton(Vector2(640, 300), MOUSE_BUTTON_LEFT, true)
	_bouton(Vector2(640, 300), MOUSE_BUTTON_LEFT, false)
	if not await jusqu_a(chat.est_ouvert, 120):
		return false
	chat._ligne.text = "un essai de remarque"
	await appuyer(KEY_ENTER)
	await images(20)
	var lignes := FileAccess.get_file_as_string(chat.dossier.path_join("du_joueur.jsonl")).split("\n", false)
	var ligne = JSON.parse_string(lignes[-1]) if not lignes.is_empty() else null
	return ligne is Dictionary and ligne.get("texte") == "un essai de remarque" and ligne.has("point_vise") \
		and ligne.get("image") is String and FileAccess.file_exists(ligne["image"])


## Vrai si le chat vient de dire pourquoi elle est rangée : « [param raison] : longue-vue rangée… ».
func il_est_dit(raison: String) -> bool:
	var chat := _arbre.get_first_node_in_group("terminal")
	if chat == null:  # la carte de jeu : rien ne peut le dire
		return true
	return chat._historique.get_children().any(
		func(ligne: Node) -> bool: return ligne is Label and ligne.text.begins_with(raison + " : longue-vue rangée"))


func photographier(nom: String) -> void:
	if photos == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := _arbre.root.get_texture().get_image()
	image.resize(LARGEUR, LARGEUR * image.get_height() / image.get_width())
	DirAccess.make_dir_recursive_absolute(photos)
	image.save_jpg(photos.path_join(nom.to_lower().replace(" ", "-").replace(",", "").replace("'", "-") + ".jpg"), 0.8)


## Les gestes de l'après-midi du 30/12, dans l'ordre du journal de sa partie : au siège, puis sur
## la carte d'essai, puis pendant le combat contre Sauron. À la fin, elle est rangée, en case 5.
func comme_dans_son_journal(ou: String) -> void:
	await au_repos()
	joueur().desequiper(VUE)
	joueur().poser_dans_barre(CASE, "")
	await clic_dans_le_sac()
	_verifier.call(await voler(), "%s : clic droit sur elle dans le sac, puis Espace tenu : il vole" % ou)

	await au_repos()
	await poser_dans_la_barre()
	_verifier.call(joueur().barre_objets[CASE] == VUE, "%s : tirée du profil, elle est dans la case 5" % ou)
	await appuyer(KEY_5, true)
	await photographier(ou + " 1 en main")
	var vole := await voler(ou + " 2 en vol")
	await appuyer(KEY_5, true)
	_verifier.call(vole and not joueur().longue_vue_en_main and await jusqu_a(debout, 1200), "%s : Alt + 5, il vole ; Alt + 5, il la range et retombe" % ou)

	await au_repos()
	await cliquer(case_de_la_barre(), MOUSE_BUTTON_LEFT)
	_verifier.call(await voler(), "%s : un clic sur la case 5, puis Espace tenu : il vole" % ou)

	await au_repos()
	await clic_dans_le_profil(MOUSE_BUTTON_RIGHT)
	if joueur().longue_vue_en_main:  # le clic l'a prise : la case la rangerait
		await clic_dans_le_profil(MOUSE_BUTTON_RIGHT)
	await cliquer(case_de_la_barre(), MOUSE_BUTTON_LEFT)
	_verifier.call(await voler(), "%s : touchée dans le profil, puis un clic sur la case 5, puis Espace : il vole" % ou)

	await au_repos()
	joueur().equiper(VUE, VUE)
	await appuyer(KEY_V)
	_verifier.call(joueur().longue_vue_en_main and await voler(), "%s : V appuyé puis relâché, Espace tenu : il vole" % ou)
	await appuyer(KEY_V)
	_verifier.call(not joueur().longue_vue_en_main and await jusqu_a(debout, 1200), "%s : V, il la range et retombe" % ou)

	await appuyer(KEY_V)
	heros().global_position.y += 17.0  # la chute qui la lui avait fait lâcher
	heros().velocity = Vector3.ZERO
	await images()
	await jusqu_a(debout, 1200)
	var abri: Node = load("res://scripts/retour_sur.gd").de(_arbre.current_scene)
	if abri != null:  # pas au grand siège
		abri.lever("test : un coup")
	var lui: Personnage = joueur().personnage
	lui.restaurer_tout()
	var avant := lui.obtenir_pv()
	lui.modifier_pv(-5)
	var blesse := lui.obtenir_pv() < avant
	await images()
	_verifier.call(blesse and joueur().longue_vue_en_main and await voler(), "%s : une chute de 17 m, un coup reçu : elle reste en main, il vole" % ou)

	await au_repos()
	await appuyer(KEY_V)
	_verifier.call(await viser(ou + " 3 dans la visée"), "%s : clic droit tenu, molette, clic gauche : la remarque part avec son image" % ou)
	await au_repos()


## Chaque geste qui la prend, elle au sac ou à sa place, et chaque geste qui la range.
func chaque_facon(ou: String) -> void:
	await au_repos()
	joueur().poser_dans_barre(CASE, VUE)
	var arme: String = joueur().personnage.equipement.obtenir("arme")
	var v := appuyer.bind(KEY_V)
	var case_5 := appuyer.bind(KEY_5, true)
	var profil := clic_dans_le_profil.bind(MOUSE_BUTTON_LEFT)
	var rates := []
	for geste: Array in [["V, elle au sac", true, v, v], ["V", false, v, v],
			["Alt + 5, elle au sac", true, case_5, case_5], ["Alt + 5", false, case_5, case_5],
			["le sac, puis le profil", true, clic_dans_le_sac, clic_dans_le_profil.bind(MOUSE_BUTTON_RIGHT)],
			["le profil", false, profil, profil], ["Alt + 5, puis V", false, case_5, v]]:
		# La carte de jeu n'a ni barre d'objets ni place dans le profil : V et le sac suffisent.
		if "Alt" in geste[0] and not Catalogue.systeme_actif("barre_objets") or "profil" in geste[0] and hud().panneau_equipement == null:
			continue
		if geste[1]:
			joueur().desequiper(VUE)
		await geste[2].call()
		if not (joueur().longue_vue_en_main and joueur().longue_vue_portee() == VUE and vol().tenue and vol().permis):
			rates.append("%s : pas prise" % geste[0])
		await geste[3].call()
		if joueur().longue_vue_en_main or joueur().longue_vue_portee() != VUE:
			rates.append("%s : pas rangée" % geste[0])
	_verifier.call(rates.is_empty(), "%s : un geste la prend, un autre la range %s" % [ou, rates])
	_verifier.call(joueur().personnage.equipement.obtenir("arme") == arme, "%s : son arme (%s) n'a pas bougé" % [ou, arme])
	await appuyer(KEY_V)
	_verifier.call(await viser(), "%s : il vise, et le jeu repart" % ou)
	_verifier.call(await voler(), "%s : Espace tenu, il vole" % ou)
	await appuyer(KEY_V)
	_verifier.call(not joueur().longue_vue_en_main and await jusqu_a(debout, 1200), "%s : V, il la range et retombe" % ou)


# --- D'une carte à l'autre, comme en jeu --------------------------------------------------

## Par l'accueil, comme le menu de pause : la partie s'écrit, se ferme, et l'autre carte lit la sienne.
func changer_de_carte(carte: String) -> void:
	_arbre.root.get_node("Sauvegarde").conclure()
	_arbre.change_scene_to_file("res://scenes/accueil.tscn")
	await jusqu_a(func() -> bool: return _arbre.current_scene != null and _arbre.current_scene.has_method("choisir") and _arbre.current_scene.is_node_ready())
	_arbre.current_scene.choisir(carte)
	await attendre_la_carte(carte)


func attendre_la_carte(carte: String) -> void:
	var scene: String = load("res://scripts/cartes.gd").CARTES[carte]["scene"]
	await jusqu_a(func() -> bool:
		return _arbre.current_scene != null and _arbre.current_scene.scene_file_path == scene and _arbre.current_scene.is_node_ready(), 3600)
	for i in 90:
		await _arbre.physics_frame
