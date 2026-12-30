extends "res://scripts/test_dragon_machoire.gd"
## =============================================================================
## test_dragon_feu.gd — Le souffle et les boules de feu du dragon posé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_feu.gd
## Toujours dans le même ordre, jamais deux à la fois. Le reste de la règle (sortir à
## temps de chaque zone) est calculé pour toutes les attaques par test_dragon_machoire.gd.

var _vues := []          # [attaque, image où la zone paraît, image où elle a fini]
var _images_vues := 0
var _ensemble := 0       # images où deux attaques menacent
var _suivie := ""


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.personnage.definir_niveau(NIVEAU)
	await _images(120)
	if await _le_dragon_est_pose():
		_les_ponts_sont_ouverts("/dragon")
		await _toujours_le_meme_ordre()
		await _il_souffle()
		await _il_crache()
		for genre: String in ["souffle", "boules"]:
			_genre = genre
			await _la_zone_dessinee_est_celle_qui_touche()
			await _on_sort_du_feu()
			await _une_attaque_ne_tue_pas()
		await _tue_dans_son_feu()
		await _tomber_dans_le_feu()
		await _quitter_dans_le_feu()
		await _mourir_dans_le_feu()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _frappe() -> bool:
	return _attaque.etat == _attaque.Etat.FRAPPE


func _fiche(genre := _genre) -> Dictionary:
	return _attaque.reglages["attaques"][genre]


# Note chaque attaque du dragon pendant [param images], le héros toujours à la même place
# par rapport à lui.
func _regarder(images: int, place: Callable) -> Array:
	await _attendre(func() -> bool: return _attaque.etat == _attaque.Etat.FATIGUE, 900)
	await _attendre(func() -> bool: return _attaque.etat == _attaque.Etat.VEILLE, 300)
	_attaque.prochaine = 0
	var vues := []
	var avant: int = _attaque.etat
	for i in images:
		if _attaque.etat == _attaque.Etat.VEILLE:
			_corps.global_position = place.call()
			_corps.velocity = Vector3.ZERO
		await _images(1)
		if _attaque.etat != avant:
			if _attaque.etat == _attaque.Etat.ANNONCE:
				vues.append([_attaque.genre, i, -1])
			if _attaque.etat == _attaque.Etat.VEILLE and not vues.is_empty():
				vues[-1][2] = i
			avant = _attaque.etat
		if (_attaque.etat in [_attaque.Etat.VEILLE, _attaque.Etat.FATIGUE]) != _attaque.zones.is_empty():
			_ensemble += 1
	return vues


func _toujours_le_meme_ordre() -> void:
	print("\n-- Toujours dans le même ordre --")
	var pres := await _regarder(2600, func() -> Vector3: return _devant(10.0))
	var noms := pres.map(func(v: Array) -> String: return v[0])
	_verifier(noms.size() >= 5 and noms.slice(0, 5) == ["machoire", "souffle", "boules", "machoire", "souffle"], "devant sa gueule : %s" % [noms])
	var pauses := []
	for i in range(1, pres.size()):
		pauses.append(snappedf((pres[i][1] - pres[i - 1][2]) / 60.0, 0.01))
	_verifier(pauses.all(func(s: float) -> bool: return absf(s - float(_attaque.reglages["repos_s"])) < 0.05), "entre la fin d'une attaque et la zone suivante, toujours %.1f s %s" % [_attaque.reglages["repos_s"], pauses])
	noms = (await _regarder(1900, func() -> Vector3: return _devant(16.0))).map(func(v: Array) -> String: return v[0])
	_verifier(noms.size() >= 3 and noms.slice(0, 3) == ["souffle", "boules", "souffle"], "devant lui, mais loin : %s" % [noms])
	noms = (await _regarder(1200, func() -> Vector3: return _devant(4.0))).map(func(v: Array) -> String: return v[0])
	_verifier(noms.size() >= 2 and noms.all(func(n: String) -> bool: return n == "boules"), "sous son cou, où ni sa gueule ni son souffle n'arrivent : %s" % [noms])
	_verifier(_ensemble == 0, "une zone n'est là que pendant son attaque, et jamais deux attaques à la fois")


