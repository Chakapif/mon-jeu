extends "res://scripts/test_siege.gd"
## =============================================================================
## test_siege_infernal.gd — Un infernal du siège : par la porte, ou à travers un mur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_infernal.gd
## Carte d'essai, systèmes « chateau_cassable » et « siege » forcés. De vrais infernaux
## marchent dans la carte ; le héros reste à l'abri dans la cour. Code 1 si échec.

const OuvreurDeMurs := preload("res://scripts/ouvreur_de_murs.gd")
const PRES := 14.0  # m : ils partent d'ici devant la porte, pas du bout de la carte
const LOIN := Vector3(76, 0.2, 14)  # dans la cour, à plus de « defendue_m » de chaque porte
const PORTES := {"grande": "GrandePorte", "gauche": "PorteGauche", "droite": "PorteDroite"}

var _chateau: Node3D
var _de_base: Dictionary


func _tout_tester() -> void:
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	_personnage = root.get_node("Joueur").personnage
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("chateau_cassable", true)
	Catalogue.forcer_systeme("siege", true)
	await _ouvrir_l_essai()
	_chateau = get_first_node_in_group("chateau_cassable")
	_de_base = _siege.reglages.duplicate(true)
	_verifier(_siege._fiche("infernal").get("pnj") == "infernal", "l'infernal est dans ce jeu")
	_tester_les_vagues_prevues()
	_tester_le_corps_se_plie()
	for par: String in PORTES:
		await _tester_une_porte(par, true)
		await _tester_une_porte(par, false)
	await _tester_un_mur_prevu()
	await _tester_une_porte_defendue()
	await _tester_trop_long()
	await _tester_il_n_avance_plus()
	await _tester_deux_a_la_fois()
	_tester_la_trace_de_l_infernal()


# Une seule vague, avec ces groupes, partie de tout près. [param regles] : ce qui change
# dans « ouvre_les_murs ».
func _une_vague_de(groupes: Array, regles := {}, ouvertes := false) -> void:
	_siege.commande(["stop"])
	for mur: Node in _chateau.murs.values():
		mur.reparer()
	for porte: Node in _chateau.portes.values():
		porte.reparer()
	await _images(5)
	_mettre_a_l_abri()
	_siege.reglages = _de_base.duplicate(true)
	_siege.reglages.merge({"alerte_s": 0.2, "annonce_s": 0.1, "pause_s": 30.0,
		"vagues": [{"debout_max": 12, "groupes": groupes}]}, true)
	_siege.reglages["ouvre_les_murs"].merge(regles, true)
	_siege._ouvreur.reglages = _siege.reglages["ouvre_les_murs"]
	for par: String in PORTES:
		var porte: Node3D = _chateau.portes[PORTES[par]]
		var depart := porte.to_global(Vector3(0, 0, PRES))
		_siege.reglages["entrees"][par]["depart"] = [depart.x, depart.z]
	_siege.commencer(1)
	if ouvertes:
		for porte: Node in _chateau.portes.values():
			porte.remettre({"ouverte": true, "coups": 0})


# Plus près d'une porte, le héros la défendrait, et l'infernal irait ouvrir un mur.
func _mettre_a_l_abri() -> void:
	super()
	_joueur.global_position = LOIN
	_joueur.reset_physics_interpolation()


func _infernaux() -> Array:
	return _siege.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj == "infernal")


func _dedans(ennemi: Node3D) -> bool:
	var route: PackedVector3Array = Navigation.pour(ennemi).chemin(ennemi.global_position, _siege._cible.global_position)
	return OuvreurDeMurs._arrive(route, _siege._cible.global_position) and not Navigation.pour(ennemi).par_un_passage(route)


func _dit(quoi: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.contains(quoi))


func _murs_intacts() -> bool:
	return _chateau.murs.values().all(func(m: Node) -> bool: return m.etat() == [0, 0])


