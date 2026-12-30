extends "res://scripts/test_elfe.gd"
## =============================================================================
## test_rebond_du_pique.gd — Après le piqué, l'elfe rebondit et on le dirige
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rebond_du_pique.gd
## Tout de suite, sans appuyer, droit en l'air ou là où l'on court, au-dessus d'une foule
## qui frappe pour de vrai. Puis les murs, un toit, la porte du château, le vide, Cethiel et
## ce qui l'interrompt. La base vient de test_elfe.gd.

const COTES := {"avancer": Vector3(0.0, 0.0, 1.0), "reculer": Vector3(0.0, 0.0, -1.0),
	"pas_gauche": Vector3(1.0, 0.0, 0.0), "pas_droite": Vector3(-1.0, 0.0, 0.0)}


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_equiper_l_elfe()
	await _tout_droit()
	await _on_le_dirige()
	await _il_ne_coute_rien()
	await _il_sort_de_la_foule()
	await _il_retombe_dans_la_foule()
	await _mur_toit_et_vide()
	await _sous_la_porte()
	await _ce_qui_l_interrompt()
	await _contre_cethiel()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _equiper_l_elfe() -> void:
	_s_equiper({"arme": "arc", "torse": "cape_elfe", "bouclier": "", "casque": ""})


# Pique, puis suit le rebond jusqu'au sol. [param a_chaque_image] reçoit les secondes depuis
# le choc. « haut » se compte depuis l'endroit du choc, « trajet » aussi, à plat ; « au_dessus »
# est le temps passé à plus de 2 m, hors d'atteinte d'une épée.
func _rebondir(depuis := "sol", a_chaque_image := Callable()) -> Dictionary:
	var piquer := await _piquer(depuis)
	var choc := _joueur.global_position
	var vu := {"attente": INF, "haut": 0.0, "au_dessus": 0.0, "secondes": 0.0, "monte_s": 0.0, "coups": 0, "coups_en_montant": 0, "force": piquer["force"]}
	var pv := _pv()
	while vu["secondes"] < 4.0:
		if a_chaque_image.is_valid():
			a_chaque_image.call(vu["secondes"])
		await physics_frame
		vu["secondes"] += 1.0 / 60.0
		var hauteur := _joueur.global_position.y - choc.y
		if hauteur > 0.05 and vu["attente"] == INF:
			vu["attente"] = vu["secondes"]
		if hauteur > vu["haut"]:
			vu["haut"] = hauteur
			vu["monte_s"] = vu["secondes"]
		vu["au_dessus"] += 1.0 / 60.0 if hauteur > 2.0 else 0.0
		if _pv() < pv:
			vu["coups"] += 1
			vu["coups_en_montant"] += int(_joueur.velocity.y > 0.0)
		pv = _pv()
		if vu["secondes"] > 0.15 and _joueur.is_on_floor():
			break
	vu["trajet"] = (_joueur.global_position - choc) * Vector3(1.0, 0.0, 1.0)
	return vu


# Tout est rentré dans l'ordre : au sol, il marche, et la foule est solide.
func _tout_est_fini() -> bool:
	await _temps(0.1)
	return _joueur.is_on_floor() and _joueur.is_physics_processing() and not _combat.en_bond() and _pouvoirs._traverses.is_empty() \
		and _joueur.chute_max == 0.0


func _tout_droit() -> void:
	print("\n-- Sans rien toucher : tout de suite, tout droit --")
	for depuis in ["sol", "bond"]:
		await _preparer()
		await _poser(Vector3(0.0, 0.0, 1.8))
		var vu := await _rebondir(depuis)
		_verifier(vu["attente"] <= 0.05, "%s : il repart %.2f s après le choc" % [depuis, vu["attente"]])
		_verifier(absf(vu["haut"] - 4.0) < 0.3 and vu["trajet"].length() < 0.1, "%s : %.1f m de haut, tout droit (%.2f m à plat)" % [depuis, vu["haut"], vu["trajet"].length()])
		_verifier(vu["au_dessus"] > 0.8 and vu["secondes"] < 1.5, "%s : %.2f s hors d'atteinte, %.2f s en tout" % [depuis, vu["au_dessus"], vu["secondes"]])
		_verifier(await _tout_est_fini(), "%s : puis tout est comme avant" % depuis)


func _on_le_dirige() -> void:
	print("\n-- Les touches de déplacement le dirigent --")
	for touche: String in COTES:
		await _preparer()
		var vu := await _rebondir("sol", func(secondes: float) -> void:
			if secondes == 0.0:
				Input.action_press(touche))
		Input.action_release(touche)
		_verifier(vu["trajet"].length() > 5.0 and vu["trajet"].normalized().dot(COTES[touche]) > 0.98, "%s : %.1f m de ce côté" % [touche, vu["trajet"].length()])
	await _preparer()
	var vu := await _rebondir("sol", func(secondes: float) -> void:
		if secondes == 0.0:
			Input.action_press("pas_gauche")
		elif secondes > 0.6:
			Input.action_release("pas_gauche"))
	_verifier(vu["trajet"].length() > 5.0 and vu["trajet"].length() < 10.0, "relâchée en l'air, il s'arrête d'avancer (%.1f m)" % vu["trajet"].length())