func _il_souffle() -> void:
	print("\n-- Le souffle --")
	_genre = "souffle"
	var fiche := _fiche()
	_verifier(await _attirer(15.0) and _attaque.genre == "souffle", "le héros plus loin devant lui, il annonce son souffle")
	var cap: float = _combat.ile.cap()
	var images := 0
	var haut := 0.0
	await _poser(_devant(-12.0))
	while _annonce() and images < 400:
		haut = maxf(haut, _museau().y - _sommet().y)
		await _images(1)
		images += 1
	_verifier(absf((images + 4) / 60.0 - float(fiche["annonce_s"])) < 0.06, "la zone paraît %.1f s avant le feu" % fiche["annonce_s"])
	_verifier(haut > 7.0 and _museau().y - _sommet().y < 5.0, "il recule la tête à %.1f m, puis la jette en avant (%.1f m)" % [haut, _museau().y - _sommet().y])
	_verifier(_frappe() and _attaque.find_children("Souffle", "CPUParticles3D", true, false).size() == 1 and not _zones_au_sol().is_empty(), "le feu sort, la zone reste rouge")
	images = 0
	while _frappe() and images < 400:
		await _images(1)
		images += 1
	_verifier(absf(images / 60.0 - float(fiche["dure_s"])) < 0.05 and _fatigue() and _zones_au_sol().is_empty(), "%.1f s plus tard, le feu et la zone s'éteignent, et il est fatigué" % (images / 60.0))
	_verifier(_tourne(cap) < 0.01, "il n'a pas tourné, le héros parti derrière lui")
	# Il brûle tant qu'on le voit : y entrer coûte autant que d'y rester.
	await _attirer(15.0)
	await _poser(_devant(-12.0))
	await _attendre(_frappe, 200)
	await _images(roundi(float(fiche["dure_s"]) * 30.0))
	var pv: int = _joueur.personnage.obtenir_pv()
	_corps.global_position = _devant(15.0) + Vector3.UP * 0.1
	await _images(4, true)
	_verifier(pv - _joueur.personnage.obtenir_pv() > 0, "entrer dans le feu brûle aussi (%d points de vie)" % (pv - _joueur.personnage.obtenir_pv()))
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
	await _attendre(_fatigue, 200)


func _il_crache() -> void:
	print("\n-- Les boules de feu --")
	_genre = "boules"
	var fiche := _fiche()
	_verifier(await _attirer(4.0) and _attaque.genre == "boules" and _attaque.zones.size() == int(fiche["nombre"]), "%d ronds d'un coup" % _attaque.zones.size())
	var milieux: Array = _attaque.zones.map(_milieu)
	_verifier(milieux[0].distance_to(_a_plat(_corps.global_position)) < 0.2, "le premier sous le héros")
	var rayon := float(fiche["rayon_m"])
	_verifier(_attaque.zones.all(func(tour: PackedVector2Array) -> bool:
		return absf(tour[0].distance_to(_milieu(tour)) - rayon) < 0.01), "de %.0f m de rayon" % rayon)
	var images := 0
	var boules := 0
	while _annonce() and images < 400:
		boules = maxi(boules, _boules_en_l_air())
		await _images(1)
		images += 1
	_verifier(absf(images / 60.0 - float(fiche["annonce_s"])) < 0.06, "la première tombe %.1f s après" % (images / 60.0))
	_verifier(boules >= 3, "on voit les boules monter, puis tomber (%d à la fois)" % boules)
	var chutes := []
	var reste: int = _attaque.zones.size()
	images = 0
	while _frappe() and images < 400:
		await _images(1)
		images += 1
		if _attaque.zones.size() < reste:
			reste = _attaque.zones.size()
			chutes.append(snappedf(images / 60.0, 0.01))
	_verifier(chutes.size() == int(fiche["nombre"]) - 1 and range(chutes.size()).all(func(i: int) -> bool: return absf(chutes[i] - (i + 1) * float(fiche["entre_s"])) < 0.05),
		"puis une toutes les %.1f s %s" % [fiche["entre_s"], chutes])
	_verifier(_fatigue() and _zones_au_sol().is_empty(), "la dernière tombée, plus rien n'est rouge")
	await _images(90)
	_verifier(_boules_en_l_air() == 0, "et plus aucune boule en l'air")
	# Beaucoup de tirages, du ventre du dragon au ras du vide : toujours cinq, sur l'île, un sous le héros.
	var rates := []
	for i in 300:
		_corps.global_position = _sommet() + Vector3(21.5 * sqrt((i + 1) / 300.0), 0.1, 0.0).rotated(Vector3.UP, i * 2.4)
		var ronds: Array = _attaque.tours("boules")
		var centres := ronds.map(_milieu)
		if ronds.size() != int(fiche["nombre"]) or not _attaque.dans([ronds[0]] as Array[PackedVector2Array], _corps.global_position):
			rates.append("rond manquant en %s" % _corps.global_position)
		for a in centres.size():
			if centres[a].distance_to(_a_plat(_sommet())) > _iles.positions[-1].w - rayon + 0.01:
				rates.append("rond dans le vide")
			for b in a:
				if centres[a].distance_to(centres[b]) < float(fiche["ecart_min_m"]) - 0.01:
					rates.append("ronds l'un sur l'autre")
	_verifier(rates.is_empty(), "300 tirages sur toute l'île : cinq ronds bien séparés, entiers sur l'île %s" % [rates.slice(0, 3)])