func _tester_les_vagues_prevues() -> void:
	print("-- Ce que disent les vagues --")
	var prevus := 0
	var dans_la_cour := 0
	for vague: Dictionary in _de_base["vagues"]:
		for groupe: Dictionary in vague["groupes"]:
			if groupe.get("tombe", "") == "infernal":
				prevus += int(groupe.get("ouvre_un_mur", false))
				dans_la_cour += int(not groupe.has("par"))
	_verifier(prevus >= 1 and dans_la_cour == 0, "au moins une vague prévoit un mur (%d), aucun infernal ne tombe dans la cour" % prevus)


# Un autre modèle peut avoir d'autres os : il resterait droit, la tête dans la pierre.
func _tester_le_corps_se_plie() -> void:
	var lui: CharacterBody3D = Apparition.creer("infernal")
	current_scene.add_child(lui)
	var geste: String = lui.donnees.get("geste_porte", "")
	if geste != "":  # ce corps franchit les portes à sa façon : il ne se plie pas
		_verifier(lui.geste_de_porte() == geste and lui._penche.os.is_empty(), "son geste « %s » est dans son modèle" % geste)
		lui.free()
		return
	var squelette: Skeleton3D = lui.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var absents: Array = lui.infernal["se_penche"]["os"].keys().filter(func(os: String) -> bool: return squelette.find_bone(os) < 0)
	_verifier(absents.is_empty() and lui._penche.get_parent() == squelette, "les os qu'il plie sont dans son modèle (absents : %s)" % [absents])
	lui.free()


func _tester_une_porte(par: String, ouverte: bool) -> void:
	var porte: Node3D = _chateau.portes[PORTES[par]]
	print("-- %s, %s --" % [porte.reglages["nom"], "ouverte" if ouverte else "fermée"])
	await _une_vague_de([{"tombe": "infernal", "par": par}], {}, ouverte)
	_verifier(await _attendre(func() -> bool: return _infernaux().size() == 1, 5.0) >= 0.0, "il sort de terre dehors")
	if _infernaux().is_empty():
		return
	var lui: CharacterBody3D = _infernaux()[0]
	_verifier(not _dedans(lui), "il doit passer une ouverture")
	var haut := [0.0]  # ce qu'il occupe sous l'arche
	var gestes := {}  # ce qu'il joue sous l'arche
	var vite := [0.0]
	var mesurer := func() -> void:
		if is_instance_valid(lui) and absf(porte.to_local(lui.global_position).z) < float(porte.reglages["demi_passage_m"]):
			haut[0] = maxf(haut[0], (lui.collision.shape as CapsuleShape3D).height)
			gestes[lui.lecteur.current_animation.get_file()] = true
			vite[0] = maxf(vite[0], Vector2(lui.velocity.x, lui.velocity.z).length())
	physics_frame.connect(mesurer)
	var passe := await _attendre(func() -> bool: return porte.to_local(lui.global_position).z < -2.5, 90.0)
	physics_frame.disconnect(mesurer)
	_verifier(passe >= 0.0 and absf(porte.to_local(lui.global_position).x) < 3.0, "il passe dessous en %.0f s (%s)" % [
		passe, porte.to_local(lui.global_position).snappedf(0.1)])
	_verifier(porte.est_perce() != ouverte, "la porte est %s" % ("intacte" if ouverte else "enfoncée"))
	_verifier(_murs_intacts(), "et aucun mur n'a pris de coup")
	var debout := float(lui.donnees["taille_m"])
	var trop_basse: bool = porte.ouverture.y < debout
	_verifier(haut[0] > 0.0 and haut[0] < porte.ouverture.y and is_equal_approx(haut[0], debout) != trop_basse,
		"%s : %.1f m sous une arche de %.1f m" % ["il se penche" if trop_basse else "il reste droit", haut[0], porte.ouverture.y])
	if trop_basse:
		_verifier(await _attendre(func() -> bool: return is_equal_approx((lui.collision.shape as CapsuleShape3D).height, debout), 10.0) >= 0.0,
			"puis il se redresse")
		var geste: String = lui.geste_de_porte()
		_verifier(not ouverte or _dit(("se penche pour passer " if geste == "" else "se met de côté pour passer ") + PORTES[par]), "le journal le dit")
		if geste != "" and ouverte:
			_verifier(gestes.keys() == [geste] and vite[0] < float(lui.infernal["se_penche"]["geste"]["vitesse_m_s"]) + 0.1,
				"sous l'arche, il ne joue que %s, à %.2f m/s au plus" % [gestes.keys(), vite[0]])
		_verifier(not lui._de_cote and lui.vitesse > 2.0, "dehors, il reprend son allure (%.1f m/s)" % lui.vitesse)
	if par != "grande" or not ouverte:
		return
	# Sa porte est trop petite pour lui : comment il y entre est vu par test_grande_tour.gd.
	var tour: Node3D = current_scene.get_node("Chateau/Donjon")
	var arrive := await _attendre(func() -> bool: return Bulle.distance_a_plat(lui.global_position, tour.global_position) < 11.0, 60.0)
	_verifier(arrive >= 0.0 and lui.marche.cible == _siege._cible, "il traverse la cour jusqu'à la grande tour, où est le coffre, en %.0f s" % arrive)


