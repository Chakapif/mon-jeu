extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_elfe.gd — L'elfe au milieu de la foule, avant son coup ultime
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elfe.gd
## La flèche qui traverse la file, le tir multiple qu'elle fait revenir, la traversée à la
## dague, et le premier sort plus rapide en plein bond. La base vient de test_six_sorts.gd.

const Calques := preload("res://scripts/calques.gd")
const TIRS := {"arc": "tir_puissant", "arbalete": "tir_rapide"}


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _la_fleche_traverse()
	await _elle_compte_un_seul_tir()
	await _elle_fait_revenir_le_tir_multiple()
	await _la_traversee_a_la_dague()
	await _le_premier_sort_en_plein_bond()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Un mur en travers, devant le héros.
func _dresser_un_mur(devant: float) -> StaticBody3D:
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(12.0, 8.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(0.0, 2.0, devant)
	return mur


# Tire le premier sort de l'arme et attend que la flèche soit au bout.
func _tirer_le_premier_sort() -> void:
	_combat.lancer_case(0)
	await _temps(2.0)


func _la_fleche_traverse() -> void:
	print("\n-- La flèche du premier sort traverse la file --")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		_verifier(_barre()[0] == TIRS[arme], "%s : le premier sort est %s" % [arme, _barre()[0]])
		var file := []
		for ecart: float in [5.0, 7.0, 9.0, 11.0]:
			file.append(await _poser(Vector3(0.0, 0.0, ecart)))
		var presque := [await _poser(Vector3(1.0, 0.0, 6.0)), await _poser(Vector3(-1.0, 0.0, 10.0))]
		var dans_le_dos := await _poser(Vector3(0.0, 0.0, -1.3))
		var a_cote := await _poser(Vector3(4.0, 0.0, 9.0))
		var abrite := await _poser(Vector3(0.0, 0.0, 17.0))
		var neutre := await _poser(Vector3(0.0, 0.0, 12.5))
		neutre.donnees = neutre.donnees.merged({"attitude": "neutre"}, true)
		var mur := _dresser_un_mur(14.0)
		await _temps(0.1)
		await _tirer_le_premier_sort()
		var pris := file.map(_perdu)
		_verifier(pris.min() > 0, "%s : les quatre de la file sont touchés %s" % [arme, pris])
		var fiche := Catalogue.obtenir_capacite(TIRS[arme])
		var au_plus: float = _pouvoirs.degats(int(fiche["degats"]), fiche) * 3.0
		_verifier(pris.max() < au_plus, "%s : une seule fois chacun %s" % [arme, pris])
		_verifier(presque.map(_perdu).min() > 0 and presque.map(_perdu).max() < au_plus,
			"%s : deux ennemis mal alignés, à 1 m de la ligne, sont touchés %s" % [arme, presque.map(_perdu)])
		_verifier(_perdu(a_cote) == 0 and _perdu(dans_le_dos) == 0, "%s : ni celui d'à côté, ni celui dans le dos" % arme)
		_verifier(neutre.est_neutre() and _perdu(neutre) == 0, "%s : une créature neutre n'est pas dérangée" % arme)
		_verifier(_perdu(abrite) == 0, "%s : le mur arrête la flèche" % arme)
		_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "%s : il ne reste aucune flèche" % arme)
		mur.free()
		# Il vise le dernier de la file : ceux de devant la prennent aussi.
		await _preparer()
		file.clear()
		for ecart: float in [5.0, 7.0, 9.0]:
			file.append(await _poser(Vector3(0.0, 0.0, ecart)))
		_joueur.get_node("Ciblage").choisir(file[2])
		await _temps(0.1)
		await _tirer_le_premier_sort()
		pris = file.map(_perdu)
		_verifier(pris.min() > 0, "%s : en visant le dernier, ceux de devant sont touchés %s" % [arme, pris])


