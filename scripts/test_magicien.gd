extends "res://scripts/test_sorts.gd"
## =============================================================================
## test_magicien.gd — Le Baiser de dragon, et la boule de feu en courant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_magicien.gd
## Jeanzantest seulement : les deux autres cartes gardent leur foudre et leur boule.

const BAISER := "baiser_dragon"

var _portee: float:  # celle de la fiche : la changer ne casse pas le contrôle
	get:
		return float(Catalogue.obtenir_capacite(BAISER)["portee"])


func _lancer() -> void:
	_les_autres_cartes()
	await _ouvrir()
	await _au_niveau(10)
	await _style("robe_magicien", "baton")
	await _qui_est_touche()
	await _la_ou_elle_vise()
	await _murs_et_etages()
	await _tout_le_temps()
	await _sonnes()
	await _dragons()
	await _ce_qu_on_voit()
	await _ancienne_partie()
	await _boule_en_courant()
	await _dos_a_la_cible()
	await _les_jambes_courent()
	await _dragon_vert_en_vol()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _les_autres_cartes() -> void:
	print("\n-- Les cartes d'essai et de jeu ne changent pas --")
	var champs := ["effet", "portee", "degats", "delai_recharge", "cout_mana", "incantation_s", "annulee_en_bougeant"]
	var lues := {}
	for carte in ["", "essai"]:
		Catalogue.choisir_reglages(carte)
		for id in ["foudre", "boule_de_feu"]:
			var fiche := Catalogue.obtenir_capacite(id)
			lues["%s %s" % [carte, id]] = champs.map(func(c: String): return fiche.get(c))
		var classes := Catalogue.lister_classes()
		_verifier(not Styles.actif() and not classes.is_empty() and not BAISER in str(classes) and "foudre" in str(Catalogue.obtenir_classe("mj")),
			"carte « %s » : personne n'a le nouveau sort, la foudre est là" % ("de jeu" if carte == "" else "d'essai"))
	Catalogue.choisir_reglages("")
	_verifier(lues == {" foudre": ["eclair", 10.0, 40, 6.0, 35, null, null], " boule_de_feu": ["projectile", 14.0, 30, 5.0, 30, null, null],
		"essai foudre": ["eclair", 40.0, 450, 7.6, 35, 2.0, true], "essai boule_de_feu": ["projectile", 40.0, 270, 7.2, 30, 1.5, true]},
		"mêmes chiffres qu'avant %s" % [lues])


func _force() -> int:
	return _pouvoirs.degats(int(Catalogue.obtenir_capacite(BAISER)["degats"]), Catalogue.obtenir_capacite(BAISER))


func _a_l_angle(degres: float, loin: float) -> Vector3:
	return Vector3(0.0, 0.0, loin).rotated(Vector3.UP, deg_to_rad(degres))


func _qui_est_touche() -> void:
	print("\n-- Le Baiser de dragon : qui est touché --")
	_verifier(_barre() == ["boule_de_feu", BAISER, "teleportation", "rocher_de_feu", "bouclier_magique", "pluie_meteores"], "touche 2, à la place de la foudre %s" % [_barre()])
	_verifier(Styles.niveau_du_sort(BAISER) == 1 and absi(_force() - 300) <= 5, "dès le niveau 1, %d dégâts au niveau 10" % _force())
	await _preparer()
	var places := {"devant": [_a_l_angle(0, 3), true], "au bout": [_a_l_angle(3, _portee - 0.5), true], "au bord": [_a_l_angle(27, 10), true], "collé à gauche": [Vector3(1.2, 0, 0.5), true],
		"collé à droite": [Vector3(-1.2, 0, 0.5), true], "trop loin": [_a_l_angle(-3, _portee + 1.5), false], "à 45 degrés": [_a_l_angle(-45, 8), false], "derrière": [Vector3(0, 0, -1.5), false]}
	var corps := {}
	var coups := {}
	for nom: String in places:
		corps[nom] = await _poser(places[nom][0], 90000)
		coups[nom] = 0
		corps[nom].personnage.pv_change.connect(func(_pv: int, _max: int) -> void: coups[nom] += 1)
	_verifier(_combat.lancer(BAISER), "il part sans cible")
	await _temps(0.8)
	var fautes := places.keys().filter(func(nom: String) -> bool: return _perdu(corps[nom]) != (_force() if places[nom][1] else 0) or coups[nom] > 1)
	_verifier(fautes.is_empty(), "tous ceux de devant, une fois chacun, personne d'autre %s" % [fautes.map(func(n: String) -> String: return "%s : %d" % [n, _perdu(corps[n])])])
	await _preparer()
	_joueur.get_node("CameraPivot").rotation.y = PI + PI / 2.0
	var a_cote := await _poser(Vector3(6.0, 0.0, 0.0), 90000)
	await _temps(0.1)
	_combat.lancer(BAISER)
	await _temps(0.2)
	_verifier(_perdu(a_cote) > 0, "il part là où regarde la caméra, comme le coup brutal et la hache")