# Le mur, coup par coup : annoncé, sans danger pour qui regarde de loin, puis une brèche
# que lui et des squelettes prennent.
func _tester_un_mur_prevu() -> void:
	print("-- La vague le prévoit : il ouvre un mur --")
	await _une_vague_de([{"tombe": "infernal", "par": "droite", "ouvre_un_mur": true}])
	await _attendre(func() -> bool: return not _infernaux().is_empty(), 5.0)
	var lui: CharacterBody3D = _infernaux()[0]
	var annonces := []
	var chocs := []
	lui.coup_annonce.connect(func(_z: Dictionary) -> void: annonces.append(Engine.get_physics_frames() / 60.0))
	await _attendre(func() -> bool: return not _siege._ouvreur.vises().is_empty(), 10.0)
	_verifier(not _siege._ouvreur.vises().is_empty(), "il choisit un mur")
	if _siege._ouvreur.vises().is_empty():
		return
	var cible: Node3D = _siege._ouvreur.vises()[0]
	var mur: Node3D = cible.mur
	var moitie: int = cible.moitie
	var vers_la_cour: Vector3 = (mur.milieu(moitie) - cible.place) * Vector3(1, 0, 1)
	vers_la_cour = vers_la_cour.normalized()
	mur.change.connect(func() -> void: chocs.append(Engine.get_physics_frames() / 60.0))
	_verifier(_siege._titre.text.contains("Un infernal attaque le mur"), "« %s »" % _siege._titre.text)
	# Le héros derrière le mur, là où tombent les pierres mais hors de la zone du coup.
	_joueur.global_position = mur.milieu(moitie) + vers_la_cour * 6.0 + Vector3.UP * 0.3
	_joueur.reset_physics_interpolation()
	var secousses := [0]
	mur.child_entered_tree.connect(func(n: Node) -> void: secousses[0] += int(n is CPUParticles3D))
	var premier := await _attendre(func() -> bool: return not annonces.is_empty(), 60.0)
	_verifier(premier >= 0.0 and mur.etat() == [0, 0] and secousses[0] >= 4, "il lève les poings, le mur tremble (%d nuages), rien n'est encore cassé" % secousses[0])
	_verifier(cible.en_place(lui) and absf(lui._devant().angle_to(Vector2(vers_la_cour.x, vers_la_cour.z))) < deg_to_rad(25.0), "bien en face (à %.2f m de sa place, tourné à %.0f degrés près)" % [
		Vector2(lui.global_position.x - cible.place.x, lui.global_position.z - cible.place.z).length(),
		rad_to_deg(absf(lui._devant().angle_to(Vector2(vers_la_cour.x, vers_la_cour.z))))])
	var vie := _personnage.obtenir_pv()
	var perce := await _attendre(func() -> bool: return mur.est_perce(), 40.0)
	var delais := range(mini(chocs.size(), annonces.size())).map(func(i: int) -> float: return snappedf(chocs[i] - annonces[i], 0.01))
	_verifier(perce >= 0.0 and chocs.size() == int(mur.reglages["coups"]), "percé en %d coups, %.0f s après le premier geste" % [chocs.size(), perce])
	_verifier(not delais.is_empty() and delais.min() > 1.0, "chacun s'annonce plus d'une seconde avant : %s" % [delais])
	_verifier(_personnage.obtenir_pv() == vie, "les pierres qui volent ne blessent pas le héros")
	_verifier(_chateau.cloche.sonne(), "la cloche sonne")
	_mettre_a_l_abri()
	var entre := await _attendre(_dedans.bind(lui), 40.0)
	_verifier(entre >= 0.0 and (lui.global_position - mur.milieu(moitie)).dot(vers_la_cour) > 0.0, "il entre par là en %.0f s" % entre)
	_verifier(_chateau.portes.values().all(func(p: Node) -> bool: return not p.est_perce()), "les trois portes tiennent toujours")
	_verifier(lui.marche.cible == _siege._cible, "et il repart vers le coffre")
	await _les_squelettes_suivent(mur, moitie, vers_la_cour)


