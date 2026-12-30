extends SceneTree
## =============================================================================
## test_geste_lave.gd — Le geste « fabriquer son chemin sur la lave »
## =============================================================================
##   godot --headless --path . -s res://scripts/test_geste_lave.gd
## Mesure aussi le temps d'une boucle courue au clavier, à 10 et à 12 m/s.

const SCENE := "res://scenes/essais/gestes/lave.tscn"
const JOUEUR := "res://scenes/player.tscn"
const Lac := preload("res://scripts/boss_final/feu/lac_de_lave.gd")
const DEPART := Vector3(12.0, 0.1, -7.0)
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "pivoter_gauche", "sauter"]

var _monde: Node3D
var _joueur: CharacterBody3D
var _geste: Node3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	_monde.add_child(sol)
	_joueur = load(JOUEUR).instantiate()
	_joueur.position = DEPART
	_monde.add_child(_joueur)
	await _images(30)
	_calcul_des_boucles()
	await _une_pierre()
	await _courir_tout_droit()
	await _saut()
	await _boucles_courues()
	await _trois_captures()
	await _rend_tout()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> float:
	var images := 0
	while not condition.call() and images < secondes * 60.0:
		await physics_frame
		images += 1
	return images / 60.0


func _ouvrir() -> void:
	_fermer()
	_geste = load(SCENE).instantiate()
	_monde.add_child(_geste)
	_geste.demarrer(_joueur)
	_geste.reglages["lueur"]["vitesse"] = 0.0
	_geste.lueur = Vector2(25.0, 0.0)


func _fermer() -> void:
	for action in TOUCHES:
		Input.action_release(action)
	if is_instance_valid(_geste):
		_geste.arreter()
		_geste.free()


# Pose le joueur sur la lave, sur une pierre neuve, tourné vers [param cap].
func _poser(ici: Vector2, cap := PI) -> void:
	_joueur.global_position = _geste.lac.to_global(Vector3(ici.x, 0.02, ici.y))
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = cap
	_joueur.get_node("CameraPivot").rotation.y = cap + PI
	_joueur.reset_physics_interpolation()
	_geste.lac.remettre(_joueur)


