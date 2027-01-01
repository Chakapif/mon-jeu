extends "res://scripts/test_horloge_du_monde.gd"
# Essai seulement, jamais fusionné : la flèche du dernier ennemi, vu et hors de l'écran.

func _lancer() -> void:
	RenderingServer.render_loop_enabled = false
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	await _rouvrir()
	_joueur.histoire.noter("fait:01_trois_tas_d_os")
	_placer(Vector3(64.0, 0.3, 16.0))
	_vagues.lancer(1)
	await _secondes(5.0)
	_vagues.retenir_fin(&"essai")
	for e: Node3D in _vagues.ennemis_vivants():
		e.subir_degats(100000000)
	var geant: Node3D = _vagues._placer("infernal", Vector3(68.0, 0.05, 6.9), false)
	await _secondes(4.0)
	geant.process_mode = Node.PROCESS_MODE_DISABLED
	await _secondes(32.0)
	for cas: Array in [["derriere_la_tour", geant.global_position - _corps.global_position], ["dos_tourne", _corps.global_position - geant.global_position]]:
		var vers: Vector3 = cas[1]
		_corps.tourner(angle_difference(_corps.cap, atan2(vers.x, vers.z)))
		if cas[0] == "dos_tourne":
			_placer(Vector3(81.0, 0.3, -8.0))  # la caméra regarde vers le nord : il est derrière elle
		await _secondes(1.5)
		RenderingServer.render_loop_enabled = true
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://%s.jpg" % cas[0], 0.9)
		RenderingServer.render_loop_enabled = false
		print(cas[0], " ", _vagues._fleches.reperes())
	quit(0)
