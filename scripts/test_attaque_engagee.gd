extends SceneTree
## Qui lance l'attaque automatique (carte d'essai), avec de vrais clics.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_attaque_engagee.gd
## Comme dans WoW : clic gauche et Tab choisissent, clic droit attaque.

const BancCombat := preload("res://scripts/banc_combat.gd")
const PLAINE := Vector3(30, 0, -20)
const VIDE := Vector2(120, 500)  # loin de tout ennemi et de l'interface
## Images pour qu'un coup dont le geste a commencé porte : il touche encore
## l'ancienne cible.
const COUP_PARTI := 15

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ciblage: Node
var _auto: Node
var _gauche: Node3D  # deux squelettes à portée d'épée, devant le héros
var _droite: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	BancCombat.rythme_d_avant(root)  # le nouveau : test_combats_dynamiques.gd
	await _charger("res://scenes/essai.tscn")
	await _tester_clics()
	await _tester_changement()
	await _tester_perte()
	await _tester_capacites()
	await _tester_neutre()
	await _tester_mort()
	await _tester_carte_de_jeu()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_clics() -> void:
	print("-- Clics --")
	await _neuf()
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_gauche))
	_verifier(_ciblage.cible_actuelle() == _gauche and await _coups(180) == [0, 0],
		"clic gauche : choisi, aucun coup en 3 s")
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_gauche))
	_verifier(await _coups(120) == [0, 0], "second clic gauche sur lui : toujours rien")
	await _cliquer(MOUSE_BUTTON_RIGHT, _sur(_gauche), 80.0)
	_verifier(await _coups(120) == [0, 0], "clic droit qui tourne la vue : toujours rien")
	await _placer()
	await _cliquer(MOUSE_BUTTON_RIGHT, _sur(_gauche))
	var coups := await _coups(180)
	_verifier(coups[0] == 3 and coups[1] == 0, "clic droit sur la cible déjà choisie : l'arme frappe %s" % [coups])
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_gauche))
	coups = await _coups(180)
	_verifier(coups[0] == 3, "un clic gauche sur elle n'arrête pas l'attaque %s" % [coups])
	await _neuf()
	await _cliquer(MOUSE_BUTTON_RIGHT, _sur(_droite))
	coups = await _coups(180)
	_verifier(_ciblage.cible_actuelle() == _droite and coups == [0, 3],
		"clic droit sans cible : choisi et frappé %s" % [coups])


func _tester_changement() -> void:
	print("-- Changement de cible --")
	await _neuf()
	await _tab()
	var premiere: Node3D = _ciblage.cible_actuelle()
	_verifier(premiere in [_gauche, _droite] and await _coups(180) == [0, 0], "Tab : choisi, aucun coup")
	await _tab()
	_verifier(_ciblage.cible_actuelle() != premiere and await _coups(180) == [0, 0], "Tab encore : toujours rien")
	await _neuf()
	_ciblage.attaquer(_gauche)
	await _coups(60)
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_droite))
	await _images(COUP_PARTI)
	var coups := await _coups(180)
	_verifier(coups[0] == 0 and coups[1] >= 2, "attaque en cours, clic gauche sur l'autre : elle continue sur lui %s" % [coups])
	await _tab()
	await _images(COUP_PARTI)
	coups = await _coups(180)
	_verifier(_ciblage.cible_actuelle() == _gauche and coups[0] >= 2 and coups[1] == 0,
		"puis Tab : elle suit encore %s" % [coups])


func _tester_perte() -> void:
	print("-- Cible perdue ou morte --")
	await _neuf()
	_ciblage.attaquer(_gauche)
	await _coups(60)
	await _cliquer(MOUSE_BUTTON_LEFT, VIDE)
	_verifier(_ciblage.cible_actuelle() == null and not _auto.engagee, "clic dans le vide : cible et attaque perdues")
	await _images(COUP_PARTI)
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_gauche))
	_verifier(await _coups(120) == [0, 0], "la choisir de nouveau ne relance rien")
	_ciblage.attaquer(_gauche)
	await _coups(60)
	await _touche(KEY_ESCAPE)
	_verifier(_ciblage.cible_actuelle() == null and not _auto.engagee, "Échap : de même")
	var victime := await _squelette(0.0)
	_gauche.global_position += Vector3(0, 0, 60)
	_ciblage.attaquer(victime)
	await _coups(60)
	victime.subir_degats(1000000)
	await _images(3)
	_verifier(not victime.est_vivant() and _ciblage.cible_actuelle() == null and not _auto.engagee,
		"la cible meurt : l'attaque s'arrête")
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_droite))
	_verifier(_ciblage.cible_actuelle() == _droite and await _coups(120) == [0, 0],
		"clic gauche sur le suivant : aucun coup")
	victime.queue_free()


func _tester_capacites() -> void:
	print("-- Capacités --")
	for cas in [["coup_puissant", true], ["lancer_poignards", true], ["boule_de_feu", false], ["foudre", false],
			["dash", false], ["blocage", false]]:
		await _neuf()
		_ciblage.choisir(_gauche)
		var parti: bool = _combat.lancer(cas[0])
		await _images(150)  # l'incantation la plus longue dure 2 s
		_verifier(parti and _auto.engagee == cas[1],
			"%s sur la cible : l'attaque %s" % [cas[0], "s'engage" if cas[1] else "ne s'engage pas"])
	await _neuf()
	_ciblage.attaquer(_gauche)
	_combat.lancer("foudre")
	await _images(150)
	_verifier(_auto.engagee, "un sort magique n'arrête pas une attaque en cours")