func _milieu(tour: PackedVector2Array) -> Vector2:
	var milieu := Vector2.ZERO
	for point in tour:
		milieu += point / tour.size()
	return milieu


func _boules_en_l_air() -> int:
	return get_nodes_in_group("boules_dragon").filter(func(b: Node) -> bool: return not b.is_queued_for_deletion()).size()


# Le héros part REACTION_S après la zone, avec les vraies touches, du pire endroit.
func _on_sort_du_feu() -> void:
	var milieu := _a_plat(_sommet())
	var rayon: float = _iles.positions[-1].w - BORD
	var rates := []
	var marges := []
	for essai in 4:
		await _attirer([10.0, 14.0, 17.0, 20.0][essai] if _genre == "souffle" else [4.0, 10.0, 16.0, 21.0][essai])
		var pv: int = _joueur.personnage.obtenir_pv()
		var pire := _pire_sortie(_attaque.zones, milieu, rayon)
		await _poser(Vector3(pire[1].x, _sommet().y, pire[1].y))
		await _images(roundi(REACTION_S * 60.0) - 4, true)
		var sortie := _sortie(_attaque.zones, _a_plat(_corps.global_position), milieu, rayon)
		_corps.cap = atan2(sortie.y, sortie.z)
		Input.action_press("avancer")
		var libre := -1.0
		while _annonce():
			await _images(1, true)
			if libre < 0.0 and not _attaque.menace(_corps.global_position):
				libre = _attaque.reste()
				Input.action_release("avancer")
		Input.action_release("avancer")
		marges.append(snappedf(libre, 0.01))
		while _frappe():
			await _images(1, true)
		if _joueur.personnage.obtenir_pv() < pv or libre < 0.0:
			rates.append(pire[1])
	_verifier(rates.is_empty(), "%s : parti %.1f s après la zone, du pire endroit, il est dehors %s s avant le feu %s" % [_genre, REACTION_S, marges, rates])


# Le héros ne bouge pas : ce qu'une attaque entière lui prend.
func _une_attaque_ne_tue_pas() -> void:
	var voulue := float(_fiche()["part_de_vie"])
	for style: String in STYLES:
		current_scene.get_node("CommandesStyles").style(PackedStringArray(style.split(" ")))
		await _images(30)
		_coups.clear()
		var perdue := await _part_de_l_attaque()
		_verifier(absf(perdue - voulue) < 0.01 and _coups.size() == 1, "%s, %s : %.1f %% en un seul coup" % [_genre, style, perdue * 100.0])
		_verifier(_corps.get_node("CombatJoueur").derniere_attaque == "%s du dragon vert" % _fiche()["nom"], "et on sait lequel : « %s »" % _corps.get_node("CombatJoueur").derniere_attaque)
	_ev.memoire.manche = 70
	var forte := await _part_de_l_attaque()
	_verifier(_combat.force >= 2.0 and absf(forte - 0.45) < 0.01, "à la vague 70 : %.1f %%, jamais plus de 45" % (forte * 100.0))
	_ev.memoire.manche = 10
	if _genre == "boules":
		# Il court d'un rond à l'autre, exprès sous chaque boule.
		_coups.clear()
		var toutes := await _part_de_l_attaque(true)
		_verifier(absf(toutes - 0.45) < 0.01 and _coups.size() == 2, "sous chacune des cinq boules : %.1f %% en tout %s" % [toutes * 100.0, _coups])
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())


func _part_de_l_attaque(sous_chaque_boule := false) -> float:
	await _attirer(4.0 if _genre == "boules" else 14.0)
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
	var pv: int = _joueur.personnage.obtenir_pv()
	while _annonce() or _frappe():
		if sous_chaque_boule and not _attaque.zones.is_empty():
			var ou := _milieu(_attaque.zones[0])
			_corps.global_position = Vector3(ou.x, _sommet().y + 0.05, ou.y)
		await _images(1, true)
	await _images(2, true)
	return float(pv - _joueur.personnage.obtenir_pv()) / _joueur.personnage.obtenir_pv_max()