# Quatre squelettes en croix autour de [param centre], dans les sens 0, 90, 180 et 270.
func _croix(centre: Vector3, loin := 7.0) -> Array:
	var corps := []
	for i in 4:
		corps.append(await _poser(centre - _joueur.global_position + _a_l_angle(90.0 * i, loin), 90000))
	return corps


# Les sens où quelqu'un a brûlé.
func _brules(corps: Array) -> Array:
	return range(4).filter(func(i: int) -> bool: return _perdu(corps[i]) > 0)


# Tourne comme la souris : clic droit, le héros et la caméra ensemble ; clic gauche, la caméra seule.
func _tourner(degres: float, avec_le_heros := true) -> void:
	_joueur.get_node("CameraPivot").tourner(deg_to_rad(degres), 0.0, avec_le_heros)


func _la_ou_elle_vise() -> void:
	print("\n-- Il part là où l'on regarde --")
	var vus := {}
	for touches: Array in [[], ["avancer"], ["reculer"], ["pas_droite"]]:
		var sens := []
		for i in 4:
			await _preparer()
			_tourner(90.0 * i)
			for touche: String in touches:
				Input.action_press(touche)
			await _temps(0.15)
			var corps := await _croix(_joueur.global_position)
			_combat.lancer(BAISER)
			await _temps(0.1)
			for touche: String in touches:
				Input.action_release(touche)
			sens.append(_brules(corps))
		vus[", ".join(touches)] = sens
	_verifier(vus.values().all(func(s: Array) -> bool: return s == [[0], [1], [2], [3]]), "dans les quatre sens, immobile, en courant, en reculant et de côté %s" % [vus])

	await _preparer()
	_tourner(90.0, false)
	await _temps(0.1)
	var croix := await _croix(_joueur.global_position)
	_combat.lancer(BAISER)
	await _temps(0.1)
	var regard := absf(rad_to_deg(angle_difference(_joueur.get_node("Knight").rotation.y, PI / 2.0)))
	_verifier(_brules(croix) == [1] and regard < 5.0, "caméra seule tournée (clic gauche) : il part au centre de l'écran, et le héros s'y tourne %s" % [_brules(croix)])

	for tour in ["à la souris", "au clavier"]:
		for attente in [0.0, 0.1]:
			await _preparer()
			var depart := _joueur.global_position
			var foule := await _croix(depart, 2.0)
			_combat.lancer("teleportation")
			if attente > 0.0:
				await _temps(attente)
			if tour == "à la souris":
				_tourner(180.0)
			else:
				Input.action_press("pivoter_gauche")
				while absf(_joueur.cap) < PI - 0.1:
					await physics_frame
				Input.action_release("pivoter_gauche")
			var devant := await _poser(_joueur.global_position - depart + Vector3(0.0, 0.0, 6.0), 90000)
			var loin := _joueur.global_position.distance_to(depart)
			# Restée sur place, une partie de la foule est juste au-delà des 15 m.
			var a_portee := range(4).filter(func(i: int) -> bool: return _combat._distance(foule[i]) <= _portee)
			_combat.lancer(BAISER)
			await _temps(0.5)
			_verifier(loin > 12.0 and 0 in a_portee and _brules(foule) == a_portee and _perdu(devant) == 0, "téléporté à %.0f m, demi-tour %s, %.1f s après : ceux d'où il vient brûlent, rien de l'autre côté %s" % [loin, tour, attente, _brules(foule)])


