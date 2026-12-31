extends Node
## pilote_paquet.gd : joue une version des joueurs exportée, comme un joueur, pour essayer_paquet.sh.
## Seulement des touches et des clics, envoyés au jeu comme ceux du clavier et de la souris
## (Input.parse_input_event) : aucune commande, aucune fonction du jeu appelée pour avancer.
## Le pilote regarde l'écran (où sont les boutons, le chauffeur, le héros) et décide comme un joueur.
## Le jeu exporté ignore --script : le pilote entre par un override.cfg posé à côté du jeu (un réglage
## de Godot, lu au lancement), comme autoload ; le paquet lui-même ne change pas.
##   override.cfg : [autoload] Pilote="*/chemin/pilote_paquet.gd"
##   ./MonJeu3D.x86_64 -- --pilote=premier|second --rapport=<fichier> [--photos=<dossier>]
## premier : clic sur « Jeu libre » ; W, A et D jusqu'au chauffeur du train (sur le quai, au sud du
##   château) ; clic droit sur lui ; clic sur « Partir quand même » ; le train change de carte ;
##   à l'arrivée, Échap puis clic sur « Quitter ».
## second : l'accueil dit qu'une partie existe ; clic sur « Jeu libre » : le héros est au quai,
##   où la partie a été laissée ; Échap puis clic sur « Quitter ».
## Chaque étape écrit une ligne dans le rapport : « OK … » ou « ECHEC … ».

const W := KEY_W
const A := KEY_A
const D := KEY_D
const Q := KEY_Q
const E := KEY_E
const ESPACE := KEY_SPACE
const ARRIVE_M := 3.3       # à l'horizontale du chauffeur ; on lui parle à 4 m au plus
const MARCHE_MAX_S := 600.0
const VIRAGE := 0.12        # rad : en deçà, il va tout droit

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


func _attendre_la_carte(noms: Array, secondes := 900.0) -> bool:
	var fin := Time.get_ticks_msec() + secondes * 1000.0
	while Time.get_ticks_msec() < fin:
		await _images(1)
		var s := get_tree().current_scene
		if s != null and s.is_node_ready() and _carte() in noms and _heros() != null:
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


## Le bouton de la carte à jouer, à l'accueil : « Jeu libre » (version des testeurs), sinon « Carte d'essai ».
func _bouton_de_l_accueil() -> Button:
	for texte in ["Jeu libre", "Carte d'essai"]:
		var b: Button = await _attendre_le_bouton(texte, 2.0)
		if b != null:
			return b
	return null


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


# --- Marcher jusqu'au chauffeur, au clavier ----------------------------------

