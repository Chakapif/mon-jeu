extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_elfe.gd — L'elfe au milieu de la foule, avant son coup ultime
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elfe.gd
## La flèche qui traverse la file, et le tir multiple qu'elle fait revenir. La base vient
## de test_six_sorts.gd.

const Calques := preload("res://scripts/calques.gd")
const TIRS := {"arc": "tir_puissant", "arbalete": "tir_rapide"}


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _la_fleche_traverse()
	await _elle_compte_un_seul_tir()
	await _elle_fait_revenir_le_tir_multiple()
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