# Un cercle de [param rayon] m, arrêté à [param trou] m de son début.
func _cercle(rayon: float, trou: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var fin := TAU - 2.0 * asin(trou / 2.0 / rayon)
	var pas := ceili(fin * rayon / 0.4)
	for i in pas + 1:
		points.append(Vector2.from_angle(fin * i / pas) * rayon)
	return points


func _calcul_des_boucles() -> void:
	print("\n-- Reconnaître une boucle --")
	var r: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://scripts/bdd/data/gestes/lave.json"))["lac"]
	var ferme := func(points: PackedVector2Array) -> bool:
		return not Lac.chercher_boucle(points, r["tolerance_m"], r["tour_min_m"], r["aire_min_m2"]).is_empty()
	_verifier(ferme.call(_cercle(4.0, 0.0)), "un cercle fermé : oui")
	_verifier(ferme.call(_cercle(4.0, 1.45)), "un cercle fermé à 1,45 m près : oui")
	_verifier(not ferme.call(_cercle(4.0, 1.6)), "un cercle ouvert de 1,6 m : non")
	var droite := PackedVector2Array()
	for i in 60:
		droite.append(Vector2(i * 0.4, 0.0))
	_verifier(not ferme.call(droite), "un trait ouvert : non")
	var retour := droite.slice(0, 25)
	for i in range(24, -1, -1):
		retour.append(Vector2(i * 0.4, 0.5))
	_verifier(not ferme.call(retour.slice(0, 45)), "un aller-retour sur ses pas : non")


func _une_pierre() -> void:
	print("\n-- Une pierre --")
	_ouvrir()
	await _images(120)
	_verifier(_geste.chutes == 0 and _joueur.is_on_floor(), "sur la dalle du départ, on ne risque rien")
	_poser(Vector2(4.0, 6.0))
	var t := await _jusqu_a(func() -> bool: return _geste.chutes == 1, 5.0)
	_verifier(absf(t - 2.5) < 0.06, "une pierre tient 2,5 s et pas plus (%.2f s)" % t)
	_verifier(_geste.lac.pierres.is_empty(), "elle a fondu")
	await _images(30)
	_verifier(_joueur.global_position.y < 600.0 - 0.5, "le joueur s'enfonce")
	await _images(60)
	_verifier(_geste.lac.a_plat(_joueur).distance_to(Vector2(0.0, 21.0)) < 0.5
		and _joueur.is_on_floor(), "puis revient au départ, sur la dalle")


func _courir_tout_droit() -> void:
	print("\n-- Courir --")
	_ouvrir()
	_poser(Vector2(-6.0, 24.0))
	Input.action_press("avancer")
	var chutes: int = _geste.chutes
	var plus := 0
	for i in 60 * 4:
		await physics_frame
		plus = maxi(plus, _geste.lac.pierres.size())
	Input.action_release("avancer")
	print("  MESURE : %d pierres au plus en courant tout droit" % plus)
	_verifier(_geste.chutes == chutes, "en courant, la lave porte toujours")
	_verifier(_geste.lac.iles.is_empty(), "un trait ne fait pas d'île")


func _saut() -> void:
	print("\n-- Retomber d'un saut --")
	_ouvrir()
	_poser(Vector2(4.0, 6.0))
	await _images(5)
	Input.action_press("sauter")
	await _images(3)
	Input.action_release("sauter")
	await _jusqu_a(func() -> bool: return _joueur.is_on_floor(), 2.0)
	await _images(3)
	_verifier(is_equal_approx(_geste.lac.pierres[-1].rayon * 2.0, 3.0), "pierre de 3 m")


# De vraies boucles : « avancer » et « tourner » tenues, comme au clavier.
func _boucles_courues() -> void:
	print("\n-- Boucles courues au clavier --")
	for cas in [[10.0, 2.5], [12.0, 2.5], [10.0, 3.14], [12.0, 3.14]]:
		_ouvrir()
		var vitesse: float = _joueur.vitesse
		var rig := _joueur.get_node("CameraPivot")
		var pivot: float = rig.vitesse_pivot_clavier
		_joueur.vitesse = cas[0]
		rig.vitesse_pivot_clavier = cas[1]
		_poser(Vector2(6.0, 0.0))
		var trouvee := []
		_geste.lac.boucle_fermee.connect(func(_j: Node3D, p: PackedVector2Array) -> void: trouvee.append(p))
		Input.action_press("avancer")
		Input.action_press("pivoter_gauche")
		var t := await _jusqu_a(func() -> bool: return not trouvee.is_empty(), 6.0)
		Input.action_release("pivoter_gauche")
		Input.action_release("avancer")
		_joueur.vitesse = vitesse
		rig.vitesse_pivot_clavier = pivot
		_verifier(not trouvee.is_empty(), "à %d m/s, en tournant à %.2f rad/s : une île" % [cas[0], cas[1]])
		if trouvee.is_empty():
			continue
		var permis: float = _geste.lac.reglages["trace_s"]
		print("  MESURE : %.2f s pour fermer (marge %.2f s sur %.1f s), %.0f m courus, île de %.0f m²" % [
			t, permis - t, permis, t * cas[0], Lac.aire(trouvee[0])])
		_verifier(permis - t > 0.4, "avec au moins 0,4 s de marge")
		_verifier(absf(_geste.lac.marge_s - (permis - t)) < 0.3, "le journal dit la même marge (%.2f s)" % _geste.lac.marge_s)
	await _boucle_abandonnee()
	# Un carré, avec les pas de côté : sans tourner du tout.
	_ouvrir()
	_poser(Vector2(6.0, 4.0))
	for touche in ["avancer", "pas_gauche", "reculer", "pas_droite"]:
		Input.action_press(touche)
		await _images(33 if touche != "reculer" else 50)
		Input.action_release(touche)
	_verifier(_geste.lac.iles.size() == 1, "un carré, avec les pas de côté : une île")
	if _geste.lac.iles.is_empty():
		return
	var ile = _geste.lac.iles[0]
	_verifier(Geometry2D.is_point_in_polygon(_geste.lac.a_plat(_joueur), ile.polygone),
		"celui qui ferme la boucle est sur l'île")
	var reste := await _jusqu_a(func() -> bool: return _geste.lac.iles.is_empty(), 12.0)
	_verifier(absf(_geste.lac.temps - ile.nee - 8.0) < 0.1 and reste > 6.0,
		"l'île tient 8 s (%.1f s)" % (_geste.lac.temps - ile.nee))
	_verifier(_geste.chutes == 0, "et laisse une pierre neuve à celui qui y dormait")
	await _jusqu_a(func() -> bool: return _geste.chutes == 1, 4.0)
	_verifier(_geste.chutes == 1, "qui fond à son tour")


# Trois quarts de tour, puis tout droit : le journal compte une boucle ratée.
func _boucle_abandonnee() -> void:
	_ouvrir()
	var notes := []
	_geste.note.connect(func(texte: String) -> void: notes.append(texte))
	_poser(Vector2(6.0, 0.0))
	Input.action_press("avancer")
	Input.action_press("pivoter_gauche")
	await _jusqu_a(func() -> bool: return _geste._tour_vu > 230.0, 4.0)
	Input.action_release("pivoter_gauche")
	await _images(110)
	Input.action_release("avancer")
	_verifier(notes.size() == 1 and notes[0].begins_with("boucle pas refermée"),
		"un tour abandonné : « %s »" % ", ".join(notes))


func _trois_captures() -> void:
	print("\n-- Enfermer la lueur --")
	_ouvrir()
	var fin := []
	_geste.fini.connect(func(reussi: bool) -> void: fin.append(reussi))
	var notes := []
	_geste.note.connect(func(texte: String) -> void: notes.append(texte))
	_geste.lueur = Vector2(-15.0, 15.0)
	_geste.lac.fermer(_joueur, _cercle(4.0, 0.0))
	_verifier(_geste.captures == 0, "une boucle à côté ne prend rien")
	for n in 3:
		_geste.lueur = Vector2(1.0, -2.0)
		var boucle := _cercle(4.0, 1.0)
		if n == 1:  # courue dans l'autre sens
			boucle.reverse()
		_geste.lac.fermer(_joueur, boucle)
		_verifier(_geste.captures == n + 1, "lueur enfermée : %d" % (n + 1))
		if n < 2:
			await _jusqu_a(func() -> bool: return _geste.lueur_visible, 4.0)
			_verifier(_geste.lueur.distance_to(_geste.lac.a_plat(_joueur)) >= 11.0, "elle revient, plus loin")
	await _jusqu_a(func() -> bool: return not fin.is_empty(), 5.0)
	_verifier(fin == [true], "trois fois : le geste est réussi")
	_verifier(notes.size() == 4 and _geste.bilan().begins_with("lueur enfermée 3 fois sur 3 ; boucles : 4 fermées, 0 pas"),
		"le journal en garde la trace : « %s »" % _geste.bilan())
	# La lueur se promène vraiment, sans sortir du lac.
	_ouvrir()
	_geste.reglages["lueur"]["vitesse"] = 1.6
	_geste.lueur = Vector2.ZERO
	var loin := 0.0
	for i in 60 * 10:
		await physics_frame
		loin = maxf(loin, _geste.lueur.length())
	_verifier(loin > 1.0 and loin < 23.0, "elle se déplace dans le lac (%.1f m du centre)" % loin)


func _rend_tout() -> void:
	print("\n-- Tout est rendu --")
	_fermer()
	_joueur.global_position = DEPART
	_joueur.velocity = Vector3.ZERO
	await _images(60)
	var rig := _joueur.get_node("CameraPivot")
	var camera: Camera3D = rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	var stats := _joueur.get_node("StatsVitales")
	var sauvegarde := root.get_node("Sauvegarde")
	_joueur.velocity = Vector3(3.0, 0.0, 2.0)
	_joueur.cap = 0.7
	rig.rotation.y = 1.1
	stats.blesser(7)
	sauvegarde.chemin = "user://test_geste_lave.json"
	sauvegarde.actif = true
	sauvegarde._corps = _joueur
	var lire := func() -> Array: return [_joueur.global_position, _joueur.velocity, _joueur.cap,
		rig.rotation, rig.get_node("PitchPivot").rotation, rig.zoom_max,
		rig.get_node("PitchPivot/SpringArm3D").spring_length, camera.fov, camera.environment,
		_joueur.is_physics_processing(), stats.invincible, sauvegarde.actif,
		_joueur.get_collision_exceptions().size()]
	var avant: Array = lire.call()
	var pv: int = stats.pv_courants
	_ouvrir()
	_poser(Vector2(4.0, 6.0))
	sauvegarde.demander_sauvegarde()
	_joueur.get_node("CombatJoueur").tuer(true)
	_verifier(stats.pv_courants >= pv, "on ne peut pas mourir pendant l'essai")
	await _jusqu_a(func() -> bool: return _geste.chutes == 1, 4.0)
	await _images(10)  # arrêté en pleine chute
	_geste.arreter()
	var apres: Array = lire.call()
	_verifier(apres == avant, "position, vitesse, cap et caméra d'avant")
	if apres != avant:
		print("    avant : %s\n    après : %s" % [avant, apres])
	_verifier(stats.pv_courants >= pv, "vie d'avant")
	var ecrite: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sauvegarde.chemin))
	_verifier(ecrite["partie"]["position"]["y"] < 5.0,
		"la sauvegarde garde la place au sol (y = %.1f)" % ecrite["partie"]["position"]["y"])
	sauvegarde.actif = false
	sauvegarde._corps = null
	for fin in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(sauvegarde.chemin + fin):
			DirAccess.remove_absolute(sauvegarde.chemin + fin)
	_geste.arreter()
	_geste.free()
	await _images(30)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.distance_to(DEPART) < 3.0,
		"le joueur reprend pied et marche comme avant")
	for i in 20:  # la poussière et les braises du dernier choc finissent de s'effacer
		if _monde.get_child_count() == 2:
			break
		await _images(30)
	_verifier(_monde.get_child_count() == 2, "rien ne reste de l'essai dans la scène : %s" % [_monde.get_children()])