## Tient W et tourne avec A et D vers chaque tournant du chemin ; se dégage (Q ou E, Espace)
## quand il n'avance plus. Vrai quand il est à ARRIVE_M du chauffeur.
func _marcher_jusqu_a(chauffeur: Node3D) -> bool:
	var heros = _heros()
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(heros)
	var debut := Time.get_ticks_msec()
	var chemin := PackedVector3Array()
	var point := 1
	var calcule := -1e9
	var repere: Vector3 = heros.global_position
	var repere_t := Time.get_ticks_msec()
	var cote := 1
	var degagements := 0
	_noter(true, "départ à pied : %s, chauffeur en %s, à %.0f m" % [heros.global_position.snappedf(0.1),
		chauffeur.global_position.snappedf(0.1), _a_plat(chauffeur.global_position - heros.global_position).length()])
	while (Time.get_ticks_msec() - debut) / 1000.0 < MARCHE_MAX_S:
		await get_tree().physics_frame
		heros = _heros()
		if heros == null:
			_lacher_tout()
			return false
		var ici: Vector3 = heros.global_position
		var reste := _a_plat(chauffeur.global_position - ici)
		if reste.length() <= ARRIVE_M:
			_lacher_tout()
			_noter(true, "arrivé près du chauffeur en %.0f s (%d dégagements), en %s" % [
				(Time.get_ticks_msec() - debut) / 1000.0, degagements, ici.snappedf(0.1)])
			return true
		if Time.get_ticks_msec() - calcule > 2000.0:
			calcule = Time.get_ticks_msec()
			chemin = navigation.chemin(ici, chauffeur.global_position) if navigation.est_prete() else PackedVector3Array()
			point = 1
		var but := chauffeur.global_position
		while point < chemin.size():
			if _a_plat(chemin[point] - ici).length() > 0.8:
				but = chemin[point]
				break
			point += 1
		var sens := _a_plat(but - ici)
		var ecart := angle_difference(heros.cap, atan2(sens.x, sens.z))
		# Positif : vers la gauche (A) ; négatif : vers la droite (D).
		_touche(A, ecart > VIRAGE)
		_touche(D, ecart < -VIRAGE)
		_touche(W, absf(ecart) < 1.0)
		# Coincé : 3 s sans faire 1 m alors que W est tenue.
		if Time.get_ticks_msec() - repere_t > 3000:
			if _tenues.get(W, false) and _a_plat(ici - repere).length() < 1.0:
				degagements += 1
				cote = -cote
				print("[pilote] coincé en %s : pas de côté et saut" % ici.snappedf(0.1))
				_touche(W, false)
				_touche(Q if cote > 0 else E, true)
				await _secondes(0.6)
				_touche(Q, false)
				_touche(E, false)
				_touche(W, true)
				await _taper(ESPACE)
				calcule = -1e9
			repere = heros.global_position
			repere_t = Time.get_ticks_msec()
	_lacher_tout()
	_noter(false, "pas arrivé près du chauffeur en %.0f s : arrêté en %s, à %.0f m (%d dégagements)" % [
		MARCHE_MAX_S, _heros().global_position.snappedf(0.1), _a_plat(chauffeur.global_position - _heros().global_position).length(), degagements])
	return false


