extends "res://scripts/test_controles.gd"
## =============================================================================
## test_mise_a_terre.gd — La bombe de choc met les ennemis à terre (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mise_a_terre.gd
## Même plateforme en l'air que test_controles.gd : envol, sol, relevé, aucun coup
## pendant ce temps, mur, bord du vide, grands, boss, et trois bombes sur un groupe.
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là.

const EffetObjet := preload("res://scripts/effet_objet.gd")
const MiseATerre := preload("res://scripts/mise_a_terre.gd")
const VIE := 1000000

var _regles: Dictionary


func _lancer() -> void:
	print("=== Mise à terre ===")
	root.get_node("Sauvegarde").actif = false
	await _ouvrir("essai")
	_regles = Catalogue.reglages_controles()["a_terre"]
	_verifier(MiseATerre.actif(), "allumé sur la carte d'essai")
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["suite", _la_suite], ["ecart", _deux_voisins], ["force", _selon_la_distance], ["coups", _pendant_ce_temps],
			["repit", _repit], ["mur", _contre_un_mur], ["vide", _au_bord_du_vide], ["mort", _tue_a_terre],
			["grands", _les_grands], ["boss", _un_boss], ["fleche", _une_fleche], ["groupe", _trois_bombes], ["mesure", _mesurer], ["sol", _vrai_sol_a_terre], ["eteint", _eteint]]:
		if demandees.is_empty() or partie[0] in demandees:
			await partie[1].call()
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Un peu au-dessus du sol : posée dedans, il la cacherait à tout le monde.
func _bombe(ou: Vector3) -> Array:
	ou += Vector3.UP * 0.1
	root.get_node("Debug").annoncer_coup("bombe_choc")
	return EffetObjet.appliquer(_scene, Catalogue.obtenir_objet("bombe_choc")["lancer"], 0, ou, ou - AVANT * 5.0)


func _terre(e: Node) -> Node:
	return ControlesEnnemi.de(e).get_node("MiseATerre")


func _attendre_l_etape(e: Node, etape: int, secondes := 6.0) -> float:
	var depuis := 0
	while _terre(e).etape != etape and depuis < secondes * 60.0:
		await physics_frame
		depuis += 1
	return depuis / 60.0


func _la_suite() -> void:
	print("-- En l'air, à terre, debout --")
	await _vider()
	var e := _poser(Vector3(0, 0, 10))
	await _images(5)
	var depart := e.global_position
	var masque: Array = [e.collision_layer, e.collision_mask]
	var touches := _bombe(depart - AVANT * 1.0)
	_verifier(touches.size() == 1 and touches[0][1] > 0, "touché, un peu de mal")
	var haut := 0.0
	while _terre(e).etape == MiseATerre.Etape.EN_L_AIR and haut < 50.0:
		await physics_frame
		haut = maxf(haut, e.global_position.y - depart.y)
	_verifier(haut > 1.2 and haut < 2.4, "il s'envole (%.2f m)" % haut)
	_verifier(e.is_on_floor() and absf(e.global_position.y - depart.y) < 0.05, "il retombe sur le sol")
	_verifier(_a_plat(e.global_position, depart) > 4.5 and _a_plat(e.global_position, depart) < 7.5,
		"plus loin (%.1f m)" % _a_plat(e.global_position, depart))
	await _images(12)
	var squelette: Skeleton3D = e.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var tete := squelette.find_bone("head")
	var couche: float = (squelette.global_transform * squelette.get_bone_global_pose(tete)).origin.y - e.global_position.y
	_verifier(couche < 0.7, "couché : la tête est à %.2f m du sol" % couche)
	var au_sol := await _attendre_l_etape(e, MiseATerre.Etape.SE_RELEVE) + 0.2
	_verifier(au_sol >= _regles["couche_s"][0] - 0.1 and au_sol <= _regles["couche_s"][1] + 0.1, "à terre %.2f s" % au_sol)
	var releve := await _attendre_l_etape(e, MiseATerre.Etape.RIEN)
	_verifier(absf(releve - float(_regles["releve_s"])) < 0.1, "se relève en %.2f s" % releve)
	await _images(20)
	var debout: float = (squelette.global_transform * squelette.get_bone_global_pose(tete)).origin.y - e.global_position.y
	_verifier(debout > couche + 0.5, "debout : la tête est à %.2f m" % debout)
	_verifier(not ControlesEnnemi.de(e).tient() and masque == [e.collision_layer, e.collision_mask], "libre, collision inchangée")


