extends SceneTree
## Sensation d'impact : l'affichage se fige, pas le temps du jeu.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_impact.gd

const Cartes := preload("res://scripts/cartes.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const BancCombat := preload("res://scripts/banc_combat.gd")

var _echecs := 0
var _joueur: CharacterBody3D
var _combat: Node
var _arbre: AnimationTree
var _impact: Node
var _temps_jeu := 0.0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _charger(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(90)
	_joueur = current_scene.find_child("Player", true, false)
	_combat = _joueur.get_node("CombatJoueur")
	_arbre = _joueur.get_node("ArbreAnimation")
	_impact = _joueur.get_node("Impact")
	root.get_node("Joueur").personnage.invulnerable = true


func _squelette() -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = "squelette_guerrier"
	e.position = _joueur.global_position + _joueur.devant() * 1.5
	current_scene.add_child(e)
	await _images(3)
	e.personnage.definir_pv_max(100000)
	e.personnage.definir_pv(100000)
	# Sur la carte d'essai, le coup puissant ne part pas sans cible.
	_joueur.get_node("Ciblage").choisir(e)
	return e


## Attend que l'effet de la capacité lancée se produise (3 s au plus).
func _attendre_le_coup() -> bool:
	var parti := [false]
	var noter := func(_capacite: Dictionary) -> void: parti[0] = true
	_combat.capacite_appliquee.connect(noter)
	for i in 180:
		await _images(1)
		if parti[0]:
			break
	_combat.capacite_appliquee.disconnect(noter)
	return parti[0]


## Suit 40 images à partir du coup sur [param e] et dit ce qui s'est vu.
func _observer(e: Node3D) -> Dictionary:
	var vu := {"gel": 0, "fige": 0, "secousse": 0.0, "recul": 0.0}
	for i in 40:
		if _arbre.gel > 0.0:
			vu.gel += 1
		if e.lecteur.speed_scale == 0.0:
			vu.fige += 1
		var camera := root.get_camera_3d()
		vu.secousse = maxf(vu.secousse, absf(camera.v_offset))
		vu.recul = maxf(vu.recul, e.get_node("Modele").position.length())
		await _images(1)
	return vu


func _lancer() -> void:
	BancCombat.rythme_d_avant(root)  # le nouveau : test_combats_dynamiques.gd
	await _charger("essai")
	var id := "coup_puissant"
	var e: Node3D = await _squelette()

	print("--- coup au clavier ---")
	var recharge_avant := -1.0
	var pendant := []   # [recharge restante, image] relevés pendant l'arrêt
	_verifier(_combat.lancer(id), "coup lancé")
	var camera := root.get_camera_3d()
	var avant_camera := camera.global_transform
	var sonde := create_timer(100.0, false)
	_verifier(await _attendre_le_coup(), "le coup touche")
	for i in 40:
		if _arbre.gel > 0.0:
			pendant.append([_combat.recharge_restante(id), Engine.get_physics_frames(),
				sonde.time_left, Engine.time_scale, paused, AudioServer.playback_speed_scale])
		await _images(1)
	_verifier(pendant.size() >= 2, "l'image se fige %d images" % pendant.size())
	if pendant.size() >= 2:
		var images: int = pendant[-1][1] - pendant[0][1]
		var recharge: float = pendant[0][0] - pendant[-1][0]
		var minuterie: float = pendant[0][2] - pendant[-1][2]
		_verifier(absf(recharge - images / 60.0) < 0.02 and absf(minuterie - images / 60.0) < 0.02,
			"pendant l'arrêt le temps court : recharge -%.3f s, minuterie -%.3f s en %d images" % [recharge, minuterie, images])
		_verifier(pendant.all(func(r): return r[3] == 1.0 and not r[4] and r[5] == 1.0),
			"ni temps ralenti, ni pause, ni son ralenti")
	_verifier(camera.h_offset == 0.0 and camera.v_offset == 0.0, "caméra revenue à sa place")

	print("--- ce qui se voit ---")
	await _images(200)
	_combat.lancer(id)
	await _attendre_le_coup()
	var vu := await _observer(e)
	_verifier(vu.gel > 0 and vu.fige > 0, "joueur et cible figés (%d, %d)" % [vu.gel, vu.fige])
	_verifier(vu.secousse > 0.0 and vu.secousse <= 0.041, "secousse légère (%.3f m)" % vu.secousse)

	print("--- attaque annoncée au sol ---")
	await _images(200)
	var zone := Effets.disque(_joueur, 3.0, Color(1, 0, 0, 0.4))
	_combat.lancer(id)
	await _attendre_le_coup()
	vu = await _observer(e)
	_verifier(vu.gel > 0 and vu.secousse == 0.0, "pas de secousse (%.3f m)" % vu.secousse)
	zone.free()

	print("--- coup automatique, sort ---")
	await _images(200)
	e.subir_degats(50)
	vu = await _observer(e)
	_verifier(vu.gel == 0 and vu.fige == 0 and vu.secousse == 0.0, "ni arrêt ni secousse")
	_verifier(vu.recul > 0.0 and vu.recul < 0.1, "recul discret (%.2f m)" % vu.recul)

	print("--- carte de jeu ---")
	await _charger("jeu")
	e = await _squelette()
	_verifier(not _impact.is_in_group("impact") and not _impact.is_processing(), "impact éteint")
	_combat.lancer("coup_puissant")
	_verifier(await _attendre_le_coup(), "carte de jeu : le coup touche")
	vu = await _observer(e)
	_verifier(vu.gel == 0 and vu.fige == 0 and vu.secousse == 0.0 and vu.recul == 0.0, "aucun effet")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