func _elle_compte_un_seul_tir() -> void:
	print("\n-- Trois ennemis traversés, un seul tir compté pour la flèche dorée --")
	var toutes_les := Styles.fleche_doree_toutes_les("cape_elfe")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		var comptes := {}
		var pris := {}
		for avant: int in [0, toutes_les - 1]:
			await _preparer()
			var file := []
			for ecart: float in [5.0, 7.0, 9.0]:
				file.append(await _poser(Vector3(0.0, 0.0, ecart)))
			await _temps(0.1)
			_pouvoirs._fleches = {TIRS[arme]: avant}
			await _tirer_le_premier_sort()
			comptes[avant] = _pouvoirs._fleches[TIRS[arme]]
			pris[avant] = file.map(_perdu)
		_verifier(pris[0].min() > 0 and comptes[0] == 1, "%s : un seul tir compté (%d) pour trois touchés %s" % [arme, comptes[0], pris[0]])
		var fiche := Catalogue.obtenir_capacite(TIRS[arme])
		var doree := roundi(_pouvoirs.degats(int(fiche["degats"]), fiche) * float(Styles.reglages()["fleche_doree"]["facteur"]))
		_verifier(comptes[toutes_les - 1] == 0 and pris[toutes_les - 1] == [doree, doree, doree],
			"%s : la dorée l'est pour toute la file %s, puis le compte repart (%d)" % [arme, pris[toutes_les - 1], comptes[toutes_les - 1]])


func _elle_fait_revenir_le_tir_multiple() -> void:
	print("\n-- Chaque ennemi touché rapproche le tir multiple --")
	var case: Node = current_scene.get_node("Hud").emplacements_sorts[1]
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		for ecart: float in [5.0, 7.0, 9.0]:
			await _poser(Vector3(0.0, 0.0, ecart))
		await _temps(0.1)
		_combat._recharges["tir_multiple"] = 8.0
		_combat._recharges["bond"] = 8.0
		var a_brille := false
		_combat.lancer_case(0)
		for i in 60:
			await physics_frame
			a_brille = a_brille or case._motifs.has("avance") and case.get_node("Lisere").visible
		var gagne: float = _combat.recharge_restante("bond") - _combat.recharge_restante("tir_multiple")
		_verifier(is_equal_approx(gagne, 3.0), "%s : trois touchés, %.2f s de moins pour le tir multiple" % [arme, gagne])
		_verifier(is_equal_approx(case.sort_actuel["temps_recharge_restant"], _combat.recharge_restante("tir_multiple"))
			and case.etiquette_recharge.text == "%ds" % ceili(_combat.recharge_restante("tir_multiple")), "%s : la case du tir multiple affiche %s" % [arme, case.etiquette_recharge.text])
		_verifier(a_brille and not case._motifs.has("avance"), "%s : la case brille un instant (reste %s)" % [arme, case._motifs.keys()])
	# Jamais en dessous de zéro, et les flèches du tir multiple ne comptent pas.
	await _preparer()
	for ecart: float in [5.0, 7.0, 9.0]:
		await _poser(Vector3(0.0, 0.0, ecart))
	await _temps(0.1)
	_combat._recharges["tir_multiple"] = 2.5
	_combat.lancer_case(0)
	await _temps(1.0)
	_verifier(_combat.recharge_restante("tir_multiple") == 0.0, "le tir multiple est prêt, sans dette")
	_combat._recharges["bond"] = 8.0
	var parti: bool = _combat.lancer_case(1)
	await _temps(2.0)
	_verifier(parti and is_equal_approx(_combat.recharge_restante("bond"), _combat.recharge_restante("tir_multiple")),
		"ses propres flèches ne le font pas revenir (%.2f s)" % _combat.recharge_restante("tir_multiple"))