func _murs_et_etages() -> void:
	print("\n-- Ni à travers un mur, ni d'un étage à l'autre --")
	await _preparer()
	var ici := _joueur.global_position
	var devant := await _poser(Vector3(-2.0, 0.0, 3.0), 90000)
	var cache := await _poser(Vector3(0.0, 0.0, 8.0), 90000)
	var mur := _mur(ici + Vector3(0.0, 2.0, 5.5), Vector3(12.0, 6.0, 0.5))
	var dalle := _mur(ici + Vector3(0.0, 3.9, -9.0), Vector3(8.0, 0.4, 8.0))
	await _temps(0.1)
	_combat.lancer(BAISER)
	await _temps(0.2)
	_verifier(_perdu(devant) > 0 and _perdu(cache) == 0, "le mur protège celui de derrière (%d, %d)" % [_perdu(devant), _perdu(cache)])
	var en_haut := await _poser(Vector3(0.0, 4.3, -7.0), 90000)
	var dessous := await _poser(Vector3(0.0, 0.0, -7.0), 90000)
	_joueur.get_node("CameraPivot").rotation.y = 0.0
	_combat._recharges.clear()
	await _temps(0.4)
	_combat.lancer(BAISER)
	await _temps(0.2)
	_verifier(en_haut.global_position.y - ici.y > 3.5 and _perdu(en_haut) == 0 and _perdu(dessous) > 0, "à l'étage, rien ; dessous, si (%d, %d)" % [_perdu(en_haut), _perdu(dessous)])
	mur.free()
	dalle.free()


func _tout_le_temps() -> void:
	print("\n-- En courant, en l'air, en préparant une boule, et sans personne --")
	await _preparer()
	var mana: int = _donnees.personnage.obtenir_mana()
	_verifier(_combat.lancer(BAISER) and _donnees.personnage.obtenir_mana() == mana - 25 and is_equal_approx(_combat.recharge_restante(BAISER), 6.0), "personne devant : il part, 25 de mana, 6 s")
	for cas in ["en courant", "en sautant"]:
		await _preparer()
		var cible := await _poser(Vector3(0.0, 0.0, 12.0), 90000)
		Input.action_press("avancer")
		await _temps(0.2)
		if cas == "en sautant":
			Input.action_press("sauter")
			await _temps(0.15)
			Input.action_release("sauter")
		var depart := _joueur.global_position
		var parti: bool = _combat.lancer(BAISER)
		await _temps(0.3)
		Input.action_release("avancer")
		_verifier(parti and _perdu(cible) > 0 and absf(_joueur.global_position.distance_to(depart) - _joueur.vitesse * 0.3) < 0.7 + (1.5 if cas == "en sautant" else 0.0), "%s, sans ralentir (%.1f m en 0,3 s)" % [cas, _joueur.global_position.distance_to(depart)])
	await _preparer()
	_pouvoirs._instantanee_dans = 99.0
	var visee := await _poser(Vector3(0.0, 0.0, 8.0), 90000)
	_joueur.get_node("Ciblage").choisir(visee)
	_combat.lancer("boule_de_feu")
	await _temps(0.2)
	var preparait: bool = _combat.incante()
	var coupe: bool = _combat.lancer(BAISER) and not _combat.incante()
	await _temps(2.5)
	_verifier(preparait and coupe and _perdu(visee) == _force(), "il coupe la préparation de la boule, qui ne part pas (%d)" % _perdu(visee))


func _sonnes() -> void:
	print("\n-- Sonnés 2 secondes, et jamais deux fois la même seconde --")
	await _preparer()
	var ennemi := await _poser(Vector3(0.0, 0.0, 4.0), 90000)
	_combat.lancer(BAISER)
	await _temps(1.9)
	var sonne: bool = ennemi.etat == ennemi.Etat.TOUCHE
	await _temps(0.3)
	_verifier(sonne and ennemi.etat != ennemi.Etat.TOUCHE, "sonné 2 s, puis remis")
	await _preparer()
	ennemi = await _poser(Vector3(0.0, 0.0, 4.0), 90000)
	_combat.lancer("tourbillon")
	await _temps(0.5)
	_combat.lancer(BAISER)
	await _temps(0.1)
	var long: float = ennemi._reaction
	await _temps(2.0)  # le tourbillon se referme
	await _preparer()
	ennemi = await _poser(Vector3(0.0, 0.0, 4.0), 90000)
	ennemi.etourdir(0.5)
	_combat.lancer(BAISER)
	await _temps(0.05)
	_verifier(long > 2.2 and long < 2.6 and ennemi._reaction > 1.85 and ennemi._reaction <= 2.0, "le plus long des deux reste : %.2f s après le tourbillon, %.2f s après un petit coup" % [long, ennemi._reaction])


