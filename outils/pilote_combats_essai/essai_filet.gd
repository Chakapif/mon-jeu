extends "res://outils/pilote_alpha.gd"
## essai_filet.gd — Pourquoi le filet (scripts/decoincer.gd) ne remet pas un héros coincé. ESSAI CIBLÉ, lecture seule.
##   … -- traversee=arbalete partie=… reprise=essai pos=-126.3,0.1,-168.6 vers=-121,0,-168
## Il entre à pied (posé à 4 m, déclaré), puis tient W 4 s dans quatre sens ; à chaque seconde, ce que
## le filet voit : demande, immobile, en combat, pris de tous côtés, et les seize petits pas un à un.


func _jouer_l_histoire() -> void:
	var pos := Vector3.ZERO
	var but := Vector3.ZERO
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("pos="):
			var v := mot.substr(4).split_floats(",")
			pos = Vector3(v[0], v[1], v[2])
		elif mot.begins_with("vers="):
			var v := mot.substr(5).split_floats(",")
			but = Vector3(v[0], v[1], v[2])
	var filet: Node = null
	for n: Node in _joueur.get_children():
		if n.has_method("_pris_de_tous_cotes"):
			filet = n
	print("FILET | présent : %s | réglages : %s" % [filet != null, JSON.stringify(filet.reglages) if filet != null else "-"])
	if filet == null:
		quit(1)
		return
	var dehors := (pos - but) * Vector3(1.0, 0.0, 1.0)
	_joueur.global_position = _au_sol(pos + dehors.normalized().rotated(Vector3.UP, -1.05) * 4.0) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _attendre(0.5)
	_touche(KEY_W, true)
	for f in 180:
		_orienter((pos if _joueur.global_position.distance_to(pos) > 1.0 else but) - _joueur.global_position, true)
		await physics_frame
	_touche(KEY_W, false)
	_lacher_les_pivots()
	print("FILET | entré en %s, à %.2f m de l'endroit" % [_joueur.global_position.snappedf(0.001), _joueur.global_position.distance_to(pos)])
	for k in 4:
		var sens := Vector3(sin(k * TAU / 4.0), 0.0, cos(k * TAU / 4.0))
		for i in 90:
			if _orienter(sens, true):
				break
			await physics_frame
		_lacher_les_pivots()
		_touche(KEY_W, true)
		for s in 4:
			await _attendre(1.0)
			var pas := ""
			for i in 16:
				pas += "1" if _joueur.test_move(_joueur.global_transform.translated(Vector3.UP * 0.02), Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 0.05) else "0"
			var pas_bas := ""
			for i in 16:
				pas_bas += "1" if _joueur.test_move(_joueur.global_transform, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 0.05) else "0"
			print("FILET | sens %d, %d s : en %s, déplacement demandé %s, immobile %.1f s, en combat %s, pris de tous côtés %s, petits pas (levé 2 cm) %s, (à plat) %s, haut libre 2 cm %s, vitesse %s" % [
				k, s + 1, _joueur.global_position.snappedf(0.001), str(_joueur.get("en_deplacement")), float(filet._immobile), filet._en_combat(), filet._pris_de_tous_cotes(), pas, pas_bas,
				not _joueur.test_move(_joueur.global_transform, Vector3.UP * 0.02), _joueur.velocity.snappedf(0.01)])
		_touche(KEY_W, false)
		await _attendre(0.2)
	quit(0)
