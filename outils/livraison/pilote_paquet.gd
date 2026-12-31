extends Node
## pilote_paquet.gd : joue une version des joueurs exportée, comme un joueur, pour essayer_paquet.sh.
## Seulement des touches et des clics, envoyés au jeu comme ceux du clavier et de la souris
## (Input.parse_input_event) : aucune commande, aucune fonction du jeu appelée pour avancer.
## Le pilote regarde l'écran (où sont les boutons, le héros) et décide comme un joueur.
## Le jeu exporté ignore --script : le pilote entre par un override.cfg posé à côté du jeu (un réglage
## de Godot, lu au lancement), comme autoload ; le paquet lui-même ne change pas.
##   override.cfg : [autoload] Pilote="*/chemin/pilote_paquet.gd"
##   ./MonJeu3D.x86_64 -- --pilote=premier|second --rapport=<fichier> [--photos=<dossier>]
## premier : l'accueil des joueurs dit « Jouer » ; clic ; la partie s'ouvre ; W tenue quelques
##   secondes, A et D : le héros marche et tourne ; Échap puis clic sur « Quitter » : la partie s'écrit.
## second : l'accueil dit « Continuer » et l'état de la partie ; clic : la partie revient ; Échap,
##   « Changer de carte », « Autres mondes », un autre monde : il s'ouvre ; Échap, « Changer de
##   carte », « Continuer » : retour dans la partie ; Échap puis « Quitter ».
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


## W tenue, puis A, puis D : le héros marche et tourne. Rend la distance faite.
func _marcher_un_peu() -> float:
	var heros = _heros()
	var depart: Vector3 = heros.global_position
	var cap: float = heros.cap
	for touche: Key in [W, A, W, D]:
		_touche(touche, true)
		await _secondes(4.0)
		_touche(touche, false)
		await _images(3)
	heros = _heros()
	var fait := _a_plat(heros.global_position - depart).length()
	_noter(fait > 0.5,
		"au clavier (W, A, W, D, 4 s chacune) : %.1f m faits, cap %.2f -> %.2f rad" % [fait, cap, heros.cap])
	return fait


## Échap, puis clic sur « Quitter » : la partie s'écrit, le jeu se ferme.
func _quitter_par_le_menu() -> void:
	_lacher_tout()
	for essai in 3:
		await _taper(KEY_ESCAPE)
		var quitter: Button = await _attendre_le_bouton("Quitter", 10.0)
		if quitter != null:
			_noter(true, "Échap ouvre le menu : %s" % [_boutons_visibles()])
			await _photo("menu-" + _carte())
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
		elif a.begins_with("--rapport="):
			_rapport = a.get_slice("=", 1)
		elif a.begins_with("--photos="):
			_photos = a.get_slice("=", 1)
	var debut := Time.get_ticks_msec()
	_noter(OS.has_feature("template") and OS.has_feature("joueurs"), "tour %s : version exportée, repère joueurs (%s)" % [tour, ProjectSettings.get_setting("application/config/version", "?")])
	_noter(OS.get_user_data_dir().ends_with("mon-jeu"), "dossier des parties : " + OS.get_user_data_dir())
	# Le jeu ouvre lui-même sa première scène, l'accueil des joueurs : on attend son grand bouton.
	var jouer: Button = null
	var fin := Time.get_ticks_msec() + 180000
	while jouer == null and Time.get_ticks_msec() < fin:
		jouer = await _bouton_de_l_accueil()
	_noter(jouer != null, "l'accueil des joueurs s'ouvre en %s : %s" % [_depuis_s(debut), _boutons_visibles()])
	await _photo("accueil-" + tour)
	if jouer == null:
		get_tree().quit(1)
		return
	var attendu := "Jouer" if tour == "premier" else "Continuer"
	_noter(jouer.text == attendu, "le grand bouton dit « %s » (attendu « %s »), et dessous : %s" % [jouer.text, attendu, _sous_le_bouton(jouer)])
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
	_noter(get_tree().current_scene.get_node_or_null("Essais/PanneauF1") == null and get_tree().get_first_node_in_group("terminal") == null, "ni F1 ni terminal")
	if tour == "premier":
		await _marcher_un_peu()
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
	var ligne := get_tree().root.find_child("AccueilJoueurs", true, false)
	var monde: Node = ligne.find_child(AUTRE, true, false) if ligne else null
	var bouton: Button = (monde.get_node_or_null("Bouton") as Button) if monde else null
	_noter(bouton != null and bouton.is_visible_in_tree(), "« Autres mondes » : %s" % [_boutons_visibles()])
	await _photo("autres-mondes")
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
	t = Time.get_ticks_msec()
	await _cliquer_jusqu_a_effet(retour)
	_noter(await _attendre_la_carte(["essai"]), "clic sur « Continuer » : la partie revient en %s (%s)" % [_depuis_s(t), _carte()])
	await _photo("retour")
	_noter(true, "tour second : %s en tout" % _depuis_s(debut))
	await _quitter_par_le_menu()