# Lance la dague et suit le héros jusqu'au bout de son élan. [mètres et direction à plat,
# le plus haut qu'il ait eu le sol sous lui, vrai s'il était protégé].
func _filer() -> Array:
	var depart := _joueur.global_position
	var creux := 0.0
	var protege := false
	_combat.lancer_case(3)
	for i in 40:
		await physics_frame
		creux = maxf(creux, _pouvoirs._hauteur_sous_les_pieds())
		protege = protege or _pouvoirs.protege() or _pouvoirs.part_recue() < 1.0 or _pouvoirs.en_charge()
		if i > 2 and _combat._dash_restant <= 0.0:
			break
	var trajet := _joueur.global_position - depart
	trajet.y = 0.0
	return [trajet, creux, protege]


func _la_traversee_a_la_dague() -> void:
	print("\n-- Le coup de dague traverse la foule --")
	for arme in ["arc", "epee"]:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		_joueur.cap = PI / 2.0  # il regarde de côté, la caméra vers +Z
		var croises := []
		for ici: Vector3 in [Vector3(0.0, 0.0, 1.5), Vector3(0.8, 0.0, 3.0), Vector3(-0.8, 0.0, 4.0), Vector3(0.0, 0.0, 5.5)]:
			croises.append(await _poser(ici))
		croises[1].inebranlable = true  # une brute ne l'arrête pas non plus
		var a_cote := await _poser(Vector3(4.0, 0.0, 3.0))
		await _temps(0.1)
		var fait := await _filer()
		_verifier(fait[0].length() > 5.5 and fait[0].length() < 6.6 and fait[0].normalized().z > 0.99,
			"%s : 6 m à travers la foule, là où regarde la caméra %s" % [arme, fait[0]])
		_verifier(not fait[2], "%s : aucune protection pendant" % arme)
		_verifier(is_equal_approx(snappedf(_combat.recharge_restante("coup_dague") + 0.3, 0.5), 6.0),
			"%s : 6 s d'attente (reste %.2f)" % [arme, _combat.recharge_restante("coup_dague")])
		await _temps(0.5)
		var pris := croises.map(_perdu)
		var fiche := Catalogue.obtenir_capacite("coup_dague")
		_verifier(pris.min() > 0 and pris.max() < _pouvoirs.degats(int(fiche["degats"]), fiche) * 3.0, "%s : chacun est coupé une fois %s" % [arme, pris])
		_verifier(_perdu(a_cote) == 0, "%s : pas celui d'à côté" % arme)
	# En courant, il file là où il court, pas là où regarde la caméra.
	await _preparer()
	_joueur.cap = PI / 2.0
	Input.action_press("avancer")
	await _temps(0.2)
	var couru := await _filer()
	Input.action_release("avancer")
	_verifier(absf(couru[0].normalized().x) > 0.98 and couru[0].length() > 5.5, "en courant, il file là où il court %s" % couru[0])
	# Un mur l'arrête, et protège celui qui est derrière.
	await _preparer()
	var abrite := await _poser(Vector3(0.0, 0.0, 3.8))
	var mur := _dresser_un_mur(3.0)
	await _temps(0.1)
	var bute := await _filer()
	await _temps(0.3)
	_verifier(bute[0].z > 1.5 and bute[0].z < 2.8 and _perdu(abrite) == 0, "un mur l'arrête à %.1f m, et abrite celui de derrière" % bute[0].z)
	mur.free()
	await _placer(Vector3(56.0, 1.0, 5.0), PI / 2.0)
	var chateau := await _filer()
	_verifier(_joueur.global_position.x < 60.0 and chateau[1] < 2.0, "ni à travers le mur du château, ni sous le sol (x = %.1f)" % _joueur.global_position.x)
	await _cethiel_l_arrete()


