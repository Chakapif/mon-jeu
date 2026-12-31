extends SceneTree
## =============================================================================
## test_curseur_fixe.gd — Un clic ne déplace pas le curseur, tourner la vue le rend
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_curseur_fixe.gd
##
## Boutons et mouvements sont de vrais évènements injectés dans le moteur. Sans
## fenêtre, Godot n'a pas de curseur : FausseSouris le remplace dans
## camera_rig.gd et fait ce que fait Windows. Le vrai curseur reste à voir à
## l'écran.

const Butin := preload("res://scripts/butin.gd")
const DROIT := MOUSE_BUTTON_RIGHT
const GAUCHE := MOUSE_BUTTON_LEFT
const PLAINE := Vector3(30, 0, -20)
const VIDE := Vector2i(300, 300)  # loin de l'interface
const TREMBLE: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1)]

var _scene: Node
var _joueur: CharacterBody3D
var _rig: Node3D
var _ciblage: Node
var _souris: FausseSouris
var _ennemi: CharacterBody3D
var _echecs := 0


## Le curseur, en pixels de la fenêtre. Capturé, Windows le cache au centre et
## l'y garde ; Godot coupe les décimales de la place demandée.
class FausseSouris extends RefCounted:
	var position := Vector2i.ZERO
	var captures := 0
	var mouse_mode := Input.MOUSE_MODE_VISIBLE:
		set(mode):
			if mode == Input.MOUSE_MODE_CAPTURED and mouse_mode != mode:
				captures += 1
				position = DisplayServer.window_get_size() / 2
			mouse_mode = mode

	func warp_mouse(ou: Vector2) -> void:
		if mouse_mode != Input.MOUSE_MODE_CAPTURED:
			position = Vector2i(ou)


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Curseur fixe ===")
	root.size = Vector2i(1280, 720)
	for carte in ["res://scenes/main.tscn", "res://scenes/essai.tscn"]:
		print("-- %s --" % carte.get_file())
		await _charger(carte)
		await _tester_clics_qui_tremblent()
		await _tester_seuil()
		await _tester_rotation()
		await _tester_interruptions()
	await _tester_tailles_de_fenetre()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## La main tremble de trois pixels : le clic fait son effet, le curseur reste
## sous la main, sans capture ni retour en arrière.
func _tester_clics_qui_tremblent() -> void:
	_ennemi.global_position = _joueur.global_position + Vector3(-1.0, 0.0, -4.0)
	await _images(5)
	_clic(DROIT, _a_l_ecran(_ennemi.global_position + Vector3.UP), TREMBLE)
	_verifier_clic(_ciblage.cible_actuelle() == _ennemi, "clic droit sur un ennemi : cible prise")
	if Catalogue.systeme_actif("clic_gauche_cible"):
		_ciblage.perdre()
		_clic(GAUCHE, _a_l_ecran(_ennemi.global_position + Vector3.UP), TREMBLE)
		_verifier_clic(_ciblage.cible_actuelle() == _ennemi, "clic gauche sur un ennemi : cible prise")

	var sac: Inventaire = root.get_node("Joueur").inventaire
	_ennemi.global_position = _joueur.global_position + Vector3(-1.0, 0.0, -1.8)
	_ennemi.subir_degats(1000000)
	_ennemi.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	await _images(10)
	var avant := _epees_rares(sac)
	_clic(DROIT, _a_l_ecran(_ennemi.global_position + Vector3.UP * 0.4), TREMBLE)
	_verifier_clic(_epees_rares(sac) == avant + 1 and _ennemi.butin.is_empty(), "clic droit sur un corps : fouillé")

	var bucheron := _scene.get_node_or_null("Bucheron")
	if bucheron != null and Catalogue.systeme_actif("bois"):
		var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_01")
		await _placer(arbre.global_position + Vector3(0.0, 0.1, 1.8))
		_clic(DROIT, _a_l_ecran(arbre.global_position + Vector3.UP * 1.2), TREMBLE)
		_verifier_clic(bucheron.coupe_en_cours(), "clic droit sur un arbre : on le coupe")
		bucheron.interrompre()

	var pnj: Node3D = _scene.get_node("Pnjs/Maelle")
	await _placer(pnj.global_position + Vector3(0.0, 0.05, 2.5))
	_clic(DROIT, _a_l_ecran(pnj.global_position + Vector3.UP * 1.2), TREMBLE)
	var dialogue := _scene.get_node("Dialogue")
	_verifier_clic(dialogue.est_ouvert(), "clic droit sur Maëlle : on lui parle")
	dialogue.fermer()
	await _placer(PLAINE)