func _tester_neutre() -> void:
	print("-- Créature neutre --")
	await _neuf()
	var calmes: Dictionary = _droite.donnees
	_droite.donnees = calmes.duplicate()
	_droite.donnees["attitude"] = "neutre"
	_droite.etat = _droite.Etat.REPOS
	_verifier(_droite.est_neutre(), "elle est neutre")
	_ciblage.attaquer(_gauche)
	await _coups(60)
	await _cliquer(MOUSE_BUTTON_LEFT, _sur(_droite))
	await _images(COUP_PARTI)
	_verifier(_ciblage.cible_actuelle() == _droite and await _coups(120) == [0, 0],
		"clic gauche sur elle pendant une attaque : on ne la frappe pas")
	await _cliquer(MOUSE_BUTTON_RIGHT, _sur(_droite))
	_verifier((await _coups(120))[1] == 2, "clic droit sur elle : on l'attaque")
	_droite.donnees = calmes


func _tester_mort() -> void:
	print("-- Mort du héros --")
	await _neuf()
	_ciblage.attaquer(_gauche)
	await _images(5)
	_combat.tuer()
	_verifier(not _auto.engagee, "le héros meurt : l'attaque s'arrête")


func _tester_carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	await _charger("res://scenes/main.tscn")
	await _placer()
	var pv := _pv(_gauche)
	await _cliquer(MOUSE_BUTTON_RIGHT, _sur(_gauche))
	await _images(180)
	_verifier(_auto == null and _ciblage.cible_actuelle() == _gauche and _pv(_gauche) == pv,
		"clic droit : choisi, sans attaque automatique, comme avant")


# ---------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


## Coups portés à [gauche, droite] en [param n] images.
func _coups(n: int) -> Array:
	var comptes := [0, 0]
	var noter := func(cible: Node, _degats: int) -> void:
		comptes[0 if cible == _gauche else 1] += 1
	_auto.frappe.connect(noter)
	await _images(n)
	_auto.frappe.disconnect(noter)
	return comptes


func _charger(chemin: String) -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ciblage = _joueur.get_node("Ciblage")
	_auto = _combat.get_node_or_null("CoupAutomatique")
	# Seuls deux squelettes immobiles restent en scène.
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	for coffre in get_nodes_in_group("coffres"):  # l'un d'eux est sur PLAINE
		coffre.queue_free()
	for e in _scene.get_node("Ennemis").get_children():
		e.queue_free()
	_joueur.global_position = PLAINE + Vector3(0, 0.1, 0)
	_joueur.reset_physics_interpolation()
	await _images(30)
	_gauche = await _squelette(-35.0)
	_droite = await _squelette(35.0)


func _squelette(angle: float) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = "squelette_guerrier"
	_scene.get_node("Ennemis").add_child(e)
	e.set_physics_process(false)
	_rendre_solide(e)
	_poser(e, angle)
	await _images(3)
	return e


# Une cible qui ne meurt pas. À refaire quand le héros change de niveau : la vie
# d'un squelette le suit.
func _rendre_solide(e: Node3D) -> void:
	e.personnage.definir_pv_max(100000)
	e.personnage.definir_pv(100000)


## Pose [param e] à 2 m du héros, tourné de [param angle] degrés.
func _poser(e: Node3D, angle: float) -> void:
	e.global_position = _joueur.global_position \
		+ _joueur.devant().rotated(Vector3.UP, -deg_to_rad(angle)) * 2.0
	e.reset_physics_interpolation()


## Le héros et les deux squelettes à leur place, sans rien changer à l'attaque.
func _placer() -> void:
	_joueur.global_position = PLAINE + Vector3(0, 0.1, 0)
	_joueur.velocity = Vector3.ZERO
	_joueur.get_node("CameraPivot").rotation.y = 0.0
	_joueur.get_node("CameraPivot").aligner_le_heros()
	_joueur.reset_physics_interpolation()
	await _images(5)
	_poser(_gauche, -35.0)
	_poser(_droite, 35.0)
	await _images(20)


func _neuf() -> void:
	_ciblage.perdre()
	_combat.interrompre()
	_combat._recharges.clear()
	_auto._attente = 0.0
	root.get_node("Joueur").personnage.restaurer_tout()
	_rendre_solide(_gauche)
	_rendre_solide(_droite)
	await _placer()


func _pv(e: Node3D) -> int:
	return e.personnage.obtenir_pv()


func _sur(e: Node3D) -> Vector2:
	return root.get_camera_3d().unproject_position(e.global_position + Vector3(0, 1.0, 0))


## Clic bref ; avec [param glisse] pixels de souris entre l'appui et le relâchement.
func _cliquer(bouton: MouseButton, ou: Vector2, glisse := 0.0) -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.pressed = appuye
		clic.position = ou
		root.push_input(clic, true)
		await process_frame
		if appuye and glisse > 0.0:
			var mouvement := InputEventMouseMotion.new()
			mouvement.position = ou
			mouvement.relative = Vector2(glisse, 0.0)
			root.push_input(mouvement, true)
			await process_frame
	await process_frame


func _tab() -> void:
	await _touche(KEY_TAB)


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.keycode = code
		touche.pressed = appuye
		root.push_input(touche, true)
		await process_frame