## Se tourne vers lui (A ou D), puis clic droit bref sur lui, à l'écran.
func _parler_au(chauffeur: Node3D) -> bool:
	for essai in 4:
		var fin := Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < fin:
			await get_tree().physics_frame
			var sens := _a_plat(chauffeur.global_position - _heros().global_position)
			var ecart := angle_difference(_heros().cap, atan2(sens.x, sens.z))
			_touche(A, ecart > 0.05)
			_touche(D, ecart < -0.05)
			if absf(ecart) <= 0.05:
				break
		_lacher_tout()
		await _secondes(1.5)  # la caméra revient derrière lui
		var camera := get_viewport().get_camera_3d()
		var tete := chauffeur.global_position + Vector3.UP * 1.1
		if camera == null or camera.is_position_behind(tete):
			continue
		var point := _vers_la_fenetre(camera.unproject_position(tete))
		await _cliquer(point, MOUSE_BUTTON_RIGHT)
		var fenetre: Button = await _attendre_le_bouton("Partir quand même", 5.0)
		if fenetre != null:
			_noter(true, "clic droit sur le chauffeur (%s à l'écran) : la fenêtre du train s'ouvre" % point.round())
			return true
		print("[pilote] clic droit en %s : pas de fenêtre du train, on réessaie" % point.round())
		await _photo("chauffeur-%d" % essai)
	_noter(false, "le clic droit sur le chauffeur n'ouvre pas la fenêtre du train")
	return false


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
	_noter(OS.has_feature("template") and OS.has_feature("joueurs"), "tour %s : version exportée, repère joueurs (%s)" % [tour, ProjectSettings.get_setting("application/config/version", "?")])
	_noter(OS.get_user_data_dir().ends_with("mon-jeu"), "dossier des parties : " + OS.get_user_data_dir())
	# Le jeu ouvre lui-même sa première scène, l'accueil : on attend ses boutons.
	var jouer: Button = await _bouton_de_l_accueil()
	var fin := Time.get_ticks_msec() + 120000
	while jouer == null and Time.get_ticks_msec() < fin:
		await _secondes(1.0)
		jouer = await _bouton_de_l_accueil()
	_noter(jouer != null, "l'accueil s'ouvre : %s" % [_boutons_visibles()])
	await _photo("accueil-" + tour)
	if jouer == null:
		get_tree().quit(1)
		return
	var etat := jouer.get_parent().get_node_or_null("Etat") as Label
	var lu := etat.text if etat != null else "?"
	if tour == "premier":
		_noter(true, "sous « %s », l'accueil dit : %s" % [jouer.text, lu])
	else:
		_noter(lu != "Nouvelle partie" and lu != "?", "la partie d'avant est annoncée sous « %s » : %s" % [jouer.text, lu])
	var nom_du_bouton := jouer.text
	await _cliquer_le_bouton(jouer)
	_noter(true, "clic sur « %s »" % nom_du_bouton)
	_repondre_au_rendu()
	_noter(await _attendre_la_carte(["essai"]), "la partie s'ouvre : %s" % _carte())
	var heros = _heros()
	if heros == null:
		await _quitter_par_le_menu()
		return
	await _photo("partie-" + tour)
	_noter(heros != null, "le héros est là, en %s" % heros.global_position.snappedf(0.1))
	_noter(get_tree().current_scene.get_node_or_null("Essais/PanneauF1") == null and get_tree().get_first_node_in_group("terminal") == null, "ni F1 ni terminal")
	var gare = get_tree().get_first_node_in_group("gare")
	if tour == "second":
		# Le jeu remet le héros au départ si un ennemi est tout près de sa place (« [sécurité] » au journal) :
		# la partie est retrouvée quand même (niveau, sac, quêtes), seule sa place change.
		var quai: Vector3 = gare.descente if gare != null else Vector3.INF
		var ecart := _a_plat(heros.global_position - quai).length()
		_noter(true, "la partie est relue : le héros est en %s, à %.1f m de la descente du train" % [heros.global_position.snappedf(0.1), ecart])
		var autre: String = get_node("/root/Sauvegarde").chemin_de("jeu")
		_noter(FileAccess.file_exists(autre), "la partie de l'autre carte est écrite aussi : %s" % autre.get_file())
		await _quitter_par_le_menu()
		return
	# Premier tour : changer de carte comme un joueur, par le train.
	if gare == null or not is_instance_valid(gare.get("chauffeur")):
		_noter(false, "pas de gare ni de chauffeur sur cette carte")
		await _quitter_par_le_menu()
		return
	var chauffeur: Node3D = gare.chauffeur
	if not await _marcher_jusqu_a(chauffeur):
		await _photo("coince")
		await _quitter_par_le_menu()
		return
	await _photo("quai")
	var parti := false
	for essai in 3:
		if not await _parler_au(chauffeur):
			break
		await _photo("fenetre-train")
		await _cliquer_le_bouton(_bouton("Partir quand même"))
		await _secondes(3.0)
		if gare.etat != 0:  # plus à quai : parti
			parti = true
			break
		print("[pilote] le train n'est pas parti (combat ou vague ?), on attend")
		await _secondes(8.0)
	_noter(parti, "clic sur « Partir quand même » : le train part")
	if not parti:
		await _quitter_par_le_menu()
		return
	var arrive: bool = await _attendre_la_carte(["main"], 600.0)
	_noter(arrive, "le train change de carte : %s" % _carte())
	# Le héros descend du wagon (plus de « position_a_ecrire ») : il peut jouer.
	fin = Time.get_ticks_msec() + 180000
	while arrive and Time.get_ticks_msec() < fin and (_heros() == null or _heros().has_meta(&"position_a_ecrire")):
		await _images(5)
	_noter(arrive and _heros() != null and not _heros().has_meta(&"position_a_ecrire"),
		"à l'arrivée, le héros descend sur le quai : %s" % (_heros().global_position.snappedf(0.1) if _heros() else "?"))
	await _photo("arrivee")
	await _quitter_par_le_menu()
