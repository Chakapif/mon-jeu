extends "res://scripts/test_grand_siege.gd"
## =============================================================================
## test_roche_du_siege.gd — La cour haute : on n'entre pas dans la falaise, et on en sort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_roche_du_siege.gd
## Entre le mur à créneaux et la falaise, le héros entrait dans la roche à pied et n'en ressortait
## presque jamais. « creux » de forteresse.json ferme ce passage, et ramène dans la cour ce qui s'y
## trouve quand même. Le vrai héros, les vraies touches. Sa partie n'est pas écrite. Code 1 si échec.

const PASSAGE := Vector3(34.4, 7.0, 51.5)
const ENTRE_A := 50.6  # au-delà de ce z, au niveau de la cour, entre ces deux roches, il est dedans
const POINTE := Vector3(34.3, 9.95, 51.5)  # en sautant contre la falaise, on peut monter là
const MILIEU := Vector3(0.0, 7.0, 60.0)
const DEDANS := [Vector3(34, 7.6, 56), Vector3(36, 7.4, 53), Vector3(34.8, 7.1, 51.2), Vector3(33.0, 7.9, 64.8), Vector3(36, 7.4, 69), Vector3(40, 30, 66)]


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		if "dans la roche" in l:
			_lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	await _ouvrir(7)
	_nuit.set_process(false)
	_nuit.set_physics_process(false)
	_heros.set_physics_process(true)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	await _images(30)
	for de: Vector3 in [Vector3(34.3, 7.3, 48.4), Vector3(32.0, 7.3, 48.4), Vector3(30.0, 7.3, 49.0)]:
		for saute in [false, true]:
			await _pousser(de, PASSAGE, 3.0, saute)
			_verifier(_heros.global_position.z < ENTRE_A or _heros.global_position.y > 9.0, "de %s, %s : il n'entre pas dans la roche (%s)" % [
				de, "en sautant" if saute else "en courant", _heros.global_position.snappedf(0.1)])
	# Tout le long de la falaise, collé contre elle : jamais pris pour quelqu'un qui est dedans.
	for z in range(50, 76, 2):
		await _pousser(Vector3(27.0, 7.3, z), Vector3(40.0, 7.0, z), 2.0, z % 4 == 0)
	_verifier(_lignes.is_empty(), "contre la falaise, dans la cour, personne n'est ramené %s" % [_lignes])
	# Perché sur la pointe, il marche au hasard puis vers la cour : il y revient, tout seul ou ramené.
	for i in 8:
		await _pousser(POINTE, POINTE + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8) * 30.0, 1.0, true)
		await _pousser(_heros.global_position, MILIEU, 2.5, true)
		var la := _heros.global_position
		_verifier(la.y < 9.0 and la.x < 30.0, "de la pointe, après %d° : revenu dans la cour (%s)" % [i * 45, la.snappedf(0.1)])
	for ou: Vector3 in DEDANS:
		_lignes.clear()
		_heros.global_position = ou
		_heros.velocity = Vector3.ZERO
		await _images(360)
		var ici := _heros.global_position
		_verifier(ici.z < 49.6 and ici.x < 34.0 and absf(ici.y - 7.0) < 0.3 and _lignes.size() == 1,
			"posé dans la roche, en %s : ramené une fois dans la cour (%s)" % [ou, ici.snappedf(0.1)])
	await _pousser(_heros.global_position, Vector3(-1.5, 7.0, 54.0), 2.0, false)
	_verifier(_heros.global_position.x < 25.0, "et il repart en courant (%s)" % _heros.global_position.snappedf(0.1))
	print("ROCHE DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Posé en [param de], il court vers [param but] pendant [param duree] secondes.
func _pousser(de: Vector3, but: Vector3, duree: float, saute: bool) -> void:
	_heros.global_position = de
	_heros.velocity = Vector3.ZERO
	await _images(15)
	Input.action_press("avancer")
	for i in int(duree * 60):
		var vers := but - _heros.global_position
		_heros.cap = atan2(vers.x, vers.z)
		_heros.camera_rig.rotation.y = _heros.cap + PI
		if saute and i % 45 == 10:
			Input.action_press("sauter")
		elif i % 45 == 13:
			Input.action_release("sauter")
		await physics_frame
	Input.action_release("avancer")
	Input.action_release("sauter")
