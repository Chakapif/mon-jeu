extends "res://outils/pilote_alpha.gd"
## essai_sortie_lieu.gd — Coincé sous la rampe du phare, /lieu en sort-il ? ESSAI CIBLÉ : héros posé, commandes
## tapées exprès (déclaré). Il dit aussi ce que la partie garde : étape de l'histoire, sac, niveau, mort gratuite.
##   … -- traversee=arbalete partie=… reprise=essai pos=-126.3,0.1,-168.6
const Commandes := preload("res://scripts/commandes_terminal.gd")


func _etat(quand: String) -> void:
	var der := root.find_child("Deroulement", true, false)
	if der == null:
		der = get_first_node_in_group("deroulement")
	var perso = root.get_node("Joueur").personnage
	print("SORTIE | %s | en %s | étape %s | niveau %s | vie %s | mort gratuite %s | carte %s" % [quand, _joueur.global_position.snappedf(0.1),
		der.cle_de_l_etape() if der != null and der.has_method("cle_de_l_etape") else "?", perso.obtenir_niveau(), perso.obtenir_pv(),
		get_first_node_in_group("mort_gratuite") != null, current_scene.name])


func _bouge() -> float:
	var ici := _joueur.global_position
	var loin := 0.0
	for k in 8:
		var sens := Vector3(sin(k * TAU / 8.0), 0.0, cos(k * TAU / 8.0))
		for i in 90:
			if _orienter(sens, true):
				break
			await physics_frame
		_lacher_les_pivots()
		_touche(KEY_W, true)
		await _attendre(1.0)
		_touche(KEY_W, false)
		loin = maxf(loin, _joueur.global_position.distance_to(ici))
	return loin


func _jouer_l_histoire() -> void:
	var pos := Vector3(-126.3, 0.1, -168.6)
	var ratees := 0
	for ordre in ["/lieu chateau", "/lieu base"]:
		_joueur.global_position = pos
		_joueur.velocity = Vector3.ZERO
		await _attendre(0.5)
		var coince := await _bouge()
		_etat("%s : coincé, au plus %.2f m en 8 directions" % [ordre, coince])
		print("SORTIE | %s répond : %s" % [ordre, Commandes.executer(ordre)])
		await _attendre(4.0)
		_etat("%s : 4 s après" % ordre)
		var libre := await _bouge()
		_etat("%s : au plus %.2f m en marchant" % [ordre, libre])
		if coince > 0.5 or libre < 2.0:
			ratees += 1
	print("SORTIE | %d essai(s) ratés sur 2" % ratees)
	quit(1 if ratees > 0 else 0)