# Elle écarte le héros de son corps : dedans, il échapperait à sa charge.
func _cethiel_l_arrete() -> void:
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	await _temps(1.0)
	_donnees.personnage.invulnerable = true
	await _preparer()
	var boss: Node3D = get_first_node_in_group("boss")
	for quoi in ["set_physics_process", "set_process"]:
		boss.propagate_call(quoi, [false])
	_joueur.global_position = boss.global_position + Vector3(0.0, 0.5, -7.5)
	_joueur.get_node("Ciblage").choisir(boss)
	await _temps(0.3)
	var avant: int = boss.personnage.obtenir_pv()
	for i in 2:
		_combat._recharges.clear()
		await _filer()
		await _temps(0.5)
	var ecart: float = boss.global_position.z - _joueur.global_position.z
	_verifier(boss.personnage.obtenir_pv() < avant and ecart > 1.5, "Cethiel est blessée et l'arrête, deux fois de suite (à %.1f m de son centre)" % ecart)
	_joueur.get_node("CameraPivot").rotation.y = 0.0
	await _temps(0.1)
	_combat._recharges.clear()
	var parti := await _filer()
	_verifier(parti[0].z < -5.5, "mais il peut filer à l'opposé (%.1f m)" % -parti[0].z)
	boss.personnage.definir_pv(boss.pv_max)
	_donnees.personnage.invulnerable = false


# Secondes de recharge que perdent en une demi-seconde le premier sort et l'esquive.
func _regagne() -> Array:
	var premier: String = _barre()[0]
	for id: String in [premier, "esquive"]:
		_combat._recharges[id] = 2.0
	await _temps(0.5)
	return [2.0 - _combat.recharge_restante(premier), 2.0 - _combat.recharge_restante("esquive")]


# Secondes entre deux départs du premier sort, la touche martelée.
func _entre_deux_departs() -> float:
	var departs := []
	var noter := func(capacite: Dictionary) -> void:
		if capacite["id"] == _barre()[0]:
			departs.append(Engine.get_physics_frames())
	_combat.capacite_lancee.connect(noter)
	for i in 200:
		_combat.lancer_case(0)
		if departs.size() == 2:
			break
		await physics_frame
	_combat.capacite_lancee.disconnect(noter)
	return (departs[1] - departs[0]) / 60.0 if departs.size() == 2 else INF


func _le_premier_sort_en_plein_bond() -> void:
	print("\n-- En plein bond, le premier sort revient deux fois plus vite --")
	for arme in ["arc", "arbalete", "epee", "baton"]:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		await _poser(Vector3(0.0, 0.0, 9.0), 90000)
		var au_sol := await _regagne()
		_combat._recharges.clear()
		var lent := await _entre_deux_departs()
		await _temps(1.0)
		_combat._recharges.clear()
		_combat.lancer_case(2)
		await _temps(0.3)
		var en_l_air := await _regagne()
		_verifier(is_equal_approx(au_sol[0], 0.5) and is_equal_approx(en_l_air[0], 1.0) and is_equal_approx(en_l_air[1], 0.5),
			"%s : %s revient deux fois plus vite, pas l'esquive (sol %s, bond %s)" % [arme, _barre()[0], au_sol, en_l_air])
		if arme != "baton":  # deux boules de feu ne tiennent pas dans un bond
			_combat._recharges.erase(_barre()[0])
			var vite := await _entre_deux_departs()
			_verifier(_pouvoirs.en_bond() and vite < lent * 0.7, "%s : pour de vrai, %.2f s entre deux coups au lieu de %.2f" % [arme, vite, lent])
		for i in 400:
			if not _pouvoirs.en_bond():
				break
			await physics_frame
		await physics_frame
		var avant := _pv()
		_combat.recevoir_degats(100)
		_verifier(_joueur.is_on_floor() and not _pouvoirs.protege() and _pouvoirs.part_recue() == 1.0 and _pv() < avant,
			"%s : aucune protection en retombant (%d de vie perdue)" % [arme, avant - _pv()])
		_verifier(is_equal_approx((await _regagne())[0], 0.5), "%s : au sol, l'attente redevient ordinaire" % arme)
