extends SceneTree
## =============================================================================
## test_geste_courant.gd — Le geste « conduire dans les courants »
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_geste_courant.gd

const SCENE := "res://scenes/essais/gestes/courant.tscn"
const JOUEUR := "res://scenes/player.tscn"
const DEPART := Vector3(12.0, 1.0, -7.0)

var _monde: Node3D
var _joueur: CharacterBody3D
var _geste: Node3D
var _echecs := 0
var _fini := []
var _notes := []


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
	await _porte_tout_seul()
	await _change_de_courant()
	await _deviation()
	await _oursins()
	await _nage()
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


## [param deviations] : laisser le geste choisir des courants à dévier.
func _ouvrir(deviations := false) -> void:
	_fermer()
	_geste = load(SCENE).instantiate()
	if not deviations:
		_geste.reglages["deviation"]["un_carrefour_sur"] = 1000000
	_monde.add_child(_geste)
	_fini = []
	_geste.fini.connect(func(reussi: bool) -> void: _fini.append(reussi))
	_notes = []
	_geste.note.connect(func(texte: String) -> void: _notes.append(texte))
	_geste.demarrer(_joueur)


func _fermer() -> void:
	for action in ["pas_gauche", "pas_droite", "avancer", "sauter", "descendre"]:
		Input.action_release(action)
	if is_instance_valid(_geste):
		_geste.arreter()
		_geste.free()


# Le rang de la branche qui va de [param de] à [param vers].
func _branche(de: int, vers: int) -> int:
	for i in _geste.reseau.branches.size():
		if _geste.reseau.branches[i].de == de and _geste.reseau.branches[i].vers == vers:
			return i
	return -1


func _porte_tout_seul() -> void:
	print("\n-- Le courant porte --")
	_ouvrir()
	_verifier(_geste.global_position.y > 500.0, "loin au-dessus de la carte")
	var prises := []
	_geste.conduite.courant_pris.connect(func(b: int) -> void: prises.append(b))
	await _images(60)
	_verifier(absf(_geste.conduite.elan.length() - 25.0) < 1.0,
		"25 m/s sans rien toucher (%.1f)" % _geste.conduite.elan.length())
	var perdu := 0
	var loin := 0.0
	var debut := Time.get_ticks_usec()
	var calcul := 0
	for i in 60 * 25:
		await physics_frame
		if _geste.conduite.branche < 0:
			perdu += 1
		else:
			var g: Vector3 = _geste.reseau.point(_geste.conduite.branche, _geste.conduite.distance)
			loin = maxf(loin, g.distance_to(_geste.reseau.to_local(_joueur.global_position)))
		if i % 60 == 0:
			var avant := Time.get_ticks_usec()
			_geste.reseau.plus_proche(_geste.reseau.to_local(_joueur.global_position), Vector3.RIGHT)
			calcul = maxi(calcul, Time.get_ticks_usec() - avant)
	print("  MESURE : %d carrefours en 25 s, un toutes les %.1f s ; %.1f m du centre au plus ; recherche du courant %d µs" % [
		prises.size(), 25.0 / prises.size(), loin, calcul])
	_verifier(perdu == 0, "on ne quitte jamais le courant sans le vouloir (%d images)" % perdu)
	_verifier(loin < 3.0, "on reste près du milieu")
	_verifier(prises.size() >= 9 and prises.size() <= 14, "un carrefour toutes les 2,5 s environ")
	_verifier(_geste.ejections == 0, "une bonne branche n'éjecte pas")
	for b in _geste.reseau.branches.size():
		if _geste.reseau.point(b, _geste.reseau.longueur(b)).length() > 70.0:
			_verifier(false, "la branche %d reste dans la boule" % b)
	print("  (%d ms réelles)" % ((Time.get_ticks_usec() - debut) / 1000))


