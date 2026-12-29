extends "res://scripts/test_boss_final_sorcier.gd"
## =============================================================================
## test_boss_final_morceaux.gd — Le sol en morceaux et les îlots, dans le combat du Sorcier
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_morceaux.gd
## La dalle seule : test_dalle_en_morceaux.gd.

const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const ILOT := Vector3(-9.0, 0.0, 7.0)

var _traces: Array = []


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	root.get_node("Sauvegarde").actif = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(_traces.append)
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_personnage = root.get_node("Joueur").personnage
	for nom: String in ["une_attaque", "un_ilot", "lui_sur_un_ilot", "son_saut_sur_un_ilot", "la_bascule_avec_un_ilot", "le_regard_en_morceaux", "le_temps_des_calculs"]:
		await call("_tester_" + nom)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_une_attaque() -> void:
	print("\n-- Une attaque : les morceaux annoncés tombent --")
	for attaque: String in ["lances", "rayon", "implosion"]:
		await _dresser(1)
		var bas: Node3D = _sorcier.terrain.bas
		_sorcier._annoncer(attaque)
		await _images(2)
		var plan: Object = _sorcier.magies[_sorcier._magie_de[attaque]].plan_annonce()
		var annonces := Array(plan.numeros)
		_verifier(bas is DalleEnMorceaux and annonces.size() > 20 and bas._allumes.keys() == annonces, "%s : %d morceaux s'allument" % [attaque, annonces.size()])
		await _secondes(1.2)
		_verifier(plan.numeros == PackedInt32Array(annonces) and annonces.all(bas.est_debout), "ils ne changent plus, et tiennent encore")
		_poser(Vector3(-13.0, 0.0, -13.0))
		await _secondes(1.6)
		var tombes := range(bas.combien()).filter(func(i: int) -> bool: return not bas.est_debout(i))
		_verifier(tombes == annonces.filter(func(i: int) -> bool: return not bas._sous_une_arche.has(i)), "au coup, ceux-là tombent, et aucun autre (%d)" % tombes.size())
		_verifier(bas._allumes.is_empty(), "plus rien ne reste allumé")


# Quatre bandes tombent autour d'un carré de 8 m.
func _detacher(dalle: Node3D, centre := ILOT, cote := 8.0) -> Node3D:
	var zones := []
	for i in 4:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * PI / 2.0)
		zones.append(Dalle.rectangle(centre + sens * (cote / 2.0 + 1.0), sens, cote + 4.0, 2.0))
	_sorcier.terrain.effacer(dalle, zones)
	return dalle.repere_de(dalle.morceau_sous(centre))


func _tester_un_ilot() -> void:
	print("\n-- Un îlot sous le héros --")
	await _dresser(1)
	var terrain: Node3D = _sorcier.terrain
	_sorcier.global_position = HAUT + Vector3(12.0, 0.0, -12.0)
	_traces.clear()
	var ilot := _detacher(terrain.bas)
	_verifier(ilot != terrain.bas and _traces.any(func(ligne: String) -> bool: return "se détache" in ligne), "il se détache, et le journal le dit : %s" % [_traces.filter(func(ligne: String) -> bool: return "se détache" in ligne)])
	_poser(ILOT)
	await _secondes(1.0)
	var sur_lui := ilot.to_local(_joueur.global_position)
	var glisse := 0.0
	var en_l_air := 0
	var bas := INF
	for i in 600:
		await physics_frame
		glisse = maxf(glisse, (ilot.to_local(_joueur.global_position) - sur_lui).length())
		en_l_air += int(not _joueur.is_on_floor())
		bas = minf(bas, _joueur.global_position.y - HAUT.y)
	_verifier(glisse < 0.08 and en_l_air == 0, "il le porte sans qu'il glisse (%.3f m en 10 s, %d images en l'air)" % [glisse, en_l_air])
	_verifier(ilot._enfonce > 0.05 and bas < -0.05, "il s'enfonce sous son poids : %.2f m, au plus bas %.2f m" % [ilot._enfonce, bas])
	_verifier(terrain.porte(_joueur.global_position) and absf(_joueur.global_position.y - terrain.hauteur_du_sol(_joueur.global_position)) < 0.08, "le combat connaît la hauteur de son sol")
	_verifier(_erreurs.is_empty() and terrain.parts()[0] < 1.0, "et ne le croit pas tombé")
	# Une attaque sur l'îlot : ses morceaux, là où ils sont en ce moment.
	var plan: Object = terrain.prevoir(_sorcier.magies["vide"].zones("implosion", _joueur.global_position))
	_verifier(plan.touche(_joueur.global_position), "une attaque sur l'îlot vise les bons morceaux (%d)" % plan.numeros.size())
	_poser(Vector3(8.0, 0.0, 8.0))
	await _secondes(4.0)
	_verifier(absf(ilot._enfonce) < 0.02 and terrain.bas.ilots.size() == 1, "il remonte quand on le quitte (%.3f m)" % ilot._enfonce)


