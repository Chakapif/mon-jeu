extends SceneTree
## =========================================================================
## test_vol_combat.gd — Vol de combat : durée, pilotage, attaques en vol
## =========================================================================
## godot --headless --fixed-fps 60 --path . -s res://scripts/test_vol_combat.gd

const TREMPLIN := preload("res://scenes/tremplin_combat.tscn")
const HAUTEUR := 40.0

var _scene: Node3D
var _joueur: CharacterBody3D
var _vol: Node3D
var _combat: Node
var _ciblage: Node
var _commences := 0
var _termines := 0
var _echecs := 0
var _carte := "res://scenes/main.tscn"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du vol de combat ===")
	await _tester_duree_et_pilotage()
	await _tester_attaques()
	_carte = "res://scenes/essai.tscn"  # Tab n'est allumé que là
	await _tester_dragon_au_decollage()
	_carte = "res://scenes/main.tscn"
	await _tester_ile()
	await _tester_eau()
	await _tester_mort_et_changement_de_carte()
	await _tester_tremplin_ordinaire()
	_carte = "res://scenes/essai.tscn"  # le lac et les îles
	await _tester_descente()
	_carte = "res://scenes/main.tscn"
	await _tester_retour_vers_le_boss()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger() -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(_carte).instantiate()
	root.add_child(_scene)
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_vol = _joueur.get_node("VolPlane")
	_combat = _joueur.get_node("CombatJoueur")
	_ciblage = _joueur.get_node("Ciblage")
	_commences = 0
	_termines = 0
	_vol.vol_combat_commence.connect(func(_duree): _commences += 1)
	_vol.vol_combat_termine.connect(func(): _termines += 1)
	await _attendre(0.5)


## Plate-forme en plein ciel avec son tremplin ; le joueur tombe dedans.
func _sauter_du_tremplin(tremplin: Node3D = null) -> void:
	_bloc(Vector3(0.0, HAUTEUR - 0.5, 170.0), Vector3(6.0, 1.0, 6.0))
	if tremplin == null:
		tremplin = TREMPLIN.instantiate()
	tremplin.position = Vector3(0.0, HAUTEUR, 170.0)
	_scene.add_child(tremplin)
	_joueur.global_position = Vector3(0.0, HAUTEUR + 1.2, 170.0)
	_joueur.velocity = Vector3.ZERO
	await _jusqu_a(func(): return _vol.actif(), 2.0)


func _decoller() -> void:
	await _charger()
	await _sauter_du_tremplin()
	await _jusqu_a(func(): return _vol.en_vol_de_combat(), 3.0)