func _change_de_courant() -> void:
	print("\n-- Changer de courant --")
	_ouvrir()
	var dehors := _branche(1, 2)
	var dedans := _branche(1, 7)
	_geste.conduite.placer(dehors, 14.0)
	Input.action_press("pas_droite")
	var t := await _jusqu_a(func() -> bool: return _geste.conduite.branche == dedans, 2.0)
	Input.action_release("pas_droite")
	_verifier(_geste.conduite.branche == dedans, "à droite : le courant du dedans (%.1f s)" % t)
	_geste.conduite.placer(dedans, 14.0)
	Input.action_press("pas_gauche")
	t = await _jusqu_a(func() -> bool: return _geste.conduite.branche == dehors, 2.0)
	Input.action_release("pas_gauche")
	_verifier(_geste.conduite.branche == dehors, "à gauche : retour au courant du dehors (%.1f s)" % t)
	# Au carrefour : la touche tenue choisit la branche.
	for cas in [["pas_droite", 7], ["pas_gauche", 2]]:
		_geste.conduite.placer(_branche(0, 1), _geste.reseau.longueur(_branche(0, 1)) - 12.0)
		Input.action_press(cas[0])
		await _images(24)
		Input.action_release(cas[0])
		await _images(66)
		var ici: int = _geste.conduite.branche
		_verifier(ici >= 0 and _geste.reseau.branches[ici].vers == cas[1],
			"au carrefour, %s mène au carrefour %d (branche %d)" % [cas[0], cas[1], ici])


func _deviation() -> void:
	print("\n-- Courant dévié --")
	_ouvrir()
	var b := _branche(1, 2)
	_geste.reseau.annoncer(b)
	_verifier(_geste.reseau.branches[b].forme.visible, "une grosse forme se lève")
	var t := await _jusqu_a(func() -> bool: return _geste.reseau.branches[b].est_deviee, 5.0)
	_verifier(absf(t - 2.5) < 0.1, "annoncé 2,5 s avant (%.2f s)" % t)
	_geste.conduite.placer(b, 1.0)
	t = await _jusqu_a(func() -> bool: return _geste.ejections == 1, 6.0)
	_verifier(_geste.ejections == 1, "y rester éjecte de la boule (%.1f s)" % t)
	t = await _jusqu_a(func() -> bool: return _geste._chute < 0.0, 4.0)
	await _images(5)
	_verifier(_geste.conduite.branche == int(_geste.reglages["depart"]["branche"])
		and _geste.conduite.distance < 12.0, "et ramène au départ (%.1f s de chute)" % t)
	# En sortir à temps suffit.
	_geste.reseau.retablir(b)
	_geste.reseau.devier(b)
	_geste.conduite.placer(b, 4.0)
	Input.action_press("pas_droite")
	await _jusqu_a(func() -> bool: return _geste.conduite.branche != b, 3.0)
	Input.action_release("pas_droite")
	await _images(240)
	_verifier(_geste.ejections == 1, "le quitter à temps évite l'éjection")
	await _jusqu_a(func() -> bool: return not _geste.reseau.branches[b].est_deviee, 8.0)
	_verifier(not _geste.reseau.branches[b].est_deviee, "il se rétablit ensuite")
	# Le geste en dévie lui-même, un carrefour sur deux.
	_ouvrir(true)
	var deviees := []
	_geste.reseau.branche_deviee.connect(func(i: int) -> void: deviees.append(i))
	await _images(60 * 30)
	_verifier(deviees.size() >= 3, "le geste dévie des courants (%d en 30 s, joueur passif)" % deviees.size())