func _dragons() -> void:
	print("\n-- Cethiel : blessé jusqu'au bord de son corps, jamais sonné --")
	await _preparer()
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	var boss: Node3D = get_first_node_in_group("boss")
	_joueur.get_node("Ciblage").choisir(boss)
	var resultats := {}
	for bord in [_portee - 1.0, _portee + 1.0]:
		boss.global_position = _joueur.global_position + Vector3(0.0, 0.0, 30.0)
		boss.global_position.z -= boss.distance_bord(_joueur.global_position) - bord
		boss.process_mode = Node.PROCESS_MODE_DISABLED
		await _temps(0.1)
		var avant: int = boss.personnage.obtenir_pv()
		var place := boss.global_position
		_combat._recharges.clear()
		_combat.lancer(BAISER)
		await _temps(0.3)
		resultats[bord] = [avant - boss.personnage.obtenir_pv(), boss.global_position.distance_to(place) < 0.01, boss.global_position.distance_to(_joueur.global_position) > _portee]
	var attendu := roundi(_force() * 1.25 * float(Catalogue.obtenir_capacite(BAISER).get("facteur_dragon", 1.0)))
	_verifier(absi(resultats[_portee - 1.0][0] - attendu) <= 1 and resultats[_portee - 1.0][1] and resultats[_portee - 1.0][2] and resultats[_portee + 1.0][0] == 0,
		"son bord à %.0f m : %d pour %d, à %.0f m : %d" % [_portee - 1.0, resultats[_portee - 1.0][0], attendu, _portee + 1.0, resultats[_portee + 1.0][0]])
	_joueur.get_node("Ciblage").choisir(null)
	boss.global_position = Vector3(0.0, -200.0, 0.0)
	await _temps(0.1)


func _ce_qu_on_voit() -> void:
	print("\n-- Ce qu'on voit et ce qu'on lit --")
	await _preparer()
	await _temps(1.0)  # le souffle d'avant s'efface
	var avant := get_node_count()
	_combat.lancer(BAISER)
	await physics_frame
	var flammes := current_scene.get_node("BaiserDeDragon").find_children("*", "CPUParticles3D", true, false)
	var voulue := Color(Catalogue.obtenir_capacite(BAISER)["couleur"])
	_verifier(flammes.size() == 1 and flammes[0].particle_flag_align_y and flammes[0].color_ramp.colors[1].is_equal_approx(voulue) and flammes[0].color_ramp.colors[0].get_luminance() > voulue.get_luminance(),
		"de longues langues de feu, de la teinte écrite dans la fiche, au coeur plus clair")
	var images := _barre().map(func(id: String) -> String: return Catalogue.obtenir_capacite(id)["icone"])
	_verifier(images.count(images[1]) == 1 and ResourceLoader.exists(images[1]), "son image n'est celle d'aucun autre sort : %s" % images[1].get_file())
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "rien ne croit que cette zone vise le héros")
	await _temps(1.5)
	_verifier(get_node_count() <= avant, "tout s'efface (%d, puis %d)" % [avant, get_node_count()])
	var lu: String = current_scene.get_node("Hud").emplacements_sorts[1]._get_tooltip(Vector2.ZERO)
	_verifier(lu.begins_with("Baiser de dragon\n") and ["%s m" % Styles.nombre(_portee), "2 s", "Dégâts : %d" % _force(), "Coût : 25 mana", "Recharge : 6 s"].all(func(m: String) -> bool: return m in lu) and not "{" in lu, "info-bulle : %s" % [lu.split("\n")])
	_verifier("en fuyant" in Styles.explication(Catalogue.obtenir_capacite("boule_de_feu")), "la boule de feu dit qu'elle se prépare en courant")


func _ancienne_partie() -> void:
	print("\n-- Une partie d'avant, niveau 20, avec la foudre --")
	await _au_niveau(20)
	var neuve: Array = _barre()
	var melange := []
	for rangee in [["boule_de_feu", "foudre", "teleportation", "tourbillon", "bouclier_magique", "pluie_meteores"], ["foudre", "teleportation", "boule_de_feu", "tourbillon", "", "pluie_meteores"]]:
		var partie: Dictionary = _donnees.vers_dictionnaire().duplicate(true)
		partie["personnage"]["sorts"] = {"connus": rangee.filter(func(id: String) -> bool: return id != ""), "barre": rangee}
		partie["style"]["sorts_vus"] = ["boule_de_feu", "foudre", "teleportation", "tourbillon", "bouclier_magique", "pluie_meteores"]
		var annonces := []
		var noter := func(nouveaux: Array) -> void: annonces.append_array(nouveaux)
		_donnees.sorts_nouveaux.connect(noter)
		_donnees.charger_dictionnaire(JSON.parse_string(JSON.stringify(partie)))
		await _temps(0.2)
		_donnees.sorts_nouveaux.disconnect(noter)
		melange.append([_barre() == neuve, _donnees.personnage.sorts.connait("foudre"), annonces, _donnees.personnage.obtenir_niveau()])
	_verifier(melange == [[true, false, [BAISER, "rocher_de_feu"], 20], [true, false, [BAISER, "rocher_de_feu"], 20]], "le Baiser prend la touche 2 et le Rocher la 4, rien de perdu ni doublé, annoncé une fois %s" % [melange])
	await _au_niveau(10)
	await _style("cuirasse", "baton")
	await _porter("bouclier", "ecu")
	_verifier(_barre() == ["boule_de_feu", BAISER, "charge", "lancer_hache", "blocage", "pluie_meteores"], "bâton et cuirasse : il vient avec le bâton %s" % [_barre()])
	_donnees.desequiper("bouclier")
	await _style("robe_magicien", "baton")