# Sur la carte d'essai, elle porte le niveau du joueur et une tendance parfois tirée au
# hasard : seuls son nom et sa rareté sont sûrs.
func _epees_rares(sac: Inventaire) -> int:
	var total := 0
	var contenu := sac.vers_dictionnaire()
	for cle: String in contenu:
		var objet := Butin.objet_possede(cle)
		if objet["id"] == "epee" and objet["rarete"] == "rare":
			total += int(contenu[cle])
	return total


func _verifier_clic(effet: bool, texte: String) -> void:
	_verifier(effet and _souris.captures == 0 and not _rig.curseur_cache
		and _souris.position == _depart + _somme(TREMBLE),
		"%s (effet %s, %d capture, curseur à %s de la main)" % [texte, effet, _souris.captures,
		_souris.position - _depart - _somme(TREMBLE)])


## Le même réglage sépare le clic (dialogue.gd) de la rotation (camera_rig.gd).
func _tester_seuil() -> void:
	var seuil := int(Catalogue.reglage("souris_seuil_rotation_px"))
	_verifier(seuil > 0, "le seuil est un réglage : %d pixels" % seuil)
	var dialogue := _scene.get_node("Dialogue")
	var clics := [0]
	var noter := func(_point: Vector2) -> void: clics[0] += 1
	dialogue.clic_dans_le_vide.connect(noter)
	for cas in [[seuil, 1, 0], [seuil + 1, 0, 1]]:
		clics[0] = 0
		_clic(DROIT, VIDE, _pas(cas[0]))
		_verifier(clics[0] == cas[1] and _souris.captures == cas[2],
			"%d pixels : %s" % [cas[0], "un clic, sans rotation" if cas[1] == 1 else "une rotation, pas de clic"])
	dialogue.clic_dans_le_vide.disconnect(noter)

	# Passé le seuil, la vue part de zéro : jamais plus que le mouvement du moment.
	_appuyer(DROIT, VIDE)
	var vue := _rig.rotation.y
	var plus_grand := 0.0
	for pas in _pas(60):
		var avant := _rig.rotation.y
		_bouger(pas)
		plus_grand = maxf(plus_grand, absf(angle_difference(avant, _rig.rotation.y)))
	_relacher(DROIT)
	_verifier(plus_grand <= _rig.sensibilite * 1.01
		and _pixels_tournes(vue) == 60 - seuil,
		"pixel par pixel : pas de saut (%.2f pixel au plus), %d pixels tournés sur 60" % [
		plus_grand / _rig.sensibilite, _pixels_tournes(vue)])
	# Une image lente : tout le mouvement arrive d'un coup.
	_appuyer(DROIT, VIDE)
	vue = _rig.rotation.y
	_bouger(Vector2i(60, 0))
	_relacher(DROIT)
	_verifier(_pixels_tournes(vue) == 60 - seuil, "d'un seul coup : la même chose, %d pixels" % _pixels_tournes(vue))


func _tester_rotation() -> void:
	for bouton in [GAUCHE, DROIT]:
		_appuyer(bouton, VIDE)
		var vue := _rig.rotation.y
		for pas in _pas(200):
			_bouger(pas)
		var cache := _souris.mouse_mode == Input.MOUSE_MODE_CAPTURED and _souris.position != VIDE
		_relacher(bouton)
		_verifier(cache and _souris.captures == 1 and _pixels_tournes(vue) > 150 and _rendu(),
			"clic %s, 200 pixels : vue tournée, curseur rendu en %s" % [
			"gauche" if bouton == GAUCHE else "droit", _souris.position])
	# Les deux boutons : rien n'est rendu tant qu'il en reste un.
	_appuyer(DROIT, VIDE)
	_bouger(Vector2i(50, 0))
	_bouton(GAUCHE, true)
	_relacher(DROIT)
	var tenu := _souris.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_relacher(GAUCHE)
	_verifier(tenu and _rendu(), "deux boutons : curseur rendu au second lâcher, en %s" % _souris.position)


## Le bouton est encore tenu quand quelque chose prend la main.
func _tester_interruptions() -> void:
	for cas in ["pause", "fenêtre du jeu quittée", "fenêtre qui montre le curseur", "carte quittée"]:
		_appuyer(DROIT, VIDE)
		_bouger(Vector2i(80, 0))
		var cache := _souris.mouse_mode == Input.MOUSE_MODE_CAPTURED
		match cas:
			"pause":  # menu, terminal
				paused = true
			"fenêtre du jeu quittée":
				_rig.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			"fenêtre qui montre le curseur":  # F1, F2 : elles changent le mode elles-mêmes
				_souris.mouse_mode = Input.MOUSE_MODE_VISIBLE
				await process_frame
			"carte quittée":
				_joueur.remove_child(_rig)
		var rendu := _rendu()
		paused = false
		if _rig.get_parent() == null:
			_joueur.add_child(_rig)
		# Le bouton est toujours enfoncé : la souris est libre.
		var vue := _rig.rotation.y
		_bouger(Vector2i(80, 0))
		var libre := _pixels_tournes(vue) == 0 and _souris.position == VIDE + Vector2i(80, 0)
		_relacher(DROIT)
		_verifier(cache and rendu and libre and _souris.position == VIDE + Vector2i(80, 0),
			"%s pendant la rotation : curseur rendu à sa place, puis libre" % cas)
		await _images(2)