func _tester_lui_sur_un_ilot() -> void:
	print("\n-- Le Sorcier sur un îlot --")
	await _dresser(2)
	var terrain: Node3D = _sorcier.terrain
	var ilot := _detacher(terrain.bas, ILOT, 10.0)
	_poser(Vector3(8.0, 0.0, 8.0))
	_sorcier.global_position = HAUT + ILOT
	_sorcier._avant_saut = JAMAIS  # il sauterait vers le héros : c'est l'essai suivant
	await _secondes(1.0)
	var sur_lui := ilot.to_local(_sorcier.global_position)
	var pire := 0.0
	var glisse := 0.0
	var bas := INF
	for i in 400:
		await physics_frame
		pire = maxf(pire, absf(_sorcier.global_position.y - terrain.hauteur_du_sol(_sorcier.global_position)))
		glisse = maxf(glisse, (ilot.to_local(_sorcier.global_position) - sur_lui).length())
		bas = minf(bas, _sorcier.global_position.y - HAUT.y)
	_verifier(pire < 0.05 and glisse < 0.15, "ses pieds restent sur l'îlot (%.3f m d'écart, %.3f m de glissade)" % [pire, glisse])
	_verifier(bas < -0.1, "il l'enfonce plus que le héros (%.2f m)" % bas)
	_verifier(terrain.tient(_sorcier.global_position, _sorcier.rayon_corps) and _sorcier.global_position.distance_to(HAUT + ILOT) < 3.0, "et il y reste")


func _tester_son_saut_sur_un_ilot() -> void:
	print("\n-- Il saute sur l'îlot du héros --")
	await _dresser(1)
	var terrain: Node3D = _sorcier.terrain
	_sorcier.global_position = HAUT + Vector3(10.0, 0.0, -8.0)
	var ilot := _detacher(terrain.bas, ILOT, 10.0)
	_verifier(terrain.cases_sures(terrain.bas).values().has(1) and terrain._ilot_de(terrain._la_plus_proche(terrain.cases_sures(terrain.bas), HAUT + ILOT)).size() < 80,
		"à pied, on ne quitte pas l'îlot")
	_poser(ILOT + Vector3(-3.0, 0.0, 3.0))
	_sorcier._attente = 1000.0
	_sorcier._avant_bascule = 1000.0
	_sorcier._avant_grand = 1000.0
	var pesait := false
	var vole := false
	for i in 900:
		await physics_frame
		if _sorcier.en_saut():
			vole = true
			pesait = pesait or ilot.porte_deja(_sorcier)
		elif vole and not _sorcier.saut.en_cours():
			break
	_verifier(vole and terrain.porteur(_sorcier.global_position) == ilot, "il arrive dessus")
	_verifier(not pesait, "en l'air, il ne pèse pas sur l'îlot")
	await _images(20)
	_verifier(ilot.porte_deja(_sorcier) and ilot._enfonce > 0.1, "posé, il l'enfonce (%.2f m)" % ilot._enfonce)


func _tester_la_bascule_avec_un_ilot() -> void:
	print("\n-- La bascule, avec un îlot sur chaque dalle --")
	await _dresser(1)
	var terrain: Node3D = _sorcier.terrain
	_detacher(terrain.bas)
	_detacher(terrain.haut, Vector3(9.0, 0.0, 7.0))
	_poser(Vector3(0.0, 0.0, 9.0))
	await _secondes(2.0)
	for fois in 2:
		_sorcier._avant_bascule = 0.05
		while terrain.fois == fois:
			await _images(1)
		_sorcier._attente = JAMAIS  # sur la nouvelle dalle il attaque aussitôt : ici, on n'essaie que la bascule
		await _secondes(3.5)
		_verifier(terrain.bas.ilots.size() == 1 and _joueur.is_on_floor() and _sorcier.moment == _sorcier.Moment.COMBAT, "bascule %d : tout le monde est posé, l'îlot est là (%d îlot, au sol %s, moment %d)" % [
			fois + 1, terrain.bas.ilots.size(), _joueur.is_on_floor(), _sorcier.moment])
		var ilot: Node3D = terrain.bas.ilots.values()[0]
		var milieu: Vector3 = ilot.global_transform * ilot._centre
		_verifier(absf(milieu.y - HAUT.y) < 0.5 and terrain.porte(milieu), "à la hauteur de sa dalle (%.2f m)" % (milieu.y - HAUT.y))
		_poser(Vector3(0.0, 0.0, 9.0))