# Prépare une boule sur [param ou] en tenant ces touches. Rend [secondes avant le
# départ (-1 : jamais), mètres parcourus pendant ce temps, dégâts, la cible].
func _lancer_une_boule(ou: Vector3, touches: Array, coupure := Callable()) -> Array:
	await _preparer()
	_pouvoirs._instantanee_dans = 99.0
	var cible := await _poser(ou, 90000)
	_joueur.get_node("Ciblage").choisir(cible)
	for touche: String in touches:
		Input.action_press(touche)
	await _temps(0.2)
	var parti := [-1]
	var noter := func(_c: Dictionary) -> void: parti[0] = Engine.get_physics_frames()
	_combat.capacite_lancee.connect(noter)
	var debut := Engine.get_physics_frames()
	var place := _joueur.global_position
	_combat.lancer("boule_de_feu")
	var metres := 0.0
	for i in 120:
		await physics_frame
		if i == 10 and coupure.is_valid():
			coupure.call()
		if parti[0] >= 0:
			break
		metres = _a_plat(_joueur.global_position - place)
	for touche: String in touches:
		Input.action_release(touche)
	_combat.capacite_lancee.disconnect(noter)
	await _temps(2.5)
	return [(parti[0] - debut) / 60.0 if parti[0] >= 0 else -1.0, metres, _perdu(cible), cible]


func _boule_en_courant() -> void:
	print("\n-- La boule de feu se prépare en courant --")
	var immobile := await _lancer_une_boule(Vector3(0.0, 0.0, 10.0), [])
	var courant := await _lancer_une_boule(Vector3(8.0, 0.0, 20.0), ["avancer"])
	var saut := await _lancer_une_boule(Vector3(8.0, 0.0, 20.0), ["avancer", "sauter"])
	var boule := Catalogue.obtenir_capacite("boule_de_feu")
	var force: int = _pouvoirs.degats(int(boule["degats"]), boule)
	var prepare := float(boule["incantation_s"])
	_verifier(immobile[0] > 0.8 * prepare and immobile[0] < 0.94 * prepare and is_equal_approx(immobile[0], courant[0]) and is_equal_approx(immobile[0], saut[0]), "même préparation, immobile, en courant, en sautant : %.2f, %.2f, %.2f s" % [immobile[0], courant[0], saut[0]])
	_verifier(immobile[2] == force and courant[2] == immobile[2] and saut[2] == immobile[2], "mêmes dégâts : %d, %d, %d" % [immobile[2], courant[2], saut[2]])
	_verifier(absf(courant[1] - _joueur.vitesse * courant[0]) < 0.6, "il ne ralentit pas : %.1f m en %.2f s, à %.0f m/s" % [courant[1], courant[0], _joueur.vitesse])
	var etourdi := await _lancer_une_boule(Vector3(8.0, 0.0, 20.0), ["avancer"], func() -> void: Etourdissement.appliquer(_joueur, 0.5))
	_verifier(etourdi[0] < 0.0 and etourdi[2] == 0, "étourdi, elle ne part pas")
	await _preparer()
	_pouvoirs._instantanee_dans = 0.0
	var cible := await _poser(Vector3(0.0, 0.0, 10.0), 90000)
	_joueur.get_node("Ciblage").choisir(cible)
	_combat.lancer("boule_de_feu")
	_verifier(not _combat.incante() and is_equal_approx(_pouvoirs._instantanee_dans, Styles.boule_instantanee_s("robe_magicien")), "la boule instantanée de la robe ne change pas")