func _il_ne_coute_rien() -> void:
	print("\n-- Ni le bond, ni l'esquive, ni le saut en l'air --")
	await _preparer()
	await _rebondir()
	_verifier(_combat.recharge_restante("bond") == 0.0 and _combat.recharge_restante("esquive") == 0.0, "le bond et l'esquive restent prêts")
	for id in ["bond", "esquive"]:
		await _preparer()
		await _piquer()
		await _temps(0.2)
		var parti: bool = _combat.lancer_case(_barre().find(id))
		var haut := 0.0
		for i in 90:
			await physics_frame
			haut = maxf(haut, _joueur.global_position.y - PLAINE.y)
		_verifier(parti and (id == "bond") == (haut > 8.0), "%s part en plein rebond (%.1f m de haut)" % [id, haut])
	await _preparer()
	_joueur._sauts_en_air = 0
	await _piquer()
	await _temps(0.5)
	var avant := _joueur.velocity.y
	Input.action_press("sauter")
	await _temps(0.05)
	Input.action_release("sauter")
	_verifier(_joueur.velocity.y > avant + 3.0, "Espace le relance en l'air (%.1f puis %.1f m/s)" % [avant, _joueur.velocity.y])
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 6.0))
	await _piquer()
	await _temps(0.1)
	_verifier(_combat.lancer_case(0), "l'arc tire pendant qu'il monte")
	_verifier(is_equal_approx(_pouvoirs.allure_de_recharge("tir_puissant"), 1.0), "sans la cadence doublée du bond")
	await _temps(1.1)
	_verifier(not _combat.plane(), "ni sa descente lente")


# De vrais guerriers, serrés autour de lui, qui frappent. Rien ne le blesse d'ici là.
func _entourer(combien: int) -> void:
	_donnees.personnage.invulnerable = true
	for i in combien:
		await _poser(Vector3(1.2 + 0.09 * i, 0.0, 0.0).rotated(Vector3.UP, i * 2.4), 900000, false)
	await _temps(1.5)


func _au_plus_pres() -> float:
	return _ennemis.map(func(e: Node3D) -> float: return e.distance_bord(_joueur.global_position)).min()


func _il_sort_de_la_foule() -> void:
	print("\n-- Au milieu de 40 guerriers qui frappent --")
	var montees := []
	var sorties := []
	for essai in 3:
		await _preparer()
		await _entourer(40)
		_donnees.personnage.invulnerable = false
		_donnees.personnage.restaurer_tout()
		var vu := await _rebondir("bond", func(secondes: float) -> void:
			if secondes == 0.0:
				Input.action_press("avancer"))
		sorties.append(snappedf(_au_plus_pres(), 0.1))
		Input.action_release("avancer")
		montees.append(vu["coups_en_montant"])
		_verifier(vu["haut"] > 3.7 and _combat.est_vivant(), "essai %d : %.1f m de haut, %.1f m plus loin, %d coup(s) reçu(s) depuis le choc, %d %% de vie" % [
			essai + 1, vu["haut"], vu["trajet"].length(), vu["coups"], 100.0 * _pv() / _donnees.personnage.obtenir_pv_max()])
	_verifier(montees.min() == 0, "aucun coup garanti pendant la montée %s" % [montees])
	_verifier(sorties.min() > 2.0, "il retombe hors de portée du plus proche %s m" % [sorties])


func _il_retombe_dans_la_foule() -> void:
	await _preparer()
	await _entourer(40)
	await _rebondir("bond")
	await _temps(0.5)
	_verifier(_pouvoirs._hauteur_sous_les_pieds() < 0.6 and _pouvoirs._traverses.is_empty(), "sans rien toucher, il retombe au milieu d'eux, pas sur leurs têtes")
	_donnees.personnage.invulnerable = false