func _oursins() -> void:
	print("\n-- Oursins --")
	_ouvrir()
	var approche := _branche(5, 0)
	for rang in _geste.oursins.liste.size():
		_geste.oursins.poser(rang, _branche(6, 7), 5.0 + rang * 12.0)
	# Sans dash : ils se cognent, rien n'arrive.
	_geste.oursins.poser(0, approche, 34.0)
	_geste.conduite.placer(approche, 14.0)
	await _images(60 * 4)
	_verifier(_geste.reussis == 0, "le bousculer sans dash ne suffit pas")
	for rang in 3:
		_geste.oursins.poser(rang, approche, 34.0)
		_geste.conduite.placer(approche, 22.0)
		_joueur.get_node("CombatJoueur")._recharges.clear()
		_verifier(_joueur.get_node("CombatJoueur").lancer("dash"), "le dash part")
		await _jusqu_a(func() -> bool: return _geste.reussis == rang + 1, 4.0)
		_verifier(_geste.reussis == rang + 1, "oursin %d poussé au dash : dans l'anneau" % (rang + 1))
	await _jusqu_a(func() -> bool: return _fini.size() > 0, 5.0)
	_verifier(_fini == [true], "les trois : le geste est réussi")
	_verifier("oursin dans l'anneau (3)" in _notes and _geste.bilan().begins_with("oursins : 3 dans l'anneau, 3 poussés, 3 dashs"),
		"le journal en garde la trace : « %s »" % _geste.bilan())
	# Poussé de travers, il part dans l'autre branche.
	_ouvrir()
	_geste.oursins.poser(0, approche, 40.0)
	var t: Vector3 = _geste.reseau.tangente(approche, 40.0)
	_geste.oursins.pousser(0, t.rotated(Vector3.UP, deg_to_rad(-45.0)))
	await _images(60)
	_verifier(_geste.reseau.branches[_geste.oursins.liste[0].branche].sorte == "courant",
		"heurté de travers, il rate l'anneau")


func _nage() -> void:
	print("\n-- Hors des courants --")
	_ouvrir()
	_joueur.global_position = _geste.global_position + Vector3(38.0, -30.0, 0.0)
	_joueur.reset_physics_interpolation()
	Input.action_press("avancer")
	await _images(120)
	_verifier(_geste.conduite.branche == -1 and absf(_geste.conduite.elan.length() - 6.0) < 0.5,
		"on nage lentement (%.1f m/s)" % _geste.conduite.elan.length())
	Input.action_press("descendre")
	await _images(60 * 12)
	var loin: float = _joueur.global_position.distance_to(_geste.global_position)
	_verifier(loin < 75.5 and _geste.ejections == 0, "le bord de la boule retient le nageur (%.1f m)" % loin)
	Input.action_release("descendre")
	Input.action_release("avancer")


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
	stats.consommer_mana(5)
	sauvegarde.chemin = "user://test_geste_courant.json"
	sauvegarde.actif = true
	sauvegarde._corps = _joueur
	var lire := func() -> Array: return [_joueur.global_position, _joueur.velocity, _joueur.cap,
		rig.rotation, rig.get_node("PitchPivot").rotation, rig.vitesse_pivot_clavier, rig.vitesse_retour,
		rig.get_node("PitchPivot/SpringArm3D").spring_length, camera.fov, camera.environment,
		_joueur.is_physics_processing(), stats.invincible, sauvegarde.actif]
	var avant: Array = lire.call()
	var pv: int = stats.pv_courants
	var mana: int = stats.mana_courante
	_ouvrir(true)
	await _images(60 * 3)
	sauvegarde.demander_sauvegarde()
	_joueur.get_node("CombatJoueur").tuer(true)
	_verifier(stats.pv_courants >= pv, "on ne peut pas mourir pendant l'essai")
	await _images(60 * 2)
	_geste.arreter()
	var apres: Array = lire.call()
	_verifier(apres == avant, "position, vitesse, cap et caméra d'avant")
	if apres != avant:
		print("    avant : %s\n    après : %s" % [avant, apres])
	_verifier(stats.pv_courants >= pv and stats.mana_courante >= mana, "vie et mana d'avant")
	var ecrite: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sauvegarde.chemin))
	_verifier(ecrite["partie"]["position"]["y"] < 5.0,
		"la sauvegarde garde la place au sol (y = %.1f)" % ecrite["partie"]["position"]["y"])
	sauvegarde.actif = false
	sauvegarde._corps = null
	for fin in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(sauvegarde.chemin + fin):
			DirAccess.remove_absolute(sauvegarde.chemin + fin)
	_geste.arreter()
	_verifier(true, "arreter() deux fois : rien ne casse")
	_geste.free()
	await _images(30)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.distance_to(DEPART) < 3.0,
		"le joueur reprend pied et marche comme avant")
	_verifier(_monde.get_child_count() == 2, "rien ne reste de l'essai dans la scène")