## Un ennemi qui flotte à [param ecart] du joueur, à la place du dragon.
func _cible_volante(ecart: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = _joueur.global_position + ecart
	_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	ennemi.add_to_group("dragons_volants")
	return ennemi


func _bloc(position: Vector3, taille: Vector3) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = position
	_scene.add_child(corps)


func _tester_duree_et_pilotage() -> void:
	await _charger()
	await _sauter_du_tremplin()
	_verifier(not _combat.lancer("lancer_poignards"), "pendant la montée : pas d'attaque")
	await _jusqu_a(func(): return _vol.en_vol_de_combat(), 3.0)
	_verifier(_commences == 1 and _vol.temps_restant() > 9.9, "le vol de combat commence")
	var images := 0
	var depart := _joueur.global_position
	await _attendre_images(60)
	images += 61
	_verifier(_joueur.global_position.distance_to(depart) < 0.3,
		"sans touche : on reste sur place, à la même altitude")
	_verifier(_vol._compte.visible and _vol._compte.text.ends_with("9 s"),
		"compte à rebours : « %s »" % _vol._compte.text)
	_verifier(_scene.get_node("Hud/Racine/BarreSorts").modulate.a == 1.0, "les cases sont actives")
	_verifier(not _combat.lancer("dash"), "carte de jeu : pas de dash en vol (sur la carte d'essai, voir test_vol_combat_vif.gd)")
	var face: Vector3 = _joueur.devant()
	for essai in [["sauter", Vector3.UP], ["descendre", Vector3.DOWN], ["avancer", face],
			["pas_droite", face.cross(Vector3.UP)]]:
		var avant := _joueur.global_position
		Input.action_press(essai[0])
		await _attendre_images(30)
		Input.action_release(essai[0])
		images += 31
		var ecart: float = (_joueur.global_position - avant).dot(essai[1])
		_verifier(ecart > 2.0, "« %s » : %.1f m" % [essai[0], ecart])
	while _vol.en_vol_de_combat() and images < 900:
		await physics_frame
		images += 1
	_verifier(absi(images - 600) <= 3 and _termines == 1, "durée : %d images pour 600" % images)
	_verifier(_vol.etat == _vol.Etat.RETOUR and not _vol._compte.visible, "puis la descente")
	_verifier(_scene.get_node("Hud/Racine/BarreSorts").modulate.a == 1.0
		and _combat.lancer("lancer_poignards"), "en descente : les attaques restent")
	_verifier(not _combat.lancer("dash"), "carte de jeu : pas de dash en descente")
	await _attendre(1.0)
	_verifier(is_equal_approx(_joueur.velocity.y, -7.0), "chute régulière")
	await _jusqu_a(func(): return not _vol.actif(), 30.0)
	_verifier(_joueur.get_node("CameraPivot").pitch_max_deg == 20.0, "caméra remise")


func _tester_attaques() -> void:
	for essai in [["coup_rapide", Vector3(0.0, 0.8, -2.0)], ["coup_puissant", Vector3(0.0, -1.5, -1.0)],
			["lancer_poignards", Vector3(0.0, 4.0, -9.0)], ["boule_de_feu", Vector3(2.0, -5.0, -9.0)],
			["foudre", Vector3(-2.0, 5.0, -6.0)]]:
		await _decoller()
		var cible := _cible_volante(essai[1])
		await _attendre(0.1)
		_ciblage.choisir(cible)
		var avant: int = cible.personnage.obtenir_pv()
		var parti: bool = _combat.lancer(essai[0])
		# La cible file de côté.
		var vitesse := 1.0 if essai[0].begins_with("coup") else 7.0
		for i in 120:
			cible.global_position += Vector3(vitesse / 60.0, 0.0, 0.0)
			await physics_frame
		_verifier(parti and cible.personnage.obtenir_pv() < avant,
			"%s en vol sur une cible mobile, %.0f m d'écart en hauteur : PV %d -> %d" % [
			essai[0], essai[1].y, avant, cible.personnage.obtenir_pv()])
		var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
		var repris: bool = await _jusqu_a(func():
			return lecteur.current_animation.begins_with("vol/"), 3.0)
		_verifier(_joueur.get_node("Knight").rotation.x > 0.2 and repris,
			"%s : la pose de vol reprend (%.2f, « %s »)" % [essai[0],
			_joueur.get_node("Knight").rotation.x, lecteur.current_animation])


func _tester_dragon_au_decollage() -> void:
	await _charger()
	# Le dragon attend au-dessus du tremplin, à une trentaine de mètres.
	var dragon := _cible_volante(Vector3(0.0, HAUTEUR + 15.0, 140.0) - _joueur.global_position)
	await _sauter_du_tremplin()
	await _jusqu_a(func(): return _vol.en_vol_de_combat(), 3.0)
	_verifier(_ciblage.cible_actuelle() == dragon, "au décollage, le dragon est ciblé")
	_ciblage.choisir(null)
	_joueur.get_node("CameraPivot/PitchPivot").rotation.x = deg_to_rad(10.0)
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_TAB
		touche.pressed = appuye
		root.push_input(touche, true)
		await process_frame
	_verifier(_ciblage.cible_actuelle() == dragon, "Tab le reprend pendant le vol")


func _tester_ile() -> void:
	await _decoller()
	_bloc(Vector3(0.0, HAUTEUR, 170.0), Vector3(28.0, 1.0, 28.0))
	Input.action_press("descendre")
	await _jusqu_a(func(): return not _vol.actif(), 6.0)
	Input.action_release("descendre")
	await _attendre(0.3)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.y > HAUTEUR and _termines == 1,
		"on se pose sur une île, sans dégât (%d PV)" % _joueur.get_node("StatsVitales").pv_courants)