# Le dernier coup du héros arrive pendant que ça brûle ou que ça tombe.
func _tue_dans_son_feu() -> void:
	print("\n-- Tué pendant son feu --")
	for cas: Array in [["souffle", 14.0], ["boules", 4.0]]:
		_genre = cas[0]
		await _attirer(cas[1])
		_corps.global_position = _devant(-14.0) + Vector3.UP * 0.1
		await _attendre(_frappe, 300)
		var ou := _milieu(_attaque.zones[-1])
		_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		var pv: int = _joueur.personnage.obtenir_pv()
		_combat.cible.subir_degats(_combat.cible.personnage.obtenir_pv_max())
		_corps.global_position = Vector3(ou.x, _sommet().y + 0.1, ou.y)
		await _images(2, true)
		_verifier(_attaque.zones.is_empty() and _zones_au_sol().is_empty() and _boules_en_l_air() == 0, "%s : tout s'éteint avec lui" % cas[0])
		await _images(150, true)
		_verifier(_joueur.personnage.obtenir_pv() >= pv, "et le héros, au milieu, n'a rien (%d points de vie, puis %d)" % [pv, _joueur.personnage.obtenir_pv()])
		_joueur.personnage.definir_niveau(NIVEAU)  # la victoire en donne
		Engine.physics_ticks_per_second = 480  # comme un jeu qui rame : huit pas par image
		await _commande_dragon()
		Engine.physics_ticks_per_second = 60
		_les_ponts_sont_ouverts("/dragon après une victoire, quand le jeu rame")
		await _le_dragon_est_pose()


# Tombé pendant une attaque, il remonte toutes les îles : ni feu, ni boule, ni piqué.
func _tomber_dans_le_feu() -> void:
	print("\n-- Tomber de l'île pendant son attaque --")
	_combat.cible.subir_degats(roundi(_combat.cible.personnage.obtenir_pv_max() * 0.2))
	var part: float = _combat.part_de_vie()
	for cas: Array in [["souffle", 14.0, "annonce"], ["souffle", 14.0, "feu"], ["boules", 4.0, "annonce"], ["boules", 4.0, "feu"]]:
		_genre = cas[0]
		await _attirer(cas[1])
		if cas[2] == "feu":
			_corps.global_position = _devant(-14.0) + Vector3.UP * 0.1
			await _attendre(_frappe, 300)
			await _images(6)
		else:
			await _images(70)
		_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		var pv: int = _joueur.personnage.obtenir_pv()
		await _poser(_iles.to_global(_iles.trajets[0][0]) + Vector3(-6.0, 3.0, 0.0))
		await _images(2, true)
		_verifier(_zones_au_sol().is_empty() and _attaque.zones.is_empty() and _boules_en_l_air() == 0
			and _attaque.find_children("Souffle", "CPUParticles3D", true, false).is_empty(), "%s, %s : tout s'éteint avec sa chute" % [cas[0], cas[2]])
		await _images(120, true)
		_verifier(_joueur.personnage.obtenir_pv() == pv, "et il n'a rien")
	await _une_vraie_chute()
	_les_ponts_sont_ouverts("tombé après /dragon")
	var vie: int = _joueur.personnage.obtenir_pv()
	var pire := vie
	var attaques: Node = _combat._attaques
	var ciel := 0
	var ponts := 0
	for trajet: PackedVector3Array in _iles.trajets:
		for k in 5:
			var point: Vector3 = _iles.to_global(trajet[mini(k * trajet.size() / 5, trajet.size() - 1)])
			if _combat.ile.sur_l_ile(point):
				continue  # le bout du dernier pont : il est arrivé
			ponts += 1
			await _poser(point + Vector3.UP * 0.4)
			for i in 90:
				await _images(1, true)
				pire = mini(pire, _joueur.personnage.obtenir_pv())
				if attaques.phase != attaques.Phase.REPOS or not _attaque.zones.is_empty():
					ciel += 1
	_verifier(pire == vie and ciel == 0 and _iles.get_node("Gardiens").gardien == null, "%.0f s sur les ponts : rien ne l'attaque, rien ne le blesse (%d points de vie perdus, %s)" % [ponts * 1.5, vie - pire, _corps.get_node("CombatJoueur").derniere_attaque if pire < vie else "rien"])
	_verifier(absf(_combat.part_de_vie() - part) < 0.001 and not _combat.cible.touchable, "le dragon garde ses blessures (%.0f %%), et on ne le blesse pas d'en bas" % (part * 100.0))
	_genre = "souffle"
	_corps.global_position = _devant(14.0) + Vector3.UP * 0.1
	var images := 0
	while not _annonce() and images < 600:
		await _images(1)
		images += 1
	_verifier(absf(images / 60.0 - float(_attaque.reglages["premiere_s"])) < 0.1, "de retour, il a %.1f s avant l'attaque suivante" % (images / 60.0))