func _les_squelettes_suivent(mur: Node3D, moitie: int, vers_la_cour: Vector3) -> void:
	var squelettes: Array[CharacterBody3D] = []
	for i in 3:
		var un := Apparition.creer("squelette_guerrier")
		un.position = Navigation.pour(_siege).au_plus_pres(mur.milieu(moitie) - vers_la_cour * 14.0 + Vector3(i - 1, 0, i - 1) * 1.5) + Vector3.UP * 0.05
		un.set_meta("poste_bulle", true)
		_siege.add_child(un)
		_siege._preparer(un, "squelette_guerrier", {}, {})
		_siege._vivants.append(un)
		squelettes.append(un)
	var par_la := {}
	var suivre := func() -> void:
		for un in squelettes:
			if is_instance_valid(un) and Vector2(un.global_position.x - mur.milieu(moitie).x, un.global_position.z - mur.milieu(moitie).z).length() < 3.2:
				par_la[un] = true
	physics_frame.connect(suivre)
	var entres := await _attendre(func() -> bool: return squelettes.all(_dedans), 40.0)
	physics_frame.disconnect(suivre)
	_verifier(entres >= 0.0 and par_la.size() == 3, "trois squelettes entrent par sa brèche en %.0f s (%d passés dedans)" % [entres, par_la.size()])


# Le héros tient la porte : l'infernal va ailleurs.
func _tester_une_porte_defendue() -> void:
	print("-- La porte est défendue --")
	await _une_vague_de([{"tombe": "infernal", "par": "gauche"}])
	var porte: Node3D = _chateau.portes["PorteGauche"]
	_joueur.global_position = porte.to_global(Vector3(0, 0.3, -5.0))
	_joueur.reset_physics_interpolation()
	await _attendre(func() -> bool: return not _siege._ouvreur.vises().is_empty(), 15.0)
	_verifier(not _siege._ouvreur.vises().is_empty() and _dit("(défendu)"),
		"le héros derrière la porte : il choisit un mur")
	# Attiré par le héros, il lâche le mur ; seul, il y retourne.
	var lui: CharacterBody3D = _infernaux()[0]
	await _attendre(lui.est_sorti, 5.0)
	_joueur.global_position = lui.global_position + Vector3(2.5, 0.2, 0)
	await _images(30)
	_verifier(lui.marche.en_poursuite(), "le héros tout près l'attire")
	_mettre_a_l_abri()
	await _images(30)
	_verifier(not lui.marche.en_poursuite() and lui.marche.cible in _siege._ouvreur.vises(), "le héros parti, il retourne à son mur")