## Fenêtre agrandie : le jeu est étiré, le curseur se compte en pixels de l'écran.
func _tester_tailles_de_fenetre() -> void:
	print("-- Tailles de fenêtre --")
	for taille in [Vector2i(1920, 1080), Vector2i(1366, 768), Vector2i(2560, 1440), Vector2i(1707, 960)]:
		root.size = taille
		await _images(2)
		var pire := 0
		var place := Vector2i(root.get_final_transform() * Vector2(300, 280))
		for i in 60:
			var ou := place + Vector2i(i * 2, i)
			_appuyer(GAUCHE, ou)
			_bouger(Vector2i(100, 0))
			_relacher(GAUCHE)
			var ecart := (_souris.position - ou).abs()
			pire = maxi(pire, maxi(ecart.x, ecart.y))
		_verifier(_souris.captures == 1 and pire == 0,
			"%s (jeu étiré %.3f fois) : 60 places, %d pixel d'écart au plus" % [
			taille, root.get_final_transform().get_scale().x, pire])
	root.size = Vector2i(1280, 720)


# ---------------------------------------------------------------------------

var _depart := Vector2i.ZERO  # le curseur au moment de l'appui


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _charger(chemin: String) -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_ciblage = _joueur.get_node("Ciblage")
	_rig = _joueur.get_node("CameraPivot")
	_souris = FausseSouris.new()
	_rig.souris = _souris
	for ennemi in _scene.get_node("Ennemis").get_children():
		ennemi.set_physics_process(false)
	_ennemi = _scene.get_node("Ennemis").get_child(0)
	for coffre in get_nodes_in_group("coffres"):  # l'un d'eux est sur PLAINE
		coffre.queue_free()
	await _placer(PLAINE)


## Le héros à [param lieu], tourné vers -Z, caméra derrière lui.
func _placer(lieu: Vector3) -> void:
	_joueur.global_position = lieu + Vector3(0.0, 0.1, 0.0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_rig.rotation.y = 0.0
	_rig.aligner_le_heros()
	await _images(30)


func _a_l_ecran(point: Vector3) -> Vector2i:
	return Vector2i(root.get_final_transform() * root.get_camera_3d().unproject_position(point))


func _somme(pas: Array[Vector2i]) -> Vector2i:
	return pas.reduce(func(a, b): return a + b, Vector2i.ZERO)


## [param n] mouvements d'un pixel vers la droite.
func _pas(n: int) -> Array[Vector2i]:
	var liste: Array[Vector2i] = []
	for i in n:
		liste.append(Vector2i(1, 0))
	return liste


func _pixels_tournes(avant: float) -> int:
	return roundi(absf(angle_difference(avant, _rig.rotation.y)) / _rig.sensibilite)


## Visible, et exactement où il était à l'appui.
func _rendu() -> bool:
	return _souris.mouse_mode == Input.MOUSE_MODE_VISIBLE and _souris.position == _depart \
		and not _rig.curseur_cache and not _rig.en_rotation()


## Tout part dans la même image : la durée du clic ne dépend pas de la machine.
func _clic(bouton: MouseButton, ou: Vector2i, mouvements: Array[Vector2i]) -> void:
	_appuyer(bouton, ou)
	for pas in mouvements:
		_bouger(pas)
	_relacher(bouton)


func _appuyer(bouton: MouseButton, ou: Vector2i) -> void:
	_souris.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_souris.position = ou
	_souris.captures = 0
	_depart = ou
	_bouton(bouton, true)


func _relacher(bouton: MouseButton) -> void:
	_bouton(bouton, false)


func _bouton(bouton: MouseButton, enfonce: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = enfonce
	clic.position = _souris.position
	_envoyer(clic)


func _bouger(pixels: Vector2i) -> void:
	if _souris.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_souris.position += pixels
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = _souris.position
	mouvement.relative = pixels
	mouvement.screen_relative = pixels
	_envoyer(mouvement)


# Remis tout de suite : sans cela, Godot réunit les mouvements d'une même image.
func _envoyer(evenement: InputEvent) -> void:
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()