func _deux_voisins() -> void:
	print("-- Deux voisins ne retombent pas l'un sur l'autre --")
	for cas: Array in [["deux côte à côte", [Vector3(0.3, 0, 2.0), Vector3(-0.3, 0, 2.6)]],
			["cinq d'un seul côté", [Vector3(0, 0, 2), Vector3(0.8, 0, 2.2), Vector3(-0.8, 0, 2.2), Vector3(0.4, 0, 3.2), Vector3(-0.4, 0, 3.2)]]]:
		await _vider()
		for ecart: Vector3 in cas[1]:
			_poser(ecart + Vector3(0, 0, 10))
		await _images(5)
		_bombe(SOL + Vector3(0, 0, 10))
		await _secondes(1.3)
		var plus_pres := INF
		for i in _poses.size():
			for k in i:
				plus_pres = minf(plus_pres, _a_plat(_poses[i].global_position, _poses[k].global_position))
		_verifier(plus_pres > 1.5, "%s : %.1f m entre les deux plus proches" % [cas[0], plus_pres])
		_verifier(_poses.all(func(e: Node3D) -> bool: return e.global_position.z > SOL.z + 10.0) or _poses.size() > 2, "le souffle les pousse toujours loin de lui")
	# Le calcul seul : un tour complet, et plus de monde que de place.
	for combien in [2, 12, 30]:
		var partants := range(combien).map(func(i: int) -> Array: return [null, 0.01 * i, 0.0])
		ControlesEnnemi._ecarter(partants, deg_to_rad(30.0))
		var angles := partants.map(func(p: Array) -> float: return p[1])
		angles.sort()
		var mini: float = angles[0] + TAU - angles[-1]
		for i in range(1, combien):
			mini = minf(mini, angles[i] - angles[i - 1])
		_verifier(mini > minf(deg_to_rad(30.0), TAU / combien) * 0.6, "%d au même endroit : %.0f° au moins entre deux" % [combien, rad_to_deg(mini)])


func _selon_la_distance() -> void:
	print("-- Plus près du centre, plus haut et plus loin --")
	await _vider()
	var pres := _poser(Vector3(1.0, 0, 10))
	var loin := _poser(Vector3(-4.5, 0, 10))
	var dehors := _poser(Vector3(0, 0, 17))
	await _images(5)
	var departs := [pres.global_position, loin.global_position, dehors.global_position]
	_bombe(SOL + Vector3(0, 0, 10))
	var hauts := [0.0, 0.0]
	for i in 90:
		await physics_frame
		hauts[0] = maxf(hauts[0], pres.global_position.y - departs[0].y)
		hauts[1] = maxf(hauts[1], loin.global_position.y - departs[1].y)
	_verifier(hauts[0] > hauts[1] + 0.4, "hauteur : %.2f m près, %.2f m au bord" % hauts)
	_verifier(_a_plat(pres.global_position, departs[0]) > _a_plat(loin.global_position, departs[1]) + 1.0,
		"distance : %.1f m près, %.1f m au bord" % [_a_plat(pres.global_position, departs[0]), _a_plat(loin.global_position, departs[1])])
	_verifier(_a_plat(dehors.global_position, departs[2]) < 0.1 and dehors.personnage.obtenir_pv() == VIE, "hors du rayon : rien")


func _pendant_ce_temps() -> void:
	print("-- À terre, il ne frappe pas et prend les coups --")
	await _vider()
	var e := _poser(Vector3(0, 0, 3), "squelette_guerrier", true)
	await _secondes(1.0)
	_donnees.personnage.restaurer_tout()
	_bombe(e.global_position - AVANT * 0.8)
	var vie: int = _donnees.personnage.obtenir_pv()
	var frappe := false
	var avant: int = e.personnage.obtenir_pv()
	var tenu := true
	for i in 60 * 5:
		if _terre(e).etape == MiseATerre.Etape.RIEN:
			break
		_joueur.global_position = e.global_position + AVANT * 1.2 + Vector3.UP * 0.05  # à sa portée
		frappe = frappe or e._impact_dans >= 0.0 or e.etat == e.Etat.ATTAQUE
		if i == 80:
			e.subir_degats(500)
			tenu = _terre(e).occupe()
		await physics_frame
	_verifier(not frappe and _donnees.personnage.obtenir_pv() >= vie, "le joueur à côté de lui n'a rien pris")
	_verifier(e.personnage.obtenir_pv() == avant - 500 and tenu, "un coup le blesse, il reste à terre")
	await _secondes(3.0)
	_verifier(_donnees.personnage.obtenir_pv() < vie or e.etat == e.Etat.ATTAQUE, "relevé, il se bat de nouveau")