# /dragon bat aussi les gardiens : tombé pendant un essai, il n'a plus qu'à courir.
func _les_ponts_sont_ouverts(quand: String) -> void:
	var gardiens: Node = _iles.get_node("Gardiens")
	var fermes: Array = gardiens.barrieres.keys().filter(func(ile: int) -> bool:
		return not gardiens.gagnees.has(ile) or gardiens.barrieres[ile].any(func(barriere: Node) -> bool: return barriere.fermee))
	_verifier(not gardiens.barrieres.is_empty() and fermes.is_empty(),
		"%s : %d gardiens sur %d battus, leurs ponts ouverts" % [quand, gardiens.barrieres.size() - fermes.size(), gardiens.barrieres.size()])


# Il court dans le vide pendant que les boules tombent : il atterrit vivant, sans rien perdre.
func _une_vraie_chute() -> void:
	_genre = "boules"
	await _attirer(18.0)
	await _attendre(_frappe, 300)
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
	_corps.global_position = _devant(24.5) + Vector3.UP * 0.2
	_corps.velocity = Vector3.ZERO
	var images := 0
	var pire: int = _joueur.personnage.obtenir_pv()
	while images < 900 and not (images > 30 and _corps.is_on_floor()):
		await _images(1, true)
		pire = mini(pire, _joueur.personnage.obtenir_pv())
		images += 1
	await _images(120, true)
	_verifier(_corps.get_node("CombatJoueur").est_vivant() and mini(pire, _joueur.personnage.obtenir_pv()) == _joueur.personnage.obtenir_pv_max(),
		"il tombe pour de vrai %.1f s, atterrit en %s, et n'a rien perdu (%d sur %d)" % [images / 60.0, _corps.global_position.snappedf(1.0), _joueur.personnage.obtenir_pv(), _joueur.personnage.obtenir_pv_max()])


func _quitter_dans_le_feu() -> void:
	print("\n-- Quitter pendant ses boules de feu --")
	_genre = "boules"
	await _attirer(4.0)
	await _attendre(_frappe, 300)
	await _images(10)
	var part: float = _combat.part_de_vie()
	await _quitter_et_revenir()
	await _attendre(func() -> bool: return _ev.memoire.etat.get("phase", "") == "montee" and _iles.presentes)
	_relire()
	_verifier(_boules_en_l_air() == 0 and _vagues.numero == 10, "la vague 10 reprend, sans boule ni zone oubliée")
	await _poser(_sommet() + Vector3(12.0, 0.0, 0.0))
	_verifier(await _attendre(func() -> bool: return _combat.cible.touchable, 400) and absf(_combat.part_de_vie() - part) < 0.001,
		"il se pose, avec ses blessures d'avant (%.0f %%)" % (100.0 * _combat.part_de_vie()))
	_attaque = _combat.ile.coups
	_verifier(await _attendre(_annonce, 300), "et il attaque de nouveau")


# Presque mort, le héros reste sous une boule : la partie est perdue, et tout est propre.
func _mourir_dans_le_feu() -> void:
	print("\n-- Mourir sous une boule de feu --")
	_genre = "boules"
	await _attirer(4.0)
	_joueur.personnage.definir_pv(roundi(_joueur.personnage.obtenir_pv_max() * 0.2))
	var carte := current_scene
	_joueur.personnage.invulnerable = false
	var mort := false
	for i in 900:
		await physics_frame
		if not mort and not _corps.get_node("CombatJoueur").est_vivant():
			mort = true
			await physics_frame
			await physics_frame
			_verifier(_attaque.zones.is_empty() and _zones_au_sol().is_empty() and _boules_en_l_air() == 0, "il meurt : les quatre autres boules s'effacent")
		if _vagues._ecran != null and _vagues._ecran.est_ouvert():
			break
	_verifier(mort and _vagues._ecran != null and "boule de feu du dragon vert" in _vagues._ecran.texte(), "l'écran de fin dit ce qui l'a tué")
	if _vagues._ecran != null:
		_vagues._ecran._fermer()
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != carte and current_scene.has_node("Vagues"):
			break
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_ev = current_scene.get_node("Essais/EvenementManche")
	await _images(60)
	_verifier(_joueur.assaut.prochaine == 1 and _joueur.personnage.obtenir_niveau() == 1 and not _ev.est_la_manche(), "la partie est perdue : vague 1, niveau 1")
	_verifier(_ev.memoire.etat.is_empty() and not _ev._acteur("dragon_volant").visible and _boules_en_l_air() == 0
		and get_nodes_in_group("annonce_sol").is_empty(), "plus rien ne reste du combat")
