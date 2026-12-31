extends "res://outils/pilote_alpha.gd"
## essai_retour.gd — Les dragons arrivent, il est loin au nord : rentre-t-il dans la cour par où il est
## venu, sans grimper ni tomber ? Un aller et retour, à pied, touches seulement ; seul l'ordre de
## rentrer vient de l'essai. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | retour à la cour | NE PROUVE PAS UNE QUÊTE")
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	var verts := 0
	for ou: Vector3 in [Vector3(-67.0, 1.0, -345.0)]:
		var marque := Node3D.new()
		_scene.add_child(marque)
		marque.global_position = _au_sol(ou)
		await _aller_vers(marque, 6.0, 200.0)
		var loin := _joueur.global_position
		var a_l_aller := _distance(marque)
		var sure := Node3D.new()
		_scene.add_child(sure)
		sure.global_position = _place_sure()
		var depuis := _temps
		var suivi := {"haut": -INF, "vie": 1.0, "fini": false}
		var regarder := func() -> void:
			while not suivi["fini"] and _heros_la():
				suivi["haut"] = maxf(suivi["haut"], _joueur.global_position.y)
				suivi["vie"] = minf(suivi["vie"], _part_de_vie())
				await physics_frame
		regarder.call()
		_miettes.clear()  # comme une partie rouverte au nord : la porte de guerre seule peut le ramener
		_retour.clear()
		_abri_dragons = true  # sinon il attendrait dedans que les dragons repartent (046153)
		await _rentrer_a_la_cour(sure)
		_abri_dragons = false
		suivi["fini"] = true
		var vert: bool = loin.z < -230.0 and _heros_la() and _en_zone_sure(_joueur.global_position) and suivi["haut"] < 15.0
		verts += int(vert)
		print("RETOUR | %s | arrivé à %.0f m de %s ; de %s à %s en %d s, au plus haut %.0f m, vie au plus bas %d %%" % ["VERT" if vert else "ROUGE",
			a_l_aller, _arrondi(ou), _arrondi(loin), _arrondi(_joueur.global_position), roundi(_temps - depuis), suivi["haut"], roundi(suivi["vie"] * 100)])
		marque.queue_free()
		sure.queue_free()
		if not _heros_la():
			break
	quit(0 if verts == 1 else 1)