func _ecart_au_cap() -> float:
	return absf(rad_to_deg(angle_difference(_joueur.get_node("Knight").rotation.y, _joueur.cap)))


func _dos_a_la_cible() -> void:
	print("\n-- Il fuit, sa cible derrière lui --")
	var ecarts := []
	var noter := func() -> void:
		if _combat.incante():
			ecarts.append(_ecart_au_cap())
	physics_frame.connect(noter)
	var fuite := await _lancer_une_boule(Vector3(0.0, 0.0, -8.0), ["avancer"])
	physics_frame.disconnect(noter)
	_verifier(ecarts.size() > 15 and ecarts.max() < 15.0, "il regarde où il court (%.0f degrés au plus)" % (ecarts.max() if not ecarts.is_empty() else 999.0))
	_verifier(fuite[2] > 0, "la boule part quand même derrière lui et touche (%d)" % fuite[2])
	ecarts.clear()
	physics_frame.connect(noter)
	await _lancer_une_boule(Vector3(0.0, 0.0, -8.0), [])
	physics_frame.disconnect(noter)
	_verifier(ecarts.max() > 170.0, "à l'arrêt, il se tourne vers elle, comme avant")


func _les_jambes_courent() -> void:
	print("\n-- Le haut du corps prépare, les jambes courent --")
	var arbre: AnimationTree = _joueur.get_node("ArbreAnimation")
	var squelette: Skeleton3D = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	var pied := squelette.find_bone("foot.l")
	var main := squelette.find_bone("hand.r")
	var vus := {}
	for cas in [["en courant", ["avancer"]], ["à l'arrêt", []]]:
		var pieds := []
		var mains := []
		var geste := [0]
		var noter := func() -> void:
			if _combat.incante():
				pieds.append(squelette.get_bone_global_pose(pied).origin.z)
				mains.append(squelette.get_bone_global_pose(main).origin.y)
				if arbre.active and arbre.get("parameters/action/active"):
					geste[0] += 1
		process_frame.connect(noter)
		await _lancer_une_boule(Vector3(3.0, 0.0, 20.0), cas[1])
		process_frame.disconnect(noter)
		vus[cas[0]] = [snappedf(pieds.max() - pieds.min(), 0.01), snappedf(mains.max() - mains.min(), 0.01), geste[0] > 15]
	_verifier(vus["en courant"][0] > 0.4 and vus["en courant"][2], "ses pieds font de vraies foulées et le geste se voit %s" % [vus])
	_verifier(vus["en courant"][1] > 0.15, "ses mains préparent le sort")
	await _temps(0.5)
	_verifier(arbre.active and not arbre.get("parameters/action/active"), "la boule partie, les bras retombent")
	_combat.interrompre()


func _dragon_vert_en_vol() -> void:
	print("\n-- Le dragon vert, en vol --")
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("dragon_volant", true)
	await _temps(1.0)
	var volant: Node = evenement._acteur("dragon_volant")
	var cible: CharacterBody3D = volant.get_node("Combat").cible
	await _preparer()
	_donnees.personnage.invulnerable = true
	volant.process_mode = Node.PROCESS_MODE_DISABLED
	var perdus := []
	for cas in [["du sol", Vector3(0.0, 9.0, 6.0)], ["en vol, à 10 m", Vector3(0.0, 1.0, 10.0)], ["en vol, à 25 m", Vector3(0.0, 1.0, 25.0)]]:
		if cas[0] != "du sol" and not _joueur.get_node("VolPlane").actif():
			_joueur.get_node("VolPlane").decoller({}, true)
			await _temps(4.0)
		cible.touchable = true
		cible.plancher = 0
		var vers: Vector3 = _pouvoirs.direction_de_coup()
		cible.global_position = _joueur.global_position + vers * (cas[1].z + (cible.rayon_corps if cas[0] != "du sol" else 0.0)) + Vector3.UP * cas[1].y
		var pv: int = cible.personnage.obtenir_pv()
		_combat._recharges.clear()
		_combat._occupe = 0.0
		_combat.lancer(BAISER)
		perdus.append(pv - cible.personnage.obtenir_pv())
		await _temps(0.2)
	_joueur.get_node("VolPlane").arreter()
	_donnees.personnage.invulnerable = false
	_verifier(perdus == [0, roundi(_force() * 1.25), 0], "9 m au-dessus, le sol ne l'atteint pas ; en vol, à 10 m de son corps, si, bonus compté une fois %s" % [perdus])
	await _temps(1.0)
