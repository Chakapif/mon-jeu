extends Node
## pilote_paquet.gd : joue une version des joueurs exportée, comme un joueur, pour essayer_paquet.sh.
## Seulement des touches et des clics, envoyés au jeu comme ceux du clavier et de la souris
## (Input.parse_input_event) : aucune commande, aucune fonction du jeu appelée pour avancer.
## Le pilote regarde l'écran (où sont les boutons, le héros) et décide comme un joueur.
## Le jeu exporté ignore --script : le pilote entre par un override.cfg posé à côté du jeu (un réglage
## de Godot, lu au lancement), comme autoload ; le paquet lui-même ne change pas.
##   override.cfg : [autoload] Pilote="*/chemin/pilote_paquet.gd"
##   ./<le jeu>.x86_64 -- --pilote=premier|second|cartes|avancee|montreur --rapport=<fichier> [--photos=<dossier>]
## premier : l'accueil des joueurs dit « Jouer » ; clic ; la partie s'ouvre ; une minute
##   aux touches : il marche, tourne, saute, frappe, ouvre son sac ; Échap puis clic sur « Quitter » : la partie s'écrit.
## second : l'accueil dit « Continuer » et l'état de la partie ; clic : la partie revient ; Échap,
##   « Changer de carte », « Autres mondes », un autre monde : il s'ouvre ; Échap, « Changer de
##   carte », « Continuer » : retour dans la partie ; Échap puis « Quitter ».
## cartes (sans dessin, donc vite ; ici le pilote presse les vrais boutons, sans la souris).
##   (sans dessin, le jeu ne touche jamais à une vraie partie : elle se compare au tour « second »).
##   Le relief de chaque monde est dans le paquet et n'est pas plat ; chaque carte des « Autres mondes » s'ouvre, puis on
##   revient à l'accueil ; l'histoire en dernier, et « Quitter ».
## avancee : une partie déjà longue (partie_avancee.json, posée par essayer_paquet.sh) : « Continuer », elle se
##   compare à son fichier, « Quitter » ; joué deux fois, la seconde relit ce que le jeu a écrit.
## montreur : une partie à la quête 13, devant le montreur de bêtes (partie_au_montreur.json) : chaque bête qu'il propose
##   vient dans l'arène, puis chaque modèle qu'il sait poser, puis les scènes à part (la nuit des esprits, la statue du
##   vainqueur, le train). Un jeu exporté tombe là où celui des essais passe (051514) : « … vient » écrit avant dit où.
## --tour=testeur (et non --pilote= : l'archive des testeurs dort quand un pilote joue) : « Jouer », chaque personnage à
##   qui l'histoire envoie parler est là ; au chat, aux touches : les commandes de maître du jeu sont refusées, les libres
##   marchent, un message et une capture sont gardés ; « Quitter », et la petite fenêtre dit où est l'archive.
## --tour=carte --monde-essaye=<nom> (« --carte= » est une option du jeu : il ouvrirait la carte tout seul) : un des « Autres mondes » chez un testeur : le chat s'ouvre et refuse une commande de maître
##   du jeu (sauf là où il n'y a pas de chat), « Quitter », et l'archive se fait.
## Chaque étape écrit une ligne dans le rapport : « OK … » ou « ECHEC … », avec sa durée.

const W := KEY_W
const A := KEY_A
const D := KEY_D
const Q := KEY_Q
const E := KEY_E
const ESPACE := KEY_SPACE
## Le monde où le pilote va, puis revient (cartes.gd) : le premier de « Autres mondes ».
const AUTRE := "jeu"

var _rapport := ""
var _photos := ""
var _echecs := 0
var _tenues := {}
var _souris := Vector2(640, 360)
var _depuis := 0
var _parle_s := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lancer.call_deferred()


func _process(_delta: float) -> void:
	# Une ligne de temps en temps : un essai muet plus de 3 minutes est arrêté.
	if Time.get_ticks_msec() / 1000.0 - _parle_s > 20.0:
		_parle_s = Time.get_ticks_msec() / 1000.0
		var heros = _heros()
		print("[pilote] %d s, %s, héros en %s, %d images/s" % [_parle_s, _carte(),
			heros.global_position.snappedf(0.1) if heros else "-", Engine.get_frames_per_second()])


# --- Le rapport ---------------------------------------------------------------