func _tester_eau() -> void:
	await _charger()
	var eau: MeshInstance3D = _scene.get_node("Terrain/Eau")
	var niveau := eau.mesh.get_aabb().position.y
	var lac := Vector3.ZERO
	var fond := niveau
	var espace := _scene.get_world_3d().direct_space_state
	for sommet in eau.mesh.get_faces():
		var rayon := PhysicsRayQueryParameters3D.create(sommet + Vector3.UP * 0.1,
			sommet + Vector3.DOWN * 30.0, 1)
		var touche := espace.intersect_ray(rayon)
		if not touche.is_empty() and touche.position.y < fond:
			fond = touche.position.y
			lac = sommet
	_joueur.global_position = Vector3(lac.x, niveau + 1.0, lac.z)
	_vol.decoller({"vitesse_montee": 0.0}, true)
	await _jusqu_a(func(): return _vol.en_vol_de_combat(), 3.0)
	Input.action_press("descendre")
	await _jusqu_a(func(): return _vol.etat == _vol.Etat.RETOUR, 8.0)
	Input.action_release("descendre")
	_verifier(_termines == 1, "toucher l'eau finit le vol de combat")
	await _jusqu_a(func(): return not _vol.actif(), 40.0)
	await _attendre(0.3)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.y > niveau + 0.2,
		"et la descente ramène à terre (%.2f)" % _joueur.global_position.y)


func _tester_mort_et_changement_de_carte() -> void:
	await _decoller()
	_combat.recevoir_degats(100000)
	await _attendre(0.5)
	_verifier(not _vol.actif() and _termines == 1 and not _vol._compte.visible
		and _vol.temps_restant() == 0.0, "mort en vol : tout s'arrête")

	await _decoller()
	await _charger()
	_verifier(not _vol.actif() and _scene.get_node("Hud/Racine/BarreSorts").modulate.a == 1.0
		and _joueur.get_node("CameraPivot").pitch_max_deg == 20.0,
		"carte rechargée en plein vol : nouvelle carte au repos")


func _tester_tremplin_ordinaire() -> void:
	await _charger()
	await _sauter_du_tremplin(load("res://scenes/tremplin.tscn").instantiate())
	await _jusqu_a(func(): return _vol.etat == _vol.Etat.PLANE, 3.0)
	_verifier(_vol.etat == _vol.Etat.PLANE and _commences == 0, "tremplin ordinaire : vol plané seul")

	await _charger()
	var court := TREMPLIN.instantiate()
	court.reglages_propres = {"duree_combat": 3.0}
	await _sauter_du_tremplin(court)
	await _jusqu_a(func(): return _vol.en_vol_de_combat(), 3.0)
	await _attendre(3.2)
	_verifier(_termines == 1, "réglage propre à un tremplin : 3 secondes")


## La descente pilotée, depuis le haut du vol : quatre directions opposées, puis
## au-dessus du lac et au-dessus des îles.
func _tester_descente() -> void:
	var lac := Vector3(100.0, 0.0, -105.0)
	var arrivees: Array[Vector3] = []
	for touche in ["avancer", "reculer", "pas_gauche", "pas_droite"]:
		var depart := Vector3(30.0, 58.0, -30.0)
		var pos := await _descendre_depuis(depart, touche, "vers « %s »" % touche)
		arrivees.append(pos)
		var loin := Vector2(pos.x - depart.x, pos.z - depart.z).length()
		_verifier(loin > 30.0, "« %s » : %.1f m choisis par le joueur" % [touche, loin])
	for paire in [[0, 1], [2, 3]]:
		var ecart: float = arrivees[paire[0]].distance_to(arrivees[paire[1]])
		_verifier(ecart > 60.0, "deux directions opposées : arrivées à %.1f m l'une de l'autre" % ecart)
	await _descendre_depuis(lac + Vector3.UP * 58.0, "", "au-dessus du lac, sans toucher")
	await _descendre_depuis(lac + Vector3.UP * 4.0, "", "au ras du lac")
	# Sur la carte d'essai, les îles sont enterrées jusqu'à leur apparition : on
	# les pose à leur place pour descendre dessus.
	for i in [0, 3]:
		await _descendre_depuis(Vector3.ZERO, "", "au-dessus de l'île %d" % i, null, 0.0, i)


