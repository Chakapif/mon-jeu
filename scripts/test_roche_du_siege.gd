extends "res://scripts/test_grand_siege.gd"
## =============================================================================
## test_roche_du_siege.gd — La cour haute : on n'entre pas dans la falaise, et on en sort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_roche_du_siege.gd
## Entre le mur à créneaux et la falaise, le héros entrait dans la roche à pied et n'en ressortait
## presque jamais. « bouchons » de forteresse.json ferme ce passage d'un seul côté. Le vrai héros, les
## vraies touches. Sa partie n'est pas écrite. Code 1 si échec.

const PASSAGE := Vector3(34.4, 7.0, 51.5)
const ENTRE_A := 50.6  # au-delà de ce z, entre ces deux roches, il est dedans


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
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
			_verifier(_heros.global_position.z < ENTRE_A, "de %s, %s : il reste dans la cour (%s)" % [
				de, "en sautant" if saute else "en courant", _heros.global_position.snappedf(0.1)])
	await _pousser(Vector3(34.3, 7.6, 53.0), Vector3(34.2, 7.0, 47.0), 3.0, false)
	_verifier(_heros.global_position.z < 49.0, "déjà dans la roche, il en sort (%s)" % _heros.global_position.snappedf(0.1))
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