func _boite(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var boite := StaticBody3D.new()
	boite.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	boite.add_child(forme)
	current_scene.add_child(boite)
	boite.global_position = centre
	return boite


func _mur_toit_et_vide() -> void:
	print("\n-- Un mur, un toit, le vide --")
	await _preparer()
	var decor := _dresser_un_mur(3.0)
	await _temps(0.1)
	Input.action_press("avancer")
	await _rebondir()
	Input.action_release("avancer")
	_verifier(_joueur.global_position.z < PLAINE.z + 2.8 and await _tout_est_fini(), "un mur : il reste devant")
	decor.free()

	await _preparer()
	decor = _boite(_joueur.global_position + Vector3(0.0, 3.6, 0.0), Vector3(12.0, 0.4, 12.0))
	await _temps(0.1)
	var vu := await _rebondir()
	_verifier(vu["haut"] < 3.0 and vu["secondes"] < 1.2 and await _tout_est_fini(), "un toit bas : il s'y cogne et retombe (%.1f m, %.2f s)" % [vu["haut"], vu["secondes"]])
	decor.free()

	await _preparer()
	decor = _boite(PLAINE + Vector3(0.0, 30.0, 0.0), Vector3(14.0, 1.0, 14.0))
	_joueur.global_position = PLAINE + Vector3(0.0, 30.6, 0.0)
	await _temps(0.3)
	await _piquer()
	var perche := _joueur.global_position.y
	Input.action_press("avancer")
	for i in 400:
		await physics_frame
		if i > 10 and _joueur.is_on_floor():
			break
	Input.action_release("avancer")
	_verifier(perche > PLAINE.y + 29.0 and _joueur.global_position.y < PLAINE.y + 5.0 and await _tout_est_fini(), "au bord du vide : il tombe comme après un saut, jusqu'en bas (%.1f puis %.1f m)" % [perche - PLAINE.y, _joueur.global_position.y - PLAINE.y])
	decor.free()


# La herse laisse passer le héros, le haut de la porte non : il traverse, sans finir dessus
# ni dans les murs.
func _sous_la_porte() -> void:
	print("\n-- Sous la porte du château --")
	var herse: Node3D = current_scene.find_child("Herse", true, false)
	_verifier(herse != null, "la herse est là")
	if herse == null:
		return
	var fautes := []
	for baissee in [false, true]:
		herse.call("_baisser" if baissee else "_lever")
		await _temps(2.5)
		for cote in [-1.0, 1.0]:
			for recul in [0.5, 2.5]:
				await _preparer()
				_joueur.cap = -cote * PI / 2.0
				_joueur.global_position = herse.global_position + Vector3(cote * recul, 0.3, 0.0)
				await _temps(0.4)
				Input.action_press("avancer")
				var vu := await _rebondir()
				Input.action_release("avancer")
				var fini: bool = await _tout_est_fini()
				if not fini or herse.dehors(_joueur.global_position) == (cote < 0.0) or absf(_joueur.global_position.y - herse.global_position.y) > 1.5:
					fautes.append("baissée %s, à %.1f m : fini %s, %s, monté de %.1f m" % [baissee, cote * recul, fini, _joueur.global_position - herse.global_position, vu["haut"]])
	herse._lever()
	_verifier(fautes.is_empty(), "il la traverse et finit au sol de l'autre côté %s" % [fautes])


func _ce_qui_l_interrompt() -> void:
	print("\n-- Ce qui l'interrompt en plein rebond --")
	var fautes := []
	for coupure in [["étourdi", func() -> void: Etourdissement.appliquer(_joueur, 0.5)], ["tenue changée", func() -> void: _s_equiper({"torse": "cuirasse"})],
			["arme changée", func() -> void: _s_equiper({"arme": "epee"})], ["tremplin", func() -> void: _joueur.get_node("VolPlane").decoller()],
			["emmené ailleurs", func() -> void: _joueur.global_position += Vector3(20.0, 0.0, 0.0)]]:
		_equiper_l_elfe()
		await _preparer()
		await _piquer()
		await _temps(0.3)
		var en_l_air: bool = _joueur.global_position.y > PLAINE.y + 1.5 and _combat.en_bond()
		coupure[1].call()
		await _temps(0.3)
		_joueur.get_node("VolPlane").arreter()
		for i in 900:
			await physics_frame
			if _joueur.is_on_floor():
				break
		if not en_l_air or not await _tout_est_fini():
			fautes.append("%s (en l'air %s)" % [coupure[0], en_l_air])
	_verifier(fautes.is_empty(), "étourdi, tenue ou arme changée, tremplin, emmené ailleurs : il retombe et tout est comme avant %s" % [fautes])
	_equiper_l_elfe()


func _contre_cethiel() -> void:
	print("\n-- Contre Cethiel --")
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	await _temps(1.0)
	_donnees.personnage.invulnerable = true
	await _preparer()
	var boss: Node3D = get_first_node_in_group("boss")
	for quoi in ["set_physics_process", "set_process"]:
		boss.propagate_call(quoi, [false])
	for touche in ["", "avancer", "reculer"]:
		_combat._recharges.clear()
		_joueur.global_position = boss.global_position + Vector3(0.0, 0.5, -7.5)
		_joueur.cap = 0.0
		_joueur.get_node("Ciblage").choisir(boss)
		await _temps(0.5)
		var vu := await _rebondir("bond", func(secondes: float) -> void:
			if touche != "" and secondes == 0.0:
				Input.action_press(touche))
		if touche != "":
			Input.action_release(touche)
		await _temps(1.0)
		_verifier(vu["haut"] > 1.0 and _joueur.is_physics_processing() and not _combat.en_bond(), "%s : il rebondit contre elle (%.1f m) et rien ne reste coincé (à %.1f m de son flanc)" % [
			touche if touche != "" else "sans rien toucher", vu["haut"], boss.distance_bord(_joueur.global_position)])
	boss.personnage.definir_pv(boss.pv_max)
	_donnees.personnage.invulnerable = false
	await _preparer()
	await _piquer()
	await _temps(0.3)
	_combat.tuer(true)
	await _temps(0.2)
	_verifier(not _combat.est_vivant() and _joueur.is_physics_processing(), "mort en plein rebond : il tombe, sans plus")