## Avec un point de chute : sans toucher, on revient près du « boss » ; une
## touche tenue l'emporte ; relâchée, le retour reprend.
func _tester_retour_vers_le_boss() -> void:
	var boss := Vector3(30.0, 0.0, -20.0)
	var depart := Vector3(30.0, 58.0, 40.0)
	for essai in [["", 0.0, "sans toucher"], ["avancer", 0.0, "« avancer » tenu"],
			["reculer", 0.0, "« reculer » tenu"], ["avancer", 2.0, "lâché après 2 s"]]:
		var pos := await _descendre_depuis(depart, essai[0], essai[2], boss, essai[1])
		var loin := Vector2(pos.x - boss.x, pos.z - boss.z).length()
		if essai[0] == "" or essai[1] > 0.0:
			_verifier(loin > 9.0 and loin < 22.0, "%s : revenu à %.1f m du boss" % [essai[2], loin])
		else:
			_verifier(loin > 22.0, "%s : le joueur décide, à %.1f m du boss" % [essai[2], loin])


# [param boss] : point de chute, ou null. [param lacher] : secondes après
# lesquelles la touche est relâchée (0 : tenue jusqu'au sol).
func _descendre_depuis(depart: Vector3, touche: String, quoi: String, boss = null,
		lacher := 0.0, ile := -1) -> Vector3:
	await _charger()
	if ile >= 0:
		for presente in get_nodes_in_group("iles_volantes"):
			presente.remove_from_group("iles_volantes")
			presente.queue_free()
		var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
		_scene.add_child(iles)
		await _attendre(1.0)
		depart = iles.to_global(iles.centre(ile)) + Vector3.UP * 30.0
	if boss != null:
		var rayon := PhysicsRayQueryParameters3D.create(boss + Vector3.UP * 60.0,
			boss + Vector3.DOWN * 30.0, 1)
		_vol.definir_point_de_chute(_scene.get_world_3d().direct_space_state.intersect_ray(rayon).position)
	var poses: Array = []
	_joueur.global_position = depart
	_vol.decoller({"vitesse_montee": 0.0, "hauteur_saut": 0.1, "duree_combat": 0.1}, true)
	_vol.atterrissage.connect(func(p: Vector3): poses.append(p))
	await _jusqu_a(func(): return _vol.etat == _vol.Etat.RETOUR, 3.0)
	if touche != "":
		Input.action_press(touche)
	var saut := 0.0
	var mouille := false
	var avant := _joueur.global_position
	var images := 0
	while _vol.actif() and images < 3600:
		await physics_frame
		saut = maxf(saut, _joueur.global_position.distance_to(avant))
		avant = _joueur.global_position
		mouille = mouille or _vol._dans_l_eau() and images > 60
		images += 1
		if lacher > 0.0 and images == roundi(lacher * 60.0):
			Input.action_release(touche)
	if touche != "":
		Input.action_release(touche)
	await _attendre(0.5)
	var pos := _joueur.global_position
	var sous: Dictionary = _vol._surface_sous(pos)
	_verifier(not _vol.actif() and _joueur.is_on_floor() and sous["terre"] and not mouille,
		"%s : posé à terre en %s après %.1f s" % [quoi, pos, images / 60.0])
	_verifier(poses.size() == 1, "%s : atterrissage émis une fois (%d)" % [quoi, poses.size()])
	_verifier(saut < 0.6, "%s : aucun saut de position (%.2f m par image au plus)" % [quoi, saut])
	return pos


func _jusqu_a(condition: Callable, duree: float) -> bool:
	for i in roundi(duree * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _attendre_images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await physics_frame


func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