func _noter(ok: bool, quoi: String) -> void:
	var ligne := "%s %s %s" % [Time.get_time_string_from_system(), "OK" if ok else "ECHEC", quoi]
	print("[pilote] ", ligne)
	if not ok:
		_echecs += 1
	var f := FileAccess.open(_rapport, FileAccess.READ_WRITE if FileAccess.file_exists(_rapport) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(ligne)
		f.close()


func _photo(nom: String) -> void:
	if _photos == "":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image != null:
		image.save_jpg(_photos.path_join(nom + ".jpg"), 0.75)


# --- Le clavier et la souris, comme ceux du joueur ---------------------------

func _touche(code: Key, appuyee: bool) -> void:
	if bool(_tenues.get(code, false)) == appuyee:
		return
	_tenues[code] = appuyee
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = appuyee
	Input.parse_input_event(e)


func _lacher_tout() -> void:
	for code: Key in _tenues.keys():
		_touche(code, false)


func _taper(code: Key) -> void:
	_touche(code, true)
	await _images(2)
	_touche(code, false)
	await _images(2)


func _vers_la_fenetre(point: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * point


func _bouger_la_souris(point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = point
	e.global_position = point
	e.relative = point - _souris
	_souris = point
	Input.warp_mouse(point)
	Input.parse_input_event(e)


func _bouton_souris(point: Vector2, bouton: MouseButton, appuye: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = point
	e.global_position = point
	e.button_index = bouton
	e.button_mask = (1 << (bouton - 1)) if appuye else 0
	e.pressed = appuye
	Input.parse_input_event(e)


## Un clic bref : la souris y va, s'arrête, le bouton descend et remonte à l'image suivante.
func _cliquer(point: Vector2, bouton := MOUSE_BUTTON_LEFT) -> void:
	_bouger_la_souris(point)
	await _images(3)
	_bouton_souris(point, bouton, true)
	await _images(1)
	_bouton_souris(point, bouton, false)
	await _images(3)


## Le bouton visible qui porte ce texte, ou null.
func _bouton(texte: String) -> Button:
	for b: Button in get_tree().root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == texte:
			return b
	return null


func _attendre_le_bouton(texte: String, secondes: float) -> Button:
	var fin := Time.get_ticks_msec() + secondes * 1000.0
	while Time.get_ticks_msec() < fin:
		var b := _bouton(texte)
		if b != null and not b.disabled:
			return b
		await _images(1)
	return null


func _cliquer_le_bouton(b: Button) -> void:
	await _cliquer(_vers_la_fenetre(b.get_global_rect().get_center()))


## Clique, et reclique si le bouton est encore là 20 s après : une image très lente peut perdre un clic.
func _cliquer_jusqu_a_effet(b: Button) -> void:
	for clic in 3:
		if not is_instance_valid(b) or not b.is_visible_in_tree():
			return
		await _cliquer_le_bouton(b)
		var fin := Time.get_ticks_msec() + 20000
		while Time.get_ticks_msec() < fin and is_instance_valid(b) and b.is_visible_in_tree():
			await _images(1)
		if is_instance_valid(b) and b.is_visible_in_tree():
			print("[pilote] « %s » toujours là après le clic %d : on reclique" % [b.text, clic + 1])


func _boutons_visibles() -> Array:
	var textes := []
	for b: Button in get_tree().root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text != "":
			textes.append(b.text)
	return textes


func _images(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _secondes(s: float) -> void:
	var fin := Time.get_ticks_msec() + s * 1000.0
	while Time.get_ticks_msec() < fin:
		await get_tree().process_frame


# --- Ce que le joueur voit ----------------------------------------------------

func _carte() -> String:
	var s := get_tree().current_scene
	return s.scene_file_path.get_file().get_basename() if s != null else "-"


# Sans type : on lit son « cap » (player.gd), que CharacterBody3D ne connaît pas.
func _heros():
	return get_tree().get_first_node_in_group("joueur")


## La carte est là quand le joueur peut jouer : le héros y est, et l'écran de chargement
## (prechauffage.gd, groupe « prechauffage ») est parti. Avant, un clic tombe sur cet écran.
func _attendre_la_carte(noms: Array, secondes := 900.0) -> bool:
	var fin := Time.get_ticks_msec() + secondes * 1000.0
	while Time.get_ticks_msec() < fin:
		await _images(1)
		var s := get_tree().current_scene
		if s != null and s.is_node_ready() and _carte() in noms and _heros() != null \
				and get_tree().get_first_node_in_group("prechauffage") == null:
			await _secondes(5.0)
			return true
	return false


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# La question du rendu (relance_rendu.gd), si elle vient : on garde ce lancement, et on le dit.
func _repondre_au_rendu() -> void:
	var fin := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < fin:
		await _images(1)
		if _heros() != null:
			_noter(true, "aucune question du rendu avant la carte")
			return
		var b := _bouton("Continuer comme ça")
		if b != null:
			_noter(false, "la question du rendu est posée au joueur : clic sur « Continuer comme ça »")
			await _cliquer_le_bouton(b)
			return


## Le grand bouton de l'accueil des joueurs : « Jouer », ou « Continuer » s'il y a une partie.
func _bouton_de_l_accueil() -> Button:
	for texte in ["Continuer", "Jouer"]:
		var b: Button = await _attendre_le_bouton(texte, 2.0)
		if b != null:
			return b
	return null


## Le texte sous le grand bouton (l'état de la partie, ou l'histoire en une ligne).
func _sous_le_bouton(b: Button) -> String:
	var page := b.get_parent()
	var i := b.get_index()
	if i + 1 < page.get_child_count() and page.get_child(i + 1) is Label:
		return (page.get_child(i + 1) as Label).text
	return "?"


func _depuis_s(debut: int) -> String:
	return "%.0f s" % ((Time.get_ticks_msec() - debut) / 1000.0)


## Échap, puis un clic sur ce bouton du menu (« Changer de carte », « Quitter »…).
func _par_le_menu(texte: String) -> bool:
	_lacher_tout()
	for essai in 3:
		await _taper(KEY_ESCAPE)
		var b: Button = await _attendre_le_bouton(texte, 15.0)
		if b != null:
			await _photo("menu-%s-%s" % [_carte(), texte.to_snake_case()])
			await _cliquer_jusqu_a_effet(b)
			return true
	_noter(false, "Échap ne montre pas « %s » : %s" % [texte, _boutons_visibles()])
	return false


## Une minute de jeu, aux touches : il marche et tourne, saute, frappe, ouvre son sac (B) et le referme.
func _jouer_une_minute() -> void:
	var heros = _heros()
	var depart: Vector3 = heros.global_position
	var cap: float = heros.cap
	var debut := Time.get_ticks_msec()
	for tour in 3:
		for touche: Key in [W, A, W, D]:
			_touche(touche, true)
			await _secondes(4.0)
			_touche(touche, false)
			await _images(3)
		await _taper(ESPACE)
		await _taper(KEY_1)
		await _secondes(1.0)
	heros = _heros()
	var fait := _a_plat(heros.global_position - depart).length()
	_noter(fait > 0.5, "au clavier (W, A, W, D trois fois, saut, première case) : %.1f m faits, cap %.2f -> %.2f rad" % [fait, cap, heros.cap])
	var sac := get_tree().root.find_child("PanneauSac", true, false) as Control
	await _taper(KEY_B)
	await _secondes(2.0)
	var ouvert := sac != null and sac.is_visible_in_tree()
	await _photo("sac")
	await _taper(KEY_B)
	await _secondes(2.0)
	_noter(ouvert and not sac.is_visible_in_tree(), "B ouvre le sac, B le ferme ; %s de jeu aux touches" % _depuis_s(debut))


## Échap, puis clic sur « Quitter » : la partie s'écrit, le jeu se ferme.
func _quitter_par_le_menu() -> void:
	_lacher_tout()
	for essai in 3:
		await _taper(KEY_ESCAPE)
		var quitter: Button = await _attendre_le_bouton("Quitter", 10.0)
		if quitter != null:
			_noter(true, "Échap ouvre le menu : %s" % [_boutons_visibles()])
			await _photo("menu-" + _carte())
			_rien_de_nos_essais("le menu Échap")
			print("[pilote] fin : %d échec(s), clic sur « Quitter »" % _echecs)
			# Une image très lente peut perdre le clic : on reclique tant que le jeu est ouvert.
			for clic in 4:
				var b := _bouton("Quitter")
				if b == null:
					break
				await _cliquer_le_bouton(b)
				await _secondes(45.0)
				print("[pilote] toujours ouvert après le clic %d sur « Quitter »" % (clic + 1))
			_noter(false, "« Quitter » cliqué, mais le jeu est toujours ouvert")
			get_tree().quit(1)
			return
	_noter(false, "pas de menu « Quitter » par Échap : le pilote ferme le jeu lui-même")
	get_tree().quit(1)


# --- Les deux tours -------------------------------------------------------------

func _lancer() -> void:
	var tour := "premier"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pilote="):
			tour = a.get_slice("=", 1)
		elif a.begins_with("--tour="):
			tour = a.get_slice("=", 1)
		elif a.begins_with("--rapport="):
			_rapport = a.get_slice("=", 1)
		elif a.begins_with("--photos="):
			_photos = a.get_slice("=", 1)
	if tour == "cartes":
		await _sans_dessin()
		return
	if tour == "carte":
		await _une_carte_de_testeur()
		return
	var debut := Time.get_ticks_msec()
	_noter(OS.has_feature("template") and OS.has_feature("joueurs"), "tour %s : version exportée, repère joueurs (%s)" % [tour, ProjectSettings.get_setting("application/config/version", "?")])
	# Ce dossier ne change plus jamais, même si le jeu change de nom : les joueurs y ont leurs parties.
	_noter(OS.get_user_data_dir().get_file() == "Skydown", "dossier des parties : " + OS.get_user_data_dir())
	# Le jeu ouvre lui-même sa première scène, l'accueil des joueurs : on attend son grand bouton.
	var jouer: Button = null
	var fin := Time.get_ticks_msec() + 180000
	while jouer == null and Time.get_ticks_msec() < fin:
		jouer = await _bouton_de_l_accueil()
	_noter(jouer != null, "l'accueil des joueurs s'ouvre en %s : %s" % [_depuis_s(debut), _boutons_visibles()])
	await _photo("accueil-" + tour)
	_rien_de_nos_essais("l'accueil")
	if jouer == null:
		get_tree().quit(1)
		return
	var attendu := "Jouer" if tour in ["premier", "testeur"] else "Continuer"
	_noter(jouer.text == attendu, "le grand bouton dit « %s » (attendu « %s »), et dessous : %s" % [jouer.text, attendu, _sous_le_bouton(jouer)])
	var ecrite := _partie_ecrite()
	var t := Time.get_ticks_msec()
	await _cliquer_jusqu_a_effet(jouer)
	_repondre_au_rendu()
	_noter(await _attendre_la_carte(["essai"]), "clic sur « %s » : la partie s'ouvre en %s (%s)" % [attendu, _depuis_s(t), _carte()])
	var heros = _heros()
	if heros == null:
		await _quitter_par_le_menu()
		return
	await _photo("partie-" + tour)
	_noter(true, "le héros est là, en %s ; écran de chargement parti" % heros.global_position.snappedf(0.1))
	var chat := get_tree().get_first_node_in_group("terminal")
	_noter(get_tree().current_scene.get_node_or_null("Essais/PanneauF1") == null and (chat == null or chat.sans_commandes), "pas de F1, et un chat qui ne lance aucune commande")
	if tour == "testeur":
		_les_gens_de_l_histoire()
		await _le_chat(chat)
		await _parler_a_aldric()
		await _fermer_comme_un_testeur()
		return
	if tour == "montreur":
		await _la_longue_vue()
		await _les_betes_du_montreur()
		await _tous_ses_modeles()
		await _les_scenes_a_part()
		await _le_train()
		await _quitter_par_le_menu()
		return
	if tour == "avancee":
		_la_meme_partie(ecrite, "avancée, rouverte")
		await _quitter_par_le_menu()
		return
	if tour == "second":
		_la_meme_partie(ecrite, "rouverte après « Quitter »")
	if tour == "premier":
		await _jouer_une_minute()
		await _quitter_par_le_menu()
		return
	# Second tour : changer de carte et revenir, au menu et à la souris.
	t = Time.get_ticks_msec()
	if not await _par_le_menu("Changer de carte"):
		await _quitter_par_le_menu()
		return
	var autres: Button = await _attendre_le_bouton("Autres mondes", 300.0)
	_noter(autres != null, "« Changer de carte » ramène à l'accueil des joueurs en %s" % _depuis_s(t))
	if autres == null:
		get_tree().quit(1)
		return
	await _cliquer_jusqu_a_effet(autres)
	await _images(5)
	var accueil := get_tree().root.find_child("AccueilJoueurs", true, false)
	var monde: Node = accueil._autres.get_node_or_null("Liste/" + AUTRE) if accueil else null
	var bouton: Button = (monde.get_node_or_null("Bouton") as Button) if monde else null
	_noter(bouton != null and bouton.is_visible_in_tree(), "« Autres mondes » : %s" % [_boutons_visibles()])
	await _photo("autres-mondes")
	_rien_de_nos_essais("« Autres mondes »")
	if bouton == null:
		get_tree().quit(1)
		return
	var nom_du_monde := bouton.text
	t = Time.get_ticks_msec()
	await _cliquer_jusqu_a_effet(bouton)
	_repondre_au_rendu()
	_noter(await _attendre_la_carte(["main"]), "clic sur « %s » : l'autre monde s'ouvre en %s (%s)" % [nom_du_monde, _depuis_s(t), _carte()])
	await _photo("autre-monde")
	t = Time.get_ticks_msec()
	if not await _par_le_menu("Changer de carte"):
		await _quitter_par_le_menu()
		return
	var retour: Button = await _attendre_le_bouton("Continuer", 300.0)
	_noter(retour != null, "de retour à l'accueil en %s : « Continuer » est là, dessous : %s" % [_depuis_s(t), _sous_le_bouton(retour) if retour else "?"])
	if retour == null:
		get_tree().quit(1)
		return
	ecrite = _partie_ecrite()
	t = Time.get_ticks_msec()
	await _cliquer_jusqu_a_effet(retour)
	_noter(await _attendre_la_carte(["essai"]), "clic sur « Continuer » : la partie revient en %s (%s)" % [_depuis_s(t), _carte()])
	_la_meme_partie(ecrite, "rouverte après « Changer de carte »")
	await _photo("retour")
	_noter(true, "tour second : %s en tout" % _depuis_s(debut))
	await _quitter_par_le_menu()


# --- Ce qui se montre en 3D -------------------------------------------------------

# Écrit avant, tout de suite : si le programme tombe, c'est la dernière ligne du journal.
func _va_venir(quoi: String) -> void:
	printerr("[pilote] %s vient" % quoi)


## Aux touches : V la prend, clic droit tenu, la vue s'ouvre et suit la souris ; relâché, elle se ferme ; V la range.
func _la_longue_vue() -> void:
	var vue: Node = null
	for n: Node in get_tree().current_scene.find_children("*", "CanvasLayer", true, false):
		if n.has_method("contexte_terminal") and n.has_method("est_ouverte") and n.has_method("zoomer"):
			vue = n
	var joueur := get_node("/root/Joueur")
	if vue == null:
		_noter(false, "longue-vue : absente de cette carte")
		return
	_va_venir("longue-vue")
	await _taper(KEY_V)
	_noter(await _jusqu_a(func() -> bool: return joueur.longue_vue_en_main, 20.0), "longue-vue : V la prend en main")
	await _bouger_la_souris(Vector2(640, 300))
	await _bouton_souris(Vector2(640, 300), MOUSE_BUTTON_RIGHT, true)
	var ouverte := await _jusqu_a(func() -> bool: return vue.est_ouverte(), 60.0)
	var regards := {}
	for i in 8:
		await _bouger_la_souris(Vector2(640 + 45 * (i % 3 - 1), 300 + 30 * (i % 2)))
		await _images(3)
		regards[vue.camera.global_basis.z.snappedf(0.001)] = true
	var droite: bool = vue.camera.global_transform.is_finite()
	await _photo("longue-vue")
	await _bouton_souris(Vector2(640, 300), MOUSE_BUTTON_RIGHT, false)
	var fermee := await _jusqu_a(func() -> bool: return not vue.est_ouverte() and not get_tree().paused, 60.0)
	_noter(ouverte and droite and regards.size() > 1 and fermee, "longue-vue : clic droit tenu, elle s'ouvre (%s), suit la souris (%d regards), se ferme (%s)" % [ouverte, regards.size(), fermee])
	await _taper(KEY_V)
	_noter(await _jusqu_a(func() -> bool: return not joueur.longue_vue_en_main, 20.0), "longue-vue : V la range")


## Comme un clic sur chaque ligne de sa fenêtre : la bête doit être debout dans l'arène, avec son modèle.
func _les_betes_du_montreur() -> void:
	var arene := get_tree().current_scene.get_node_or_null("Galerie")
	if arene == null or arene.exposition == null:
		_noter(false, "montreur : pas d'arène sur cette carte")
		return
	var exposition: Node = arene.exposition
	exposition.relire()
	await _images(5)
	var ids: Array = exposition.sujets.map(func(s: Dictionary) -> String: return s["id"])
	_noter("jeu-vorndrak" in ids and "jeu-cethiel" in ids, "montreur : il propose %s" % ", ".join(ids))
	for id: String in ids:
		_va_venir(id)
		arene.fenetre.choisir(id)
		var la := await _jusqu_a(func() -> bool:
			return exposition.rang >= 0 and exposition.sujets[exposition.rang]["id"] == id and not exposition.etals.is_empty() \
				and exposition.etals.all(func(e: Node) -> bool: return e.rempli()), 60.0)
		await _images(20)
		_noter(la, "montreur : « %s » est dans l'arène" % id)
		await _photo("montreur-" + id)
	exposition.vider()
	await _images(5)


## Tous ceux de montrer.json, même ceux que l'histoire ne montre pas encore à ce joueur.
func _tous_ses_modeles() -> void:
	var montrer: GDScript = load("res://scripts/montrer.gd")
	var etal_gd: GDScript = load("res://scripts/galerie/etal.gd")
	var absents := PackedStringArray()
	var modeles: Array = montrer.donnees()["modeles"]
	for fiche: Dictionary in modeles:
		_va_venir(str(fiche["id"]))
		var etal: Node3D = etal_gd.new({"numero": "1", "nom": fiche["nom"], "jeu": fiche["id"]})
		get_tree().current_scene.add_child(etal)
		etal.global_position = _heros().global_position + Vector3(0.0, 0.0, -8.0)
		if not etal.poser_du_jeu() or not etal.rempli():
			absents.append(str(fiche["id"]))
		await _images(6)
		etal.free()
	_noter(absents.is_empty() and not modeles.is_empty(), "montreur : %d modèles posés, absents : %s" % [modeles.size(), ", ".join(absents) if not absents.is_empty() else "aucun"])


## Les scènes dans leur propre monde : une par esprit (quête 16), et la plaque gravée de la statue.
func _les_scenes_a_part() -> void:
	for esprit: String in ["air", "eau", "feu", "terre", "foudre"]:
		_va_venir("nuit " + esprit)
		var nuit: Node = load("res://scripts/histoire/acte4/nuit_des_esprits.gd").new()
		nuit.esprit = esprit
		nuit._duree = 3.0
		nuit.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().current_scene.add_child(nuit)
		nuit.set_process(false)
		nuit.montrer()
		var garde := [nuit]
		var vue := await _jusqu_a(func() -> bool: return is_instance_valid(garde[0]) and garde[0]._vue != null, 60.0)
		var finie := await _jusqu_a(func() -> bool: return not is_instance_valid(garde[0]), 120.0)
		_noter(vue and finie and not get_tree().paused, "la nuit des esprits, « %s » : vue, et le jeu repart" % esprit)
	_va_venir("statue du vainqueur")
	var statue: Node3D = load("res://scripts/titres/statue_du_vainqueur.gd").new({"nom": "Essai", "equipement": {}, "titre": ""})
	get_tree().current_scene.add_child(statue)
	statue.global_position = _heros().global_position + Vector3(0.0, 0.0, -10.0)
	await _images(30)
	_noter(statue.figure != null and statue.gravure != null, "la statue du vainqueur se dresse, sa plaque est gravée")
	statue.queue_free()
	await _images(5)


## Le train, si la carte a une gare : le voyage est une scène à part, puis l'autre carte s'ouvre.
func _le_train() -> void:
	var gare: Node = null
	for n: Node in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if n.has_method("entrer_en_gare"):
			gare = n
	if gare == null:
		_noter(true, "le train : pas de gare sur cette carte")
		return
	var ou: Dictionary = gare.reglages["destinations"][0]
	_va_venir("train vers " + str(ou["carte"]))
	load("res://scripts/voyage.gd").commencer(gare, _heros(), ou)
	var scene := (load("res://scripts/cartes.gd").CARTES[ou["carte"]]["scene"] as String).get_file().get_basename()
	_noter(await _attendre_la_carte([scene], 600.0), "le train mène à « %s »" % ou["nom"])


# --- Le tour du testeur ---------------------------------------------------------

## Un personnage que le paquet n'a pas arrête l'histoire là où elle envoie lui parler.
func _les_gens_de_l_histoire() -> void:
	var recit: GDScript = load("res://scripts/histoire/recit.gd")
	var la := {}
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		la[str(pnj.get("id_pnj"))] = true
	var voulus := {}
	for fiche: Dictionary in recit.quetes():
		for etape: Dictionary in fiche["etapes"]:
			for quoi: Dictionary in [etape] + etape.get("options", []):
				var id: String = recit.pnj_de(str(quoi.get("qui", ""))) if quoi.has("qui") else ""
				if id != "" and not voulus.has(id):
					voulus[id] = "quête %s, « %s », %s" % [recit.dite_de(fiche), etape["id"], quoi["qui"]]
	var absents: Array = voulus.keys().filter(func(id: String) -> bool: return not la.has(id)).map(func(id: String) -> String: return voulus[id])
	_noter(voulus.size() >= 5 and absents.is_empty(), "ceux à qui l'histoire envoie parler sont tous là : %d ; absents : %s" % [voulus.size(), "aucun" if absents.is_empty() else "; ".join(absents)])
	_noter(la.has("pnj_montreur"), "Aldric, le montreur de la quête 7, est là")


# Les quêtes 7 et 13 attendent qu'on lui parle. Ici, l'histoire est posée à cette étape : pas une preuve qu'on y arrive.
func _parler_a_aldric() -> void:
	var histoire: Node = load("res://scripts/histoire/histoire.gd").ici(get_tree().current_scene)
	var dialogue: Node = get_tree().current_scene.get_node("Dialogue")
	var aldric: Node = null
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == "pnj_montreur":
			aldric = pnj
	if aldric == null:
		_noter(false, "Aldric n'est pas là : ni la quête 7 ni la 13 ne se finissent")
		return
	_heros().global_position = aldric.global_position + Vector3(1.5, 0.3, 0.0)
	await _images(3)
	for numero: int in [7, 13]:
		histoire.deroulement.preparer(numero)
		for garde in 6:
			if histoire.deroulement.etape_en_cours().get("id", "") == "aldric":
				break
			histoire.deroulement.finir_etape()
		var attendait: bool = histoire.attend("pnj_montreur")
		dialogue._ouvrir(aldric)
		await _images(3)
		_noter(attendait and histoire.deroulement.etape_en_cours().get("id", "") != "aldric", "quête %d : on parle à Aldric, et l'histoire avance (%s)" % [numero, histoire.deroulement.cle_de_l_etape()])
		dialogue.fermer()
		await _images(3)


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000.0)
	while not quoi.call() and Time.get_ticks_msec() < fin:
		await get_tree().process_frame
	return quoi.call()


# Lettre par lettre, au clavier. Sans dessin pendant la frappe : ici, une image prend une seconde.
func _ecrire(texte: String) -> void:
	RenderingServer.render_loop_enabled = false
	for i in texte.length():
		for appuyee in [true, false]:
			var e := InputEventKey.new()
			e.keycode = ESPACE if texte[i] == " " else KEY_A
			e.physical_keycode = e.keycode
			e.unicode = texte.unicode_at(i) if appuyee else 0
			e.pressed = appuyee
			Input.parse_input_event(e)
			await get_tree().process_frame
	RenderingServer.render_loop_enabled = true


# Tapée au chat, puis lue dans le fichier que le chat écrit : {texte, resultat}.
func _au_chat(chat: Node, ligne: String) -> Dictionary:
	if not chat.est_ouvert():  # après /aide, il reste ouvert : la réponse se lit
		await _taper(KEY_ENTER)
	if not await _jusqu_a(chat.est_ouvert, 20.0):
		return {}
	await _ecrire(ligne)
	await _taper(KEY_ENTER)
	var lue := {}
	var fini := func() -> bool:
		var lignes := FileAccess.get_file_as_string(str(chat.dossier).path_join("du_joueur.jsonl")).split("\n", false)
		lue.assign(JSON.parse_string(lignes[-1]) if not lignes.is_empty() else {})
		return str(lue.get("texte", "")) == ligne
	return lue if await _jusqu_a(fini, 20.0) else {}


func _une_carte_de_testeur() -> void:
	var carte := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--monde-essaye="):
			carte = a.get_slice("=", 1)
	var accueil := await _accueil_ouvert()
	var bouton: Button = accueil._autres.get_node_or_null("Liste/%s/Bouton" % carte) if accueil != null else null
	if bouton == null:
		_noter(false, "« %s » n'est pas dans « Autres mondes »" % carte)
		get_tree().quit(1)
		return
	await _presser(accueil._bouton_autres)
	RenderingServer.render_loop_enabled = false  # la carte s'ouvre sans se dessiner : ici, une image prend une seconde
	await _presser(bouton)
	_repondre_au_rendu()
	var cartes: GDScript = load("res://scripts/cartes.gd")
	var la := await _attendre_la_carte([(cartes.CARTES[carte]["scene"] as String).get_file().get_basename()], 400.0)
	RenderingServer.render_loop_enabled = true
	var chat := get_tree().get_first_node_in_group("terminal")
	var attendu: bool = load("res://scripts/dossier_de_test.gd").chat_pour_ecrire(carte)
	if not la:
		_noter(false, "« %s » ne s'ouvre pas" % carte)
	elif attendu:
		var refus: String = load("res://scripts/maitre_du_jeu.gd").REFUS
		var refusee: bool = chat != null and (await _au_chat(chat, "/immortel")).get("resultat", "") == refus
		var garde: bool = chat != null and not (await _au_chat(chat, "message du pilote")).is_empty()
		_noter(refusee and garde, "« %s » : le chat s'ouvre, /immortel est refusé, un message est gardé" % carte)
	else:
		_noter(chat == null or not chat.sans_commandes, "« %s » : pas de chat pour les testeurs, comme prévu" % carte)
	await _fermer_comme_un_testeur()


func _le_chat(chat: Node) -> void:
	if chat == null or not ResourceLoader.exists("res://scripts/commandes_des_joueurs.gd"):
		_noter(false, "le chat des joueurs et ses commandes ne sont pas dans ce paquet")
		return
	var refus: String = load("res://scripts/maitre_du_jeu.gd").REFUS
	var heros: Node = get_node("/root/Joueur")
	var histoire: Node = load("res://scripts/histoire/histoire.gd").ici(get_tree().current_scene)
	var avant := [heros.personnage.obtenir_niveau(), histoire.deroulement.cle_de_l_etape()]
	var parties := PackedStringArray()
	const DE_MJ := ["/niveau 60", "/immortel", "/kill", "/histoire 9", "/teleporter 0 0"]
	for ligne: String in DE_MJ:
		if (await _au_chat(chat, ligne)).get("resultat", "") != refus:
			parties.append(ligne)
	_noter(parties.is_empty() and avant == [heros.personnage.obtenir_niveau(), histoire.deroulement.cle_de_l_etape()],
		"%d commandes de maître du jeu tapées, toutes refusées (« %s »), rien n'a changé %s" % [DE_MJ.size(), refus, ", ".join(parties)])
	var libres: Array = load("res://scripts/commandes_des_joueurs.gd").libres().keys()
	var aide := str((await _au_chat(chat, "/aide")).get("resultat", ""))
	var montrees := Array(aide.split("\n")).filter(func(l: String) -> bool: return l.begins_with("/")).map(func(l: String) -> String: return l.get_slice(" ", 0).trim_prefix("/"))
	_noter(libres.size() == 3 and montrees == libres, "/aide ne montre que les commandes libres : %s" % ", ".join(montrees))
	var stop := str((await _au_chat(chat, "/stop")).get("resultat", ""))
	_noter(stop != "" and stop != refus, "/stop répond : %s" % stop)
	var passee := str((await _au_chat(chat, "/histoire_passer")).get("resultat", ""))
	_noter(passee.begins_with("étape passée") and histoire.deroulement.cle_de_l_etape() != avant[1], "/histoire_passer fait avancer : %s -> %s" % [avant[1], histoire.deroulement.cle_de_l_etape()])
	var message := await _au_chat(chat, "message du pilote")
	_noter(not message.is_empty() and not message.has("resultat"), "un message reste un message")
	await _taper(KEY_F3)
	var prise := await _jusqu_a(chat.est_ouvert, 40.0)
	await _ecrire("capture du pilote")
	await _taper(KEY_ENTER)
	_noter(prise and await _jusqu_a(func() -> bool: return not chat.saisie_en_cours() and chat._tache < 0, 40.0), "F3 : une capture, avec son commentaire")
	# Le chat retire leurs touches aux actions du jeu : ce qui est écrit à l'écran ne doit pas les perdre.
	var perdues := PackedStringArray()
	for n: Node in get_tree().root.find_children("*", "Label", true, false) + get_tree().root.find_children("*", "RichTextLabel", true, false):
		if (n as Control).is_visible_in_tree() and RegEx.create_from_string("(: |, |touche )\\?([.,]| :|$)").search(str(n.text)) != null:
			perdues.append(str(n.text).left(60))
	_noter(perdues.is_empty(), "après le chat, les touches écrites à l'écran sont celles du joueur %s" % ", ".join(perdues))
	await _photo("testeur-chat")


## « Quitter » par le menu, comme les autres tours ; puis la petite fenêtre de l'archive, et « Fermer ».
func _fermer_comme_un_testeur() -> void:
	var veille := get_tree().get_first_node_in_group("dossier_de_test")
	_noter(veille != null, "le dossier de test veille")
	await _taper(KEY_ESCAPE)
	var quitter: Button = await _attendre_le_bouton("Quitter", 20.0)
	if quitter == null or veille == null:
		_noter(false, "pas de menu « Quitter » par Échap")
		get_tree().quit(1)
		return
	var debut := Time.get_ticks_msec()
	await _cliquer_le_bouton(quitter)
	# Une image très lente peut perdre le clic.
	if not await _jusqu_a(func() -> bool: return veille._ferme_depuis > 0, 20.0):
		quitter.pressed.emit()
	var montree := await _jusqu_a(func() -> bool: return veille._boite != null, 40.0)
	_noter(montree, "l'archive est prête, dite dans une petite fenêtre, en %s" % _depuis_s(debut))
	if not montree:
		return  # le jeu se ferme quand même, sans ce pilote
	var lien := FileAccess.get_file_as_string(OS.get_executable_path().get_base_dir().path_join("discord.txt")).strip_edges()
	_noter(lien.begins_with("https://discord.gg/") and lien in veille._boite.dialog_text, "elle mène au Discord : %s" % lien)
	await _photo("testeur-fenetre")
	print("[pilote] fin : %d échec(s), clic sur « Fermer »" % _echecs)
	veille._boite.get_ok_button().pressed.emit()


## Aucun de nos mots d'essai ne se lit à l'écran : « Carte d'essai », « Essais (F2) », « À tester »… ni l'ancien nom.
func _rien_de_nos_essais(ou: String) -> void:
	var nos := RegEx.create_from_string("(?i)(carte d['’]essai|\\bessais?\\b *\\(|\\(F[0-9]+\\)|à tester|brouillon|game designer|mon[ -]?jeu[ -]?3d|(?<!Chakapif/)mon-jeu)")
	var lus := PackedStringArray()
	for n: Node in get_tree().root.find_children("*", "Control", true, false):
		if (n is Label or n is Button or n is RichTextLabel) and (n as Control).is_visible_in_tree() and nos.search(str(n.text)) != null:
			lus.append(str(n.text).left(80))
	_noter(lus.is_empty(), "%s : aucun mot de nos essais" % ou if lus.is_empty() else "%s montre nos essais : %s" % [ou, lus])


# --- Sans dessin : toutes les cartes, et la partie rouverte ---------------------

func _presser(b: Button) -> void:
	b.pressed.emit()
	await _images(3)


func _accueil_ouvert(secondes := 300.0) -> Node:
	var fin := Time.get_ticks_msec() + secondes * 1000.0
	while Time.get_ticks_msec() < fin:
		var a := get_tree().root.find_child("AccueilJoueurs", true, false)
		if _carte() == "accueil" and a != null and a.is_node_ready() and await _bouton_de_l_accueil() != null:
			return a
		await _images(1)
	return null


## Le menu Échap et ce bouton : vrai si le bouton y est.
func _au_menu(texte: String) -> bool:
	await _taper(KEY_ESCAPE)
	var b: Button = await _attendre_le_bouton(texte, 20.0)
	_noter(b != null, "%s : Échap, « %s »" % [_carte(), texte])
	if b == null:
		get_tree().quit(1)
		return false
	_rien_de_nos_essais("le menu Échap")
	await _presser(b)
	return true


func _reliefs_du_paquet() -> void:
	var monde: GDScript = load("res://scripts/monde/monde.gd")
	for nom: String in monde.liste():
		if (monde.reglages(nom) as Dictionary).get("terrain", {}).is_empty():
			continue  # pas de sol à lui
		if not FileAccess.file_exists(monde.IMAGES + nom + "/relief.exr") or not FileAccess.file_exists(monde.IMAGES + nom + "/matieres.png"):
			_noter(false, "« %s » : son relief ou ses matières ne sont pas dans le paquet, son sol est plat" % nom)
			continue
		var bas := INF
		var haut := -INF
		for h: float in monde.relief(nom).hauteurs:
			bas = minf(bas, h)
			haut = maxf(haut, h)
		_noter(haut - bas > 0.05, "« %s » : son sol va de %.1f à %.1f m" % [nom, bas, haut])


## Tout ce que le paquet contient se lit : une image laissée dehors par erreur vide le modèle qui s'en sert, sans que
## rien ne le dise tant qu'on ne passe pas devant.
func _tout_se_lit() -> void:
	const SORTES := ["glb", "gltf", "fbx", "tscn", "res", "tres", "png", "jpg", "webp", "svg", "ogg", "wav", "mp3", "gdshader", "ttf", "otf"]
	var lus := 0
	var fautes := PackedStringArray()
	var pile := ["res://"]
	while not pile.is_empty():
		var ici: String = pile.pop_back()
		for d in DirAccess.get_directories_at(ici):
			if d != ".godot" and ici.path_join(d) != "res://assets/mondes":  # lus octet par octet : _reliefs_du_paquet()
				pile.append(ici.path_join(d))
		for f in DirAccess.get_files_at(ici):
			var chemin := ici.path_join(f).trim_suffix(".remap").trim_suffix(".import")
			if not chemin.get_extension().to_lower() in SORTES:
				continue
			lus += 1
			var lu: Resource = load(chemin) if ResourceLoader.exists(chemin) else null
			if lu == null:
				fautes.append(chemin.trim_prefix("res://"))
			elif lu is PackedScene and chemin.get_extension() in ["glb", "gltf", "fbx"]:
				var racine: Node = lu.instantiate()
				if racine == null:
					fautes.append(chemin.trim_prefix("res://"))
				else:
					racine.free()
		await get_tree().process_frame
	_noter(fautes.is_empty() and lus > 0, "tout se lit : %d fichiers, %d en faute %s" % [lus, fautes.size(), ", ".join(fautes.slice(0, 12))])


func _sans_dessin() -> void:
	var a := await _accueil_ouvert()
	_noter(a != null, "tour cartes : l'accueil est ouvert")
	if a == null:
		get_tree().quit(1)
		return
	_reliefs_du_paquet()
	await _tout_se_lit()
	var cartes := []
	for ligne: Node in a._autres.get_node("Liste").get_children():
		if ligne.name != "Decouverte":
			cartes.append(str(ligne.name))
	_noter(not cartes.is_empty(), "les autres mondes : %s" % ", ".join(cartes))
	for carte: String in cartes:
		var t := Time.get_ticks_msec()
		await _presser(a._bouton_autres)
		_rien_de_nos_essais("« Autres mondes »")
		await _presser(a._autres.get_node("Liste/%s/Bouton" % carte))
		var scene := (load("res://scripts/cartes.gd").CARTES[carte]["scene"] as String).get_file().get_basename()
		var la := await _attendre_la_carte([scene], 400.0)
		_noter(la, "« %s » s'ouvre en %s (%s)" % [carte, _depuis_s(t), _carte()])
		if not la or not await _au_menu("Changer de carte"):
			get_tree().quit(1)
			return
		a = await _accueil_ouvert()
		_noter(a != null, "« %s » quittée : retour à l'accueil" % carte)
		if a == null:
			get_tree().quit(1)
			return
	# L'histoire en dernier : elle s'ouvre, et le jeu se ferme.
	await _presser(a._bouton_jouer)
	var ouverte := await _attendre_la_carte(["essai"], 400.0)
	_noter(ouverte, "l'histoire s'ouvre")
	if not ouverte:
		get_tree().quit(1)
		return
	if await _au_menu("Quitter"):
		await _secondes(60.0)
		_noter(false, "« Quitter » pressé, mais le jeu est toujours ouvert")
		get_tree().quit(1)


# --- La partie, comparée à son fichier -------------------------------------------

## La partie de l'histoire telle qu'elle est écrite sur le disque, ou {}.
func _partie_ecrite() -> Dictionary:
	var chemin: String = get_node("/root/Sauvegarde").chemin_de("essai")
	if not FileAccess.file_exists(chemin):
		return {}
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	var partie = lu.get("partie") if lu is Dictionary else null
	if not partie is Dictionary or not partie.get("joueur") is Dictionary or not partie.get("position") is Dictionary:
		return {}
	partie["compte"] = lu.get("compte", {})  # le coffre personnel, et ce que la mort laisse
	return partie


## Tout ce que le héros a (niveau, sac, quêtes, talents, or…) et sa place, face au fichier lu avant de rouvrir.
func _la_meme_partie(ecrite: Dictionary, quand: String) -> void:
	if ecrite.is_empty():
		_noter(false, "partie %s : son fichier ne se lit pas" % quand)
		return
	var ici = JSON.parse_string(JSON.stringify(get_node("/root/Joueur").vers_dictionnaire()))
	var ecarts := PackedStringArray()
	var compte = JSON.parse_string(JSON.stringify(get_node("/root/Sauvegarde")._compte_a_ecrire()))
	# Voulu (#1880) : la longue-vue divine, donnée à tous par les versions d'essai, est au maître du jeu ; le joueur a la
	# simple à la place. L'échange se vérifie, puis la divine ne compte plus comme une perte.
	if "\"longue_vue\"" in JSON.stringify(ecrite):
		_noter("longue_vue_commune" in JSON.stringify([ici, compte]) and not "longue_vue" in ici["inventaire"], "partie %s : la longue-vue divine est devenue la simple" % quand)
	_comparer(_sans_la_divine(ecrite["joueur"]), _sans_la_divine(ici), "", ecarts)
	_comparer(_sans_la_divine(ecrite["compte"]), _sans_la_divine(compte), "compte", ecarts)
	var place := Vector3(ecrite["position"]["x"], 0.0, ecrite["position"]["z"])
	var loin := _a_plat(_heros().global_position - place).length()
	# La règle du jeu (retour_sur.gd) : un ennemi trop près de sa place, et il rouvre au refuge. Les ennemis bougent :
	# dix mètres de plus que la règle.
	var abri = load("res://scripts/retour_sur.gd").de(get_node("/root/Sauvegarde"))
	var ennemi: float = INF if abri == null else abri.ennemi_le_plus_proche(Vector3(place.x, float(ecrite["position"]["y"]), place.z))
	var ecarte: bool = loin >= 3.0 and abri != null and ennemi < float(abri._reglages["ennemis_m"]) + 10.0
	_noter(ecarts.is_empty() and (loin < 3.0 or ecarte), "partie %s : niveau %d, %d fiches comparées et son coffre, écarts : %s ; le héros à %.1f m de sa place%s" % [
		quand, int(ici["personnage"]["niveau"]), (ecrite["joueur"] as Dictionary).size(), ", ".join(ecarts) if not ecarts.is_empty() else "aucun", loin,
		", au refuge : un ennemi à %.0f m de là" % ennemi if ecarte else ""])


# Sans la longue-vue, divine ou simple (l'échange est vérifié à part), ni la place vide qu'elle laisse dans une liste.
func _sans_la_divine(quoi: Variant) -> Variant:
	if quoi is Array:
		return quoi.filter(func(x: Variant) -> bool: return not (x is String and x in ["", "longue_vue", "longue_vue_commune"]) and not (x is Dictionary and (x.is_empty() or x.get("cle") in ["longue_vue", "longue_vue_commune"]))).map(_sans_la_divine)
	if quoi is Dictionary:
		var reste := {}
		for cle in quoi:
			if not cle in ["longue_vue", "longue_vue_a_sa_place"]:
				reste[cle] = _sans_la_divine(quoi[cle])
		return reste
	return quoi


func _comparer(avant: Variant, apres: Variant, ou: String, ecarts: PackedStringArray) -> void:
	if avant is Dictionary and apres is Dictionary:
		for cle in avant:
			if cle in ["pv", "mana", "nombre_etapes"]:
				continue  # ils remontent seuls ; le nombre d'étapes d'une quête est celui de la version ouverte
			if apres.has(cle):
				_comparer(avant[cle], apres[cle], ou + "/" + str(cle), ecarts)
			else:
				ecarts.append("%s/%s perdu" % [ou, cle])
	elif JSON.stringify(avant) != JSON.stringify(apres):
		ecarts.append("%s : %s -> %s" % [ou, str(avant).left(60), str(apres).left(60)])