# Du côté où il n'y a pas de porte, le mur est bien plus court.
func _tester_trop_long() -> void:
	print("-- Le chemin des portes est trop long --")
	await _une_vague_de([{"tombe": "infernal", "par": "grande"}])
	await _attendre(func() -> bool: return not _infernaux().is_empty(), 5.0)
	var lui: CharacterBody3D = _infernaux()[0]
	await _images(70)
	_verifier(_siege._ouvreur.vises().is_empty(), "devant la grande porte : il garde la porte")
	var est: Dictionary = _siege._ouvreur._mesurer("Mur_Est_2", _chateau.murs["Mur_Est_2"], 1, Vector3.ZERO, Vector3.ZERO)
	lui.global_position = Navigation.pour(lui).au_plus_pres(est["place"] + (est["place"] - est["derriere"]).normalized() * 6.0) + Vector3.UP * 0.1
	lui.reset_physics_interpolation()
	var choisi := await _attendre(func() -> bool: return not _siege._ouvreur.vises().is_empty(), 10.0)
	_verifier(choisi >= 0.0 and _dit("(trop long)"), "derrière le château : il ouvre un mur (%s)" % [_lignes.filter(func(l: String) -> bool: return l.contains("s'en prend à")).slice(-1)])
	if choisi >= 0.0:
		_verifier(_siege._ouvreur.vises()[0].mur.pan.name.begins_with("Mur_Est"), "celui qui est devant lui : %s" % _siege._ouvreur.vises()[0].mur.pan.name)


func _tester_il_n_avance_plus() -> void:
	print("-- Il n'avance plus --")
	await _une_vague_de([{"tombe": "infernal", "par": "droite"}])
	await _attendre(func() -> bool: return not _infernaux().is_empty() and _infernaux()[0].est_sorti(), 10.0)
	var lui: CharacterBody3D = _infernaux()[0]
	lui.vitesse = 0.0
	lui.marche.course = 0.0
	var choisi := await _attendre(func() -> bool: return not _siege._ouvreur.vises().is_empty(), 12.0)
	_verifier(choisi >= 4.0 and _dit("(bouché)"), "au bout de %.0f s, il choisit un mur" % choisi)


# Côte à côte à la même porte, puis chacun son mur.
func _tester_deux_a_la_fois() -> void:
	for prevu: bool in [false, true]:
		print("-- Deux infernaux côte à côte, %s --" % ("chacun son mur" if prevu else "à la même porte fermée"))
		var groupe := {"tombe": "infernal", "par": "droite", "ouvre_un_mur": prevu}
		await _une_vague_de([groupe, groupe.merged({"avec": true})])
		_verifier(await _attendre(func() -> bool: return _infernaux().size() == 2, 5.0) >= 0.0, "deux debout")
		var deux := _infernaux()
		if deux.size() < 2:
			continue
		if prevu:
			await _attendre(func() -> bool: return _siege._ouvreur.vises().size() == 2, 10.0)
			var murs: Array = _siege._ouvreur.vises().map(func(c: Node3D) -> Array: return [c.mur.pan.name, c.moitie])
			_verifier(murs.size() == 2 and murs[0] != murs[1], "deux murs différents : %s" % [murs])
		var pire := [0.0]
		var suivre := func() -> void:
			for un in deux:
				if is_instance_valid(un) and un.est_sorti():
					pire[0] = maxf(pire[0], un.marche.coince)
		physics_frame.connect(suivre)
		var entres := await _attendre(func() -> bool: return deux.all(_dedans), 120.0)
		physics_frame.disconnect(suivre)
		_verifier(entres >= 0.0, "les deux sont dans la cour en %.0f s" % entres)
		_verifier(pire[0] < 5.0, "aucun n'est resté coincé (au pire %.1f s sans avancer)" % pire[0])


func _tester_la_trace_de_l_infernal() -> void:
	print("-- La trace --")
	_siege.commande(["stop"])
	var motif := RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(FICHE_SIEGE))["trace"])
	var lignes := _lignes.filter(func(l: String) -> bool: return l.contains("un infernal s'en prend à"))
	_verifier(not lignes.is_empty() and lignes.all(func(l: String) -> bool: return motif.search(l) != null), "le journal dit quel mur, et pourquoi : « %s »" % (lignes[0] if not lignes.is_empty() else ""))
	_verifier(_siege._ouvreur.vises().is_empty(), "siège arrêté : plus aucun mur visé")