func _repit() -> void:
	print("-- Tout juste relevé, il ne retombe pas --")
	await _vider()
	var e := _poser(Vector3(0, 0, 10))
	await _images(5)
	_bombe(e.global_position - AVANT)
	await _secondes(0.3)
	_bombe(e.global_position - AVANT)
	_verifier(_terre(e).etape == MiseATerre.Etape.EN_L_AIR and _terre(e)._depuis > 0.2, "en l'air : une autre bombe ne le relance pas")
	_verifier(not ControlesEnnemi.de(e).etourdir(2.0), "ni ne l'étourdit")
	await _attendre_l_etape(e, MiseATerre.Etape.RIEN)
	await _images(5)
	var ici := e.global_position
	_bombe(ici - AVANT)
	_verifier(not _terre(e).occupe(), "0,1 s après : repoussé, mais debout")
	await _secondes(1.0)
	_verifier(_a_plat(e.global_position, ici) > 2.0, "de %.1f m" % _a_plat(e.global_position, ici))
	await _secondes(float(_regles["repit_s"]))
	_bombe(e.global_position - AVANT)
	_verifier(_terre(e).occupe(), "le répit passé, il retombe")


func _contre_un_mur() -> void:
	print("-- Contre un mur --")
	await _vider()
	var mur := _boite(SOL + Vector3(0, 3, 14), Vector3(12, 6, 0.4))
	var libre := _poser(Vector3(40, 0, 10))
	var e := _poser(Vector3(0, 0, 11))
	await _images(5)
	_bombe(libre.global_position - AVANT)
	_bombe(e.global_position - AVANT)
	var derriere := false
	for i in 120:
		await physics_frame
		derriere = derriere or e.global_position.z > SOL.z + 13.8
	_verifier(not derriere, "il ne traverse pas (%.2f m du mur)" % (SOL.z + 13.8 - e.global_position.z))
	_verifier(e.is_on_floor() and e.global_position.y < SOL.y + 0.1, "et retombe à son pied")
	_verifier(VIE - e.personnage.obtenir_pv() > VIE - libre.personnage.obtenir_pv(),
		"le mur fait plus mal : %d contre %d" % [VIE - e.personnage.obtenir_pv(), VIE - libre.personnage.obtenir_pv()])
	mur.free()


func _au_bord_du_vide() -> void:
	print("-- Au bord du vide --")
	await _vider()
	var haut := _boite(SOL + Vector3(0, 14.5, 40), Vector3(10, 1, 10))
	var e := _poser(Vector3(0, 15, 44))
	var bas := _poser(Vector3(0, 15, 37))
	await _images(10)
	_bombe(e.global_position - AVANT)
	await _attendre_l_etape(e, MiseATerre.Etape.AU_SOL)
	_verifier(e.is_on_floor() and absf(e.global_position.y - SOL.y) < 0.1, "il tombe vraiment, 15 m plus bas")
	var perdu: int = VIE - e.personnage.obtenir_pv()
	_verifier(perdu > VIE * 0.5 and e.est_vivant(), "la chute lui coûte cher (%d %%)" % (perdu * 100 / VIE))
	await _attendre_l_etape(e, MiseATerre.Etape.RIEN)
	await _secondes(1.0)
	_verifier(absf(e.global_position.y - SOL.y) < 0.1, "relevé, il reste en bas")
	_verifier(absf(bas.global_position.y - SOL.y - 15.0) < 0.1, "l'autre, hors du rayon, est resté en haut")
	# Au-dessus de rien : la plateforme fait 200 m de côté.
	var perdu_dehors := _poser(Vector3(0, 0, 99.0))
	await _images(5)
	_verifier(perdu_dehors.is_on_floor(), "au bord de tout")
	perdu_dehors.gravite = 0.5  # il n'atteint pas le sol de la carte, 300 m plus bas
	_bombe(perdu_dehors.global_position - AVANT)
	await _secondes(float(_regles["air_max_s"]) + 0.3)
	_verifier(not perdu_dehors.est_vivant() and perdu_dehors.global_position.z < SOL.z + 100.0,
		"perdu dans le vide : mort, son butin est à portée")
	haut.free()