func _tester_le_regard_en_morceaux() -> void:
	print("\n-- L'œil --")
	await _dresser(2)
	var terrain: Node3D = _sorcier.terrain
	_detacher(terrain.bas, Vector3.ZERO)
	_poser(Vector3(0.0, 0.0, 12.0))
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(5.0)  # la dalle du haut est dans la vue
	await _images(20)
	_sorcier.magies["neant"].lancer_le_grand()
	_verifier(terrain.porteur(_sorcier.global_position) == terrain.bas, "le milieu flotte : il s'ouvre sur la partie fixe, à %.0f m" % _sorcier.global_position.distance_to(HAUT))
	await _secondes(2.75)
	var allumes := Array(terrain.bas._allumes.keys())
	_verifier(allumes.size() > 100 and terrain.haut._allumes.size() > 20, "au gong, les morceaux vus s'allument (%d en bas, %d en haut)" % [allumes.size(), terrain.haut._allumes.size()])
	await _secondes(0.4)
	var restent := allumes.filter(func(i: int) -> bool: return terrain.bas.est_debout(i)).size()
	_verifier(restent < allumes.size() / 20.0 and terrain.bas._allumes.is_empty(), "ils tombent (%d sont restés : la vue a bougé)" % restent)


# Rien ne doit durer plus d'une image (16 ms), même quand le sol part.
func _tester_le_temps_des_calculs() -> void:
	print("\n-- Le temps des calculs --")
	await _dresser(6)
	var terrain: Node3D = _sorcier.terrain
	for centre: Vector3 in [ILOT, Vector3(9.0, 0.0, 7.0), Vector3(0.0, 0.0, -14.0)]:
		_detacher(terrain.bas, centre)
	_poser(Vector3(0.0, 0.0, 12.0))
	await _images(10)
	var ici := _joueur.global_position
	var plan: Object = terrain.prevoir(_sorcier.magies["neant"].zones("rayon", ici))
	var neant: Node3D = _sorcier.magies["neant"]
	neant._visee = _joueur
	neant.incantation.commencer(_joueur, neant.points_du_sorcier)
	var mesures := {
		"où l'on tient debout (une fois par combat)": func() -> void: terrain.cases_sures(terrain.bas),
		"choisir une attaque (peut-on en sortir)": func() -> void: terrain.peut_en_sortir(terrain.prevoir(_sorcier.magies["vide"].zones("implosion", ici)), _joueur, 2.0, 9.0),
		"annoncer un rayon": func() -> void: terrain.prevoir(_sorcier.magies["neant"].zones("rayon", ici)),
		"allumer ses morceaux": func() -> void: terrain.bas.allumer(plan.numeros, 0.5),
		"une image de l'œil": neant._montrer_ce_qui_tombera,
		"et ses tranches redessinées": terrain.bas._dessin._refaire,
		"le sol part": func() -> void: terrain.effondrer(plan),
		"les places sûres ensuite": func() -> void: terrain.cases_sures(terrain.bas),
		"le chemin du Sorcier": func() -> void: terrain.chemin_du_corps(_sorcier.global_position, ici, _sorcier.largeur_au_sol()),
		"sa place": func() -> void: terrain.place_du_corps(HAUT, _sorcier.largeur_au_sol()),
		"la place à portée": func() -> void: terrain.place_a_portee(HAUT, ici),
	}
	for nom: String in mesures:
		var debut := Time.get_ticks_usec()
		mesures[nom].call()
		var duree := (Time.get_ticks_usec() - debut) / 1000.0
		print("  %-42s %6.1f ms" % [nom, duree])
	neant.effacer_les_dessins()