func _tue_a_terre() -> void:
	print("-- Tué à terre --")
	await _vider()
	var e := _poser(Vector3(0, 0, 10))
	await _images(5)
	_bombe(e.global_position - AVANT)
	await _attendre_l_etape(e, MiseATerre.Etape.AU_SOL)
	e.subir_degats(VIE * 2)
	_verifier(not e.est_vivant() and not _terre(e).occupe() and not _terre(e).is_physics_processing(), "mort : lâché dans l'image même")
	await _secondes(3.0)
	_verifier(not is_instance_valid(e) or not e.est_vivant(), "et il ne se relève pas")


func _les_grands() -> void:
	print("-- Un grand chancelle --")
	for id: String in ["squelette_guerrier", "elephant_guerre"]:
		await _vider()
		var scene := "res://scenes/ennemi.tscn"
		if id == "elephant_guerre":
			scene = "res://scenes/elephant_guerre.tscn"
		var e := _poser(Vector3(0, 0, 12), id, false, scene)
		if id == "squelette_guerrier":
			e.inebranlable = true
		await _images(10)
		var depart := e.global_position
		var corps: Node3D = e.modele_racine.get_child(0)
		var pose := corps.transform
		_bombe(e.global_position - AVANT * (e.rayon_corps + 1.0))
		var penche := 0.0
		for i in 80:
			await physics_frame
			penche = maxf(penche, corps.transform.basis.get_rotation_quaternion().angle_to(pose.basis.get_rotation_quaternion()))
		_verifier(not _terre(e).occupe() and e.global_position.y < depart.y + 0.2, "%s : il ne s'envole pas" % id)
		_verifier(penche > 0.05, "il penche (%.0f°)" % rad_to_deg(penche))
		_verifier(corps.transform.is_equal_approx(pose) and e.is_physics_processing(), "puis reprend sa pose et ses pas")
		_verifier(e.personnage.obtenir_pv() < e.pv_max, "il a pris un peu de mal")


func _un_boss() -> void:
	print("-- Un boss encaisse --")
	await _vider()
	var e := _poser(Vector3(0, 0, 10))
	e.add_to_group("boss")
	await _images(5)
	var depart := e.global_position
	var corps: Node3D = e.modele_racine.get_child(0)
	var pose := corps.position
	_bombe(e.global_position - AVANT)
	var recule := 0.0
	for i in 40:
		await process_frame
		recule = maxf(recule, corps.position.distance_to(pose))
	_verifier(recule > 0.05 and corps.position.is_equal_approx(pose), "son corps recule un peu, puis revient")
	_verifier(_a_plat(e.global_position, depart) < 0.05 and not ControlesEnnemi.de(e).tient(), "il n'a pas bougé, rien ne le tient")


func _une_fleche() -> void:
	print("-- Flèche explosive --")
	for allume in [true, false]:
		await _vider()
		Catalogue.forcer_systeme("mise_a_terre", allume)
		var pres := _poser(Vector3(0, 0, 11))
		var mort := _poser(Vector3(1.0, 0, 10))
		mort.personnage.definir_pv(1)
		await _images(5)
		var fleche: Node3D = load("res://scripts/fleche_explosive.gd").new()
		fleche.sort = "fleche_explosive"
		fleche.rayon_explosion = 4.0
		fleche.degats_explosion = 120
		fleche.groupe_explosion = "ennemis"
		fleche.recul = 3.0
		fleche.met_a_terre = allume
		fleche.position = SOL + Vector3(0, 0.3, 10)
		fleche.set_physics_process(false)
		_scene.add_child(fleche)
		fleche.sauter()
		await _images(5)
		_verifier(ControlesEnnemi.de(pres).a_terre() == allume, "allumé : à terre" if allume else "éteint : repoussé debout")
		_verifier(not mort.est_vivant() and mort.get_node_or_null("Controles/MiseATerre") == null, "celui qu'elle tue ne s'envole pas")
	Catalogue.forcer_systeme("mise_a_terre", true)


func _trois_bombes() -> void:
	print("-- Trois bombes sur trente ennemis --")
	await _trente()
	for x in [-3.0, 0.0, 3.0]:
		_bombe(SOL + Vector3(x, 0, 11))
	await _images(12)  # quelques-uns par image, du centre au bord
	var projetes := _poses.filter(func(e: Node) -> bool: return ControlesEnnemi.de(e).a_terre()).size()
	_verifier(projetes > 20, "%d sur 30 en l'air" % projetes)
	await _secondes(6.0)
	var remis := _poses.filter(func(e: Node3D) -> bool:
		return e.is_on_floor() and e.global_position.y < SOL.y + 0.1 and not ControlesEnnemi.de(e).a_terre())
	_verifier(remis.size() == _poses.size(), "tous relevés, tous au sol (%d sur %d)" % [remis.size(), _poses.size()])


func _trente() -> void:
	await _vider()
	for i in 30:
		_poser(Vector3((i % 6) * 1.5 - 4.0, 0, 8.0 + (i / 6) * 1.5))
	await _images(20)


# Ce que coûte une bombe sur trente ennemis, à côté des deux que l'on connaît déjà. Rien
# n'est jugé ici : le temps dépend de la machine.
func _mesurer() -> void:
	print("-- Le temps d'une bombe --")
	for cas: Array in [["bombe de feu", "bombe_feu", true], ["choc, ancienne", "bombe_choc", false], ["choc, nouvelle", "bombe_choc", true],
			["bombe de feu", "bombe_feu", true], ["choc, ancienne", "bombe_choc", false], ["choc, nouvelle", "bombe_choc", true]]:
		Catalogue.forcer_systeme("mise_a_terre", cas[2])
		await _trente()
		var repos := await _une_image(30)
		var lancer: Dictionary = Catalogue.obtenir_objet(cas[1])["lancer"]
		root.get_node("Debug").annoncer_coup(cas[1])
		var debut := Time.get_ticks_usec()
		EffetObjet.appliquer(_scene, lancer, EffetObjet.degats(_donnees.personnage, lancer), SOL + Vector3(0, 0.1, 11), SOL)
		var coup := (Time.get_ticks_usec() - debut) / 1000.0
		var suivante := 0.0
		for i in 10:
			suivante = maxf(suivante, await _une_image(1))
		print("[MESURE] %s : la bombe %.1f ms, la pire des dix images d'après %.1f, puis %.2f (au repos %.2f)" % [
			cas[0], coup, suivante, await _une_image(40), repos])
	Catalogue.forcer_systeme("mise_a_terre", true)


# Sans attendre l'écran (--headless --fixed-fps), une image dure ce que dure son calcul.
func _une_image(combien: int) -> float:
	await physics_frame
	var debut := Time.get_ticks_usec()
	for i in combien:
		await physics_frame
	return (Time.get_ticks_usec() - debut) / 1000.0 / combien


# Sur la vraie carte, depuis les postes : jamais coincé, toujours sur un sol d'où il sait venir.
func _vrai_sol_a_terre() -> void:
	print("-- Sur la vraie carte --")
	await _vider()
	var temoin := _poser(Vector3.ZERO)
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(temoin)
	while not navigation.est_prete():
		await process_frame
	seed(27)
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes().map(func(p): return p["position"])
	postes.shuffle()
	var hors := 0
	var essais := 0
	for paquet in range(0, mini(postes.size(), 90), 30):
		await _vider()
		for point: Vector3 in postes.slice(paquet, paquet + 30):
			var e := _poser(Vector3.ZERO)
			e._navigation = navigation
			e.deplacer_poste(point + Vector3.UP * 0.1)
		await _images(60)
		for e: Node3D in _poses:
			ControlesEnnemi.de(e).projeter(AVANT.rotated(Vector3.UP, randf() * TAU), 7.0, 1.0)
		await _secondes(9.0)
		for e: Node3D in _poses:
			if not is_instance_valid(e) or not e.est_vivant():
				continue
			essais += 1
			if ControlesEnnemi.de(e).tient() or not _connu(e.global_position, navigation):
				hors += 1
				print("        hors du sol : ", e.global_position)
	_verifier(essais > 40 and hors == 0, "%d projetés depuis les postes, %d hors du sol praticable" % [essais, hors])


func _eteint() -> void:
	print("-- Éteint --")
	await _vider()
	Catalogue.forcer_systeme("mise_a_terre", false)
	var e := _poser(Vector3(0, 0, 10))
	await _images(5)
	var depart := e.global_position
	_bombe(depart - AVANT)
	await _secondes(0.6)
	_verifier(_a_plat(e.global_position, depart) > 6.5 and e.personnage.obtenir_pv() == VIE
		and ControlesEnnemi.de(e).get_node_or_null("MiseATerre") == null, "repoussé debout, sans mal, comme avant")
	Catalogue.forcer_systeme("mise_a_terre", true)
	for carte in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(not MiseATerre.actif(), "carte « %s » : éteint" % carte)
