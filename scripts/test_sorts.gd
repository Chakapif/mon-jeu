extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_sorts.gd — Six sorts par classe, un par un avec les niveaux
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts.gd
## La table des sorts, leur annonce, le rythme des niveaux, puis chaque nouveau sort
## avec de vrais squelettes. La base (la carte, les squelettes) vient de
## test_pouvoirs.gd ; les attaques des dragons sont dans test_bulle.gd.

const ARMES := ["dague_rouillee", "epee", "hache", "arc", "arbalete", "baton"]
const TENUES := {"": "", "cuirasse": "guerrier", "cape_elfe": "elfe", "robe_magicien": "mage"}
const Butin := preload("res://scripts/butin.gd")
const Explosion := preload("res://scripts/explosion.gd")


func _lancer() -> void:
	await _ouvrir()
	_la_table()
	await _les_cartes_eveillees()
	await _la_charge_attend_son_tour()
	await _une_carte_disparue()
	await _le_rythme_des_niveaux()
	await _la_commande_niveau()
	await _les_annonces()
	await _tir_multiple()
	await _fleche_doree()
	await _boule_doree()
	await _bond()
	await _bond_et_foule()
	await _bond_et_lieux()
	await _coup_de_dague()
	await _esquive()
	await _fin_d_esquive()
	await _tourbillon()
	await _tourbillon_et_suite()
	await _trop_de_sons()
	await _aucun_appui_perdu()
	await _appui_garde_oublie()
	await _espace_pendant_le_bond()
	await _arbalete_lourde()
	await _meteores_dans_la_foule()
	await _bandeau_et_panneaux()
	await _armure()
	await _contre_les_dragons()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Changer de réglages oublie les systèmes forcés : sans ça, une mort rechargerait la carte.
func _revenir_a_jeanzantest() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)


# À ce niveau, sans que l'écran des cartes s'ouvre et mette le jeu en pause.
func _au_niveau(niveau: int) -> void:
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": niveau / 5})
	_donnees.personnage.definir_niveau(niveau)
	await _temps(0.05)


func _barre() -> Array:
	return _donnees.personnage.sorts.obtenir_barre()


func _la_table() -> void:
	print("\n-- Un sort de plus aux niveaux 2, 4, 6, 8 et 10 --")
	_verifier(Styles.sorts_de("epee", "guerrier", 1) == ["coup_simple", "", "", "", "", ""]
		and Styles.sorts_de("epee", "guerrier", 3) == ["coup_simple", "coup_brutal", "", "", "", ""]
		and Styles.sorts_de("hache:rare", "guerrier", 10) == ["coup_simple", "coup_brutal", "charge", "lancer_hache", "blocage", "geant"], "chevalier")
	_verifier(Styles.sorts_de("arc:rare", "elfe", 10) == ["tir_puissant", "tir_multiple", "bond", "coup_dague", "esquive", "pluie_fleches"]
		and Styles.sorts_de("arbalete", "elfe", 10) == ["tir_rapide", "tir_multiple", "bond", "coup_dague", "esquive", "pluie_fleches"], "elfe, à l'arc et à l'arbalète")
	var fautes := []
	for arme in ARMES:
		for tenue in TENUES:
			for niveau in range(1, 11):
				var sorts: Array = Styles.sorts_de(arme, TENUES[tenue], niveau).filter(func(id: String) -> bool: return id != "")
				for id in sorts:
					if sorts.count(id) > 1 or Styles.niveau_du_sort(id) > niveau or Styles.niveau_du_sort(id) == 0 or Catalogue.obtenir_capacite(id).is_empty():
						fautes.append("%s, %s, %d : %s" % [arme, tenue, niveau, id])
	_verifier(fautes.is_empty(), "jamais deux fois le même, jamais avant son niveau, jamais un inconnu %s" % [fautes])
	_verifier(Styles.niveau_du_sort("esquive") == 8 and Styles.niveau_du_sort("dash") == 0, "chaque sort a son niveau")
	_verifier(Styles.ses_sorts(Catalogue.obtenir_objet("cape_elfe:rare")) == "Niveau 4 : Bond de géant. Niveau 6 : Coup de dague. Niveau 8 : Esquive."
		and Styles.ses_sorts(Catalogue.obtenir_objet("arc")) == "Niveau 1 : Tir puissant. Niveau 2 : Tir multiple. Niveau 10 : Pluie de flèches." and Styles.ses_sorts(Catalogue.obtenir_objet("casque")) == "",
		"la cape dit ses sorts : %s" % Styles.ses_sorts(Catalogue.obtenir_objet("cape_elfe")))


func _les_cartes_eveillees() -> void:
	print("\n-- Une carte sert si son sort vient de ce qu'on porte --")
	await _au_niveau(1)
	var fautes := []
	for cas in [["cape_elfe", "epee", ["degats_brutal", "degats_melee", "duree_geant", "vie"], ["duree_fleches", "degats_arc", "recharge_charge"]],
			["cuirasse", "arc", ["duree_fleches", "cone_elfe", "degats_arc", "recharge_charge"], ["degats_brutal", "duree_geant"]],
			["cape_elfe", "arbalete", ["degats_arc", "cadence_arc", "cone_elfe"], ["degats_magie"]],
			["robe_magicien", "epee", ["duree_geant", "recharge_teleportation"], ["rayon_magie", "nombre_meteores", "degats_magie", "incantation"]],
			["", "epee", ["degats_melee", "duree_geant", "vitesse"], ["recharge_charge", "rayon_magie"]]]:
		if cas[0] == "":
			_donnees.desequiper("torse")
		else:
			await _porter("torse", cas[0])
		await _porter("arme", cas[1])
		for attendu in [true, false]:
			for id in cas[2 if attendu else 3]:
				if _donnees.ameliorations.eveillee(Catalogue.obtenir_amelioration(id)) != attendu:
					fautes.append("%s, %s : %s" % [cas[0], cas[1], id])
	_verifier(fautes.is_empty(), "éveillée ou endormie, même avant d'avoir appris le sort %s" % [fautes])
	await _style("cape_elfe", "epee")
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"degats_brutal": 1, "duree_fleches": 1}})
	_verifier(is_equal_approx(Styles.valeur(_donnees, "degats_brutal", 100.0), 130.0) and Styles.valeur(_donnees, "duree_fleches", 8.0) == 8.0, "une carte endormie n'a aucun effet")
	_donnees.ameliorations.reinitialiser()
	var textes := {}
	for id in ["degats_melee", "degats_arc", "degats_magie", "recharge_charge", "cone_elfe", "nombre_meteores", "vie"]:
		textes[id] = Ameliorations.texte_style(Catalogue.obtenir_amelioration(id))
	_verifier(textes == {"degats_melee": "Épée, hache, dague", "degats_arc": "Arc, arbalète", "degats_magie": "Bâton", "recharge_charge": "Cuirasse",
		"cone_elfe": "Arc, arbalète", "nombre_meteores": "Bâton", "vie": ""}, "elle dit avec quoi elle se réveille %s" % [textes])


func _la_charge_attend_son_tour() -> void:
	print("\n-- La charge ne gâche plus un coup déjà payé --")
	await _au_niveau(6)
	await _style("cuirasse", "hache")
	for cas in [["coup_brutal", 240], ["lancer_hache", 80]]:
		cas[1] = _pouvoirs.degats(cas[1], Catalogue.obtenir_capacite(cas[0]))
		_coups.clear()
		await _preparer()
		var cible := await _poser(Vector3(0.0, 0.0, 2.5), 50000)
		_combat._charges = 4
		_combat.lancer(cas[0])
		await _temps(0.1)
		var gardee: bool = _combat.lancer("charge") and not _pouvoirs.en_charge()
		var partie := -1.0
		for i in 40:
			await physics_frame
			if _pouvoirs.en_charge() and partie < 0.0:
				partie = i / 60.0
		await _temps(1.5)
		_coups.erase("")
		_verifier(gardee and _perdu(cible) >= cas[1] + _pouvoirs.degats(90, Catalogue.obtenir_capacite("charge")) and _coups.has(cas[0]) and _coups.has("charge") and partie > 0.0 and partie < 0.5,
			"%s porte, puis elle part (%.2f s après) et porte aussi (%d)" % [cas[0], partie, _perdu(cible)])
	await _preparer()
	_combat.lancer("coup_simple")
	await _temps(0.05)
	_verifier(_combat.lancer("charge") and _pouvoirs.en_charge(), "pendant un coup simple, elle part tout de suite")
	await _temps(1.0)
	await _preparer()
	_combat._charges = 4
	_combat.lancer("coup_brutal")
	await _temps(0.05)
	_combat.lancer("charge")
	Etourdissement.appliquer(_joueur, 0.5)
	var partie_quand_meme := false
	for i in 60:
		await physics_frame
		partie_quand_meme = partie_quand_meme or _pouvoirs.en_charge()
	_verifier(not partie_quand_meme, "étourdi avant : rien ne part")


func _une_carte_disparue() -> void:
	print("\n-- La carte « Bouclier magique » n'existe plus --")
	var cartes: Ameliorations = _donnees.ameliorations
	_donnees.personnage.definir_niveau(6)
	var choix := []
	var donnees := {"acquises": {"bouclier_magique": 1, "vie": 2}, "paliers_choisis": 1}
	for tour in 4:
		cartes.charger_dictionnaire(donnees)
		choix.append(cartes.choix_dus())
		donnees = JSON.parse_string(JSON.stringify(cartes.vers_dictionnaire()))
	_verifier(choix == [1, 1, 1, 1] and cartes.nombre("vie") == 2 and cartes.nombre("bouclier_magique") == 0, "elle est rendue une seule fois %s" % [choix])
	await _temps(0.1)
	await _au_niveau(1)


func _le_rythme_des_niveaux() -> void:
	print("\n-- Deux fois plus de squelettes pour chaque niveau --")
	await _style("cuirasse", "epee")
	_donnees.desequiper("bouclier")
	await _au_niveau(1)
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	var personnage: Personnage = _donnees.personnage
	personnage._definir_experience(0)
	var atteints := {}
	for i in range(1, 91):
		personnage.ajouter_experience(Catalogue.obtenir_pnj("squelette_guerrier")["experience_donnee"])
		if not atteints.has(personnage.obtenir_niveau()):
			atteints[personnage.obtenir_niveau()] = i
	_verifier(personnage.obtenir_niveau() == 10 and atteints[10] == 90 and atteints[4] == 12, "90 squelettes pour le niveau 10 %s" % [atteints])
	var donne := {}
	for id in ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_hache_bouclier", "squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre",
			"gardien_ogre", "gardien_yeti", "gardien_elementaire", "gardien_geant"]:
		donne[Catalogue.obtenir_pnj(id)["experience_donnee"]] = int(donne.get(Catalogue.obtenir_pnj(id)["experience_donnee"], 0)) + 1
	_verifier(donne == {50: 7, 60: 4} and Catalogue.obtenir_quete("quete_premiers_os")["recompense"]["experience"] == 100, "squelettes 50, gardiens 60, première quête 100 %s" % [donne])
	var ecrit := personnage.vers_dictionnaire()
	personnage.definir_niveau(6)
	personnage._definir_experience(500)
	var relu := Personnage.depuis_classe("Essai", "mj")
	relu.charger_dictionnaire(personnage.vers_dictionnaire())
	_verifier(relu.obtenir_niveau() == 6 and relu.obtenir_experience() == 500, "une partie en cours garde son niveau et son expérience")
	personnage.charger_dictionnaire(ecrit)
	await _au_niveau(1)


func _commande(ligne: String) -> String:
	return load("res://scripts/commandes_terminal.gd").executer(ligne)


func _la_commande_niveau() -> void:
	print("\n-- /niveau et /ulti --")
	var personnage: Personnage = _donnees.personnage
	await _style("cape_elfe", "arc")
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	var passages := []
	for niveau in [10, 1, 10]:
		_commande("/niveau %d" % niveau)
		await _temps(0.1)
		passages.append([personnage.obtenir_niveau(), personnage.obtenir_pv_max(), personnage.obtenir_mana_max(), _donnees.ameliorations.choix_dus()])
	_verifier(passages == [[10, 1900, 1900, 0], [1, 1000, 1000, 0], [10, 1900, 1900, 0]], "deux fois 10 : même vie, même mana, pas de carte en double %s" % [passages])
	for faux in ["0", "abc", "", "4 5"]:
		var reponse := _commande("/niveau " + faux)
		_verifier(personnage.obtenir_niveau() == 10 and "Usage" in reponse, "/niveau %s : « %s »" % [faux, reponse])
	_commande("/ulti")
	var pleine: float = _pouvoirs.jauge
	_pouvoirs._vider_la_jauge()
	_commande("/niveau 9")
	await _temps(0.1)
	var refus := _commande("/ulti")
	_verifier(pleine == 1.0 and _pouvoirs.jauge == 0.0 and "niveau 10" in refus, "/ulti avant le niveau 10 : « %s »" % refus)
	await _au_niveau(1)


func _les_annonces() -> void:
	print("\n-- « Nouveau sort ! » --")
	var annonce: Node = current_scene.get_node("AnnonceSort")
	var hud: Node = current_scene.get_node("Hud")
	var recus := []
	_donnees.sorts_nouveaux.connect(func(ids: Array) -> void: recus.append(ids))
	await _style("cape_elfe", "epee")
	await _au_niveau(3)
	_donnees.oublier_les_sorts_vus()
	annonce._file.clear()
	annonce._reste = 0.0
	await _temps(0.1)
	_verifier(recus.is_empty() or annonce._file.is_empty(), "ce qu'il sait déjà ne s'annonce pas")
	recus.clear()
	await _au_niveau(4)
	_verifier(recus == [["bond"]], "du niveau 3 au 4, un seul sort : le bond %s" % [recus])
	var textes := [annonce._titre.text, annonce._touche.text]
	_verifier(annonce._panneau.visible and textes == ["Nouveau sort : Bond de géant", "Touche 3"] and annonce._phrase.text.begins_with("Un saut de 10 m"), "l'écran le dit %s" % [textes])
	var case: Node = hud.emplacements_sorts[2]
	_verifier(case.get_node("Lisere").visible, "sa case brille")
	_joueur.get_node("VolPlane").arreter()
	_combat._recharges.clear()
	_combat.lancer("bond")
	await _temps(0.1)
	_verifier(not case.get_node("Lisere").visible, "jusqu'au premier usage")
	await _temps(5.2)
	_verifier(not annonce._panneau.visible, "cinq secondes, puis le bandeau s'en va")
	recus.clear()
	await _porter("arme", "arc")
	_verifier(recus == [["tir_multiple"]], "l'arc apporte le tir multiple ; son tir de base ne s'annonce pas %s" % [recus])
	await _porter("arme", "arbalete")
	await _porter("arme", "epee")
	await _porter("arme", "arc")
	_verifier(recus.size() == 1, "ni une première arbalète, ni une arme reprise ne dérangent")

	print("  du niveau 7 au niveau 10 d'un coup")
	await _temps(11.0)
	await _au_niveau(7)
	annonce._file.clear()
	annonce._reste = 0.0
	recus.clear()
	_donnees.personnage.definir_niveau(10)
	for i in 5:
		await process_frame
	_verifier(not current_scene.get_node("EcranChoix").est_ouvert() and not paused, "la carte du niveau 10 attend, sans rien couvrir")
	await _temps(0.2)
	var premier: String = annonce._titre.text
	await _temps(5.0)
	_verifier(recus == [["esquive", "pluie_fleches"]] and premier == "Nouveau sort : Esquive" and annonce._titre.text == "Nouveau sort : Pluie de flèches",
		"les deux sorts s'annoncent, l'un après l'autre %s" % [[premier, annonce._titre.text]])

	print("  partie relue, mort, chevalier")
	recus.clear()
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	_donnees.charger_dictionnaire(ecrit)
	await _temps(0.1)
	ecrit["style"].erase("sorts_vus")
	_donnees.charger_dictionnaire(ecrit)
	await _temps(0.1)
	_verifier(recus.is_empty(), "partie relue, même d'avant cette note : aucune annonce %s" % [recus])
	_donnees.perdre_l_equipement()
	_donnees.personnage.perdre_les_niveaux()
	_donnees.perdre_le_style()
	await _temps(0.1)
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_donnees.personnage.definir_niveau(2)
	await _temps(0.1)
	_verifier(recus == [["coup_brutal"]], "après la mort, le niveau 2 l'annonce de nouveau %s" % [recus])
	var jauge: Control = hud.get_node("Racine/JaugeUltime")
	await process_frame
	_verifier(jauge.visible and jauge._brutal.visible and not jauge._barre.visible, "au niveau 2, les points du coup brutal, pas la barre du coup ultime")
	await _porter("torse", "cuirasse")
	_donnees.desequiper("bouclier")
	annonce._file.clear()
	annonce._reste = 0.0
	await _au_niveau(8)
	while not annonce._file.is_empty():
		annonce._reste = 0.0
		await process_frame
	_verifier(annonce._titre.text == "Nouveau sort : Parade" and annonce._touche.text == "Touche 5", "sans bouclier : « %s », %s" % [annonce._titre.text, annonce._touche.text])
	await _porter("bouclier", "ecu")
	await _temps(0.1)
	while not annonce._file.is_empty():
		annonce._reste = 0.0
		await process_frame
	_verifier(annonce._titre.text == "Nouveau sort : Lever de bouclier" and annonce._touche.text == "Touche 5", "le premier bouclier : « %s », %s" % [annonce._titre.text, annonce._touche.text])
	annonce._reste = 0.0


func _mur(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	mur.add_child(forme)
	mur.position = centre
	current_scene.add_child(mur)
	return mur


func _tir_multiple() -> void:
	print("\n-- Le tir multiple --")
	await _au_niveau(2)
	# À l'arbalète : l'arc tirerait en plus tout seul sur sa cible.
	await _style("cape_elfe", "arbalete")
	await _preparer()
	var fiche := Catalogue.obtenir_capacite("tir_multiple")
	_verifier(fiche["degats"] == int(Catalogue.reglage("auto_attaque_degats")), "chaque flèche vaut un tir automatique")
	var mana: int = _donnees.personnage.obtenir_mana()
	_verifier(not _combat.lancer("tir_multiple") and _donnees.personnage.obtenir_mana() == mana and _combat.recharge_restante("tir_multiple") == 0.0, "personne : refusé, rien n'est dépensé")
	var cible := await _poser(Vector3(0.0, 0.0, 22.0))
	var autour: Array = [cible]
	for i in 7:
		autour.append(await _poser(Vector3(0.0, 0.0, 22.0) + Vector3(4.0 + i, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 7.0)))
	var loin := await _poser(Vector3(16.2, 0.0, 22.0))
	_joueur.get_node("Ciblage").choisir(cible)
	var force: int = _pouvoirs.degats(50, fiche)
	_verifier(_combat.lancer("tir_multiple"), "il part")
	await _temps(2.5)
	_verifier(autour.map(_perdu).all(func(p: int) -> bool: return p == force) and _perdu(loin) == 0, "une flèche et une seule pour chacun, à moins de 15 m de la cible %s, %d" % [autour.map(_perdu), _perdu(loin)])
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "son cercle n'est pas une menace")
	await _temps(5.2)
	var encore: bool = _combat.lancer("tir_multiple")
	await _temps(0.4)
	_verifier(not encore and _combat.lancer("tir_multiple"), "prêt toutes les 8 secondes")

	await _preparer()
	var pres := await _poser(Vector3(-9.0, 0.0, 0.0))
	var trop_loin := await _poser(Vector3(0.0, 0.0, 17.0))
	var abrite := await _poser(Vector3(0.0, 0.0, -9.0))
	var mur := _mur(_joueur.global_position + Vector3(0.0, 1.5, -5.0), Vector3(8.0, 5.0, 0.5))
	await _temps(0.1)
	_combat.lancer("tir_multiple")
	await _temps(1.5)
	_verifier(_perdu(pres) == _pouvoirs.degats(50, fiche) and _perdu(trop_loin) == 0 and _perdu(abrite) == 0, "sans cible, autour de lui ; un mur protège (%d, %d, %d)" % [_perdu(pres), _perdu(trop_loin), _perdu(abrite)])
	mur.free()

	await _preparer()
	for i in 30:
		await _poser(Vector3(3.0 + i % 6, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 30.0))
	_combat.lancer("tir_multiple")
	await _temps(2.0)
	_verifier(_ennemis.all(func(e: Node) -> bool: return _perdu(e) == _pouvoirs.degats(50, fiche)), "30 ennemis, 30 touchés")
	await _au_niveau(10)
	var a_l_arbalete: int = _pouvoirs.degats(50, fiche)
	await _porter("arme", "arc")
	_verifier(_pouvoirs.degats(50, fiche) == 95 and a_l_arbalete == 133, "au niveau 10 : 95 à l'arc, 133 à l'arbalète (%d)" % a_l_arbalete)

	# Une créature neutre ne se réveille que si on la désigne.
	await _preparer()
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("boss", true)
	var boss: Node3D = get_first_node_in_group("boss")
	boss.set_physics_process(false)
	boss.global_position = _joueur.global_position + Vector3(0.0, 0.0, 12.0)
	await _temps(0.5)
	boss.etat = boss.Etat.REPOS  # l'évènement vient de le lancer après lui
	var sans: Array = _pouvoirs.cibles_du_tir_multiple(fiche)
	_joueur.get_node("Ciblage").choisir(boss)
	var avec: Array = _pouvoirs.cibles_du_tir_multiple(fiche)
	_verifier(sans.is_empty() and avec == [boss], "Cethiel endormi : épargné, sauf désigné")
	_joueur.get_node("Ciblage").choisir(null)
	boss.global_position = Vector3(100.0, 0.0, -60.0)


func _fleche_doree() -> void:
	print("\n-- Une flèche sur cinq est dorée --")
	await _au_niveau(1)
	await _style("cape_elfe", "arbalete")
	await _preparer()
	var rangs := []
	var tir := Catalogue.obtenir_capacite("tir_rapide")
	for i in range(1, 1001):
		if _pouvoirs.compter_un_tir(tir):
			rangs.append(i)
	_verifier(rangs.size() == 200 and rangs.all(func(n: int) -> bool: return n % 5 == 0), "200 sur 1000, une toutes les cinq")
	var fleches := []
	var noter := func(n: Node) -> void:
		if n.is_in_group("projectiles_joueur") and "degats" in n:
			fleches.append([n.sort, n.degats, n.is_in_group("fleches_dorees")])
	node_added.connect(noter)
	var cible := await _poser(Vector3(0.0, 0.0, 8.0), 50000)
	var autre := await _poser(Vector3(3.0, 0.0, 9.0), 50000)
	for i in 10:
		_combat._recharges.clear()
		_joueur.get_node("Ciblage").choisir(cible if i % 2 == 0 else autre)
		_combat.lancer("tir_rapide")
		await _temps(0.7)
		if i == 2:  # au milieu du compte
			_combat._recharges.clear()
			_combat.lancer("tir_multiple")
			await _temps(0.8)
	var tirs := fleches.filter(func(f: Array) -> bool: return f[0] == "tir_rapide")
	var multiples := fleches.filter(func(f: Array) -> bool: return f[0] == "tir_multiple")
	var simple: int = _pouvoirs.degats(int(tir["degats"]), tir)
	_verifier(tirs.map(func(f: Array) -> bool: return f[2]) == [false, false, false, false, true, false, false, false, false, true]
		and tirs[4][1] == 2 * simple and tirs[3][1] == simple, "la cinquième, le double de dégâts, d'une cible à l'autre %s" % [tirs.map(func(f: Array) -> int: return f[1])])
	_verifier(multiples.size() == 2 and not multiples.any(func(f: Array) -> bool: return f[2]), "le tir multiple ne compte pas")
	_verifier(_perdu(cible) + _perdu(autre) == 12 * simple + 2 * _pouvoirs.degats(50, Catalogue.obtenir_capacite("tir_multiple")), "et elle touche (%d)" % (_perdu(cible) + _perdu(autre)))
	for i in 3:
		_pouvoirs.compter_un_tir(tir)
	await _porter("torse", "cuirasse")
	await _porter("torse", "cape_elfe")
	_verifier(_pouvoirs._fleches.is_empty(), "la cape ôtée puis remise, le compte repart de zéro")
	var dorees := {}
	for cas in [["cape_elfe", "epee"], ["cuirasse", "arc"], ["robe_magicien", "baton"]]:
		await _style(cas[0], cas[1])
		var sort := Catalogue.obtenir_capacite(Styles.sorts_de(cas[1], "", 1)[0])
		dorees[" ".join(cas)] = range(10).any(func(_i: int) -> bool: return _pouvoirs.compter_un_tir(sort))
	_verifier(not true in dorees.values(), "il faut la cape, et un arc ou un bâton %s" % [dorees])
	await _style("cape_elfe:legendaire", "arc")
	_pouvoirs._fleches.clear()  # l'arc a pu tirer seul entre-temps
	var comptes := {"tir_puissant": [], "auto_attaque": []}
	for i in 3:  # une touche 1, puis deux tirs automatiques
		for id: String in ["tir_puissant", "auto_attaque", "auto_attaque"]:
			comptes[id].append(_pouvoirs.compter_un_tir(tir.merged({"id": id}, true)))
	_verifier(comptes == {"tir_puissant": [false, false, true], "auto_attaque": [false, false, true, false, false, true]},
		"la touche 1 et les tirs automatiques comptent chacun pour soi %s" % [comptes])
	await _style("cape_elfe", "arc")
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"cadence_arc": 1}})
	await _temps(0.1)
	_verifier(is_equal_approx(Styles.recharge(_donnees, Catalogue.obtenir_capacite("tir_puissant")), 2.2), "la carte de cadence s'ajoute : 2,2 s au lieu de 2,5")
	_donnees.ameliorations.reinitialiser()

	await _preparer()
	fleches.clear()
	await _poser(Vector3(0.0, 0.0, 9.0), 500000)
	var avant: Dictionary = _pouvoirs._fleches.duplicate()
	_pouvoirs.remplir_la_jauge()
	_combat.lancer("pluie_fleches")
	await _temps(8.1)
	var pluie := fleches.filter(func(f: Array) -> bool: return f[0] == "pluie_fleches")
	_verifier(absi(pluie.size() - 51) <= 1 and not pluie.any(func(f: Array) -> bool: return f[2]) and _pouvoirs._fleches == avant, "la pluie de flèches garde son rythme, sans dorée (%d flèches)" % pluie.size())
	node_added.disconnect(noter)


func _boule_doree() -> void:
	print("\n-- Avec la cape, une boule de feu sur cinq est dorée --")
	await _style("cape_elfe", "arc")
	_pouvoirs._fleches = {"tir_puissant": 4, "auto_attaque": 4}
	await _porter("arme", "baton")
	await _preparer()
	var cible := await _poser(Vector3(0.0, 0.0, 9.0), 50000)
	var voisin := await _poser(Vector3(1.5, 0.0, 9.0), 50000)
	var fiche := Catalogue.obtenir_capacite("boule_de_feu")
	var simple: int = _pouvoirs.degats(int(fiche["degats"]), fiche)
	var autour: int = _pouvoirs.degats(int(fiche["degats_explosion"]), fiche)
	var pertes := []
	for i in 6:
		var avant := [_perdu(cible), _perdu(voisin)]
		_combat._recharges.clear()
		_joueur.get_node("Ciblage").choisir(cible)
		_combat.lancer("boule_de_feu")
		await _temps(2.8)
		pertes.append([_perdu(cible) - avant[0], _perdu(voisin) - avant[1]])
	var attendues := range(6).map(func(i: int) -> Array: return [2 * simple if i == 4 else simple, autour])
	_verifier(pertes == attendues, "la cinquième fait le double sur sa cible, rien de plus autour, et les flèches tirées avant ne comptent pas %s" % [pertes])


# Hauteur la plus haute et secondes en l'air d'un bond lancé maintenant.
func _mesurer_le_bond() -> Vector2:
	var sol: float = _joueur.global_position.y - _pouvoirs._hauteur_sous_les_pieds()
	var haut := 0.0
	if not _combat.lancer("bond"):
		return Vector2.ZERO
	for i in 900:
		await physics_frame
		haut = maxf(haut, _joueur.global_position.y - sol)
		if not _pouvoirs.en_bond():
			return Vector2(haut, i / 60.0)
	return Vector2(haut, 99.0)


func _bond() -> void:
	print("\n-- Le bond de géant --")
	await _au_niveau(4)
	await _style("cape_elfe", "arc")
	await _preparer()
	var saut := await _mesurer_le_bond()
	_verifier(saut.x > 9.5 and saut.x < 10.5 and saut.y > 3.0 and saut.y < 4.5 and _joueur.is_on_floor() and _joueur.chute_max == 0.0, "10 m de haut, %.1f s en l'air (%.1f m)" % [saut.y, saut.x])
	await _preparer()
	_joueur.global_position.y += 8.0
	await physics_frame
	saut = await _mesurer_le_bond()
	_verifier(saut.x > 9.0 and saut.x < 10.5, "relancé à 8 m : jamais plus haut que 10 m (%.1f)" % saut.x)
	await _preparer()
	_joueur.global_position.y += 30.0
	var arrivee := 0.0
	while _pouvoirs._hauteur_sous_les_pieds() > 5.0:
		await physics_frame
	_combat.lancer("bond")
	for i in 600:
		await physics_frame
		if _pouvoirs.en_bond() and _joueur.velocity.y < 0.0:
			arrivee = _joueur.velocity.y
		if not _pouvoirs.en_bond():
			break
	_verifier(arrivee < 0.0 and arrivee >= -4.01, "lâché de 30 m, il se rattrape : %.1f m/s à l'arrivée" % -arrivee)

	await _preparer()
	var cible := await _poser(Vector3(0.0, 0.0, 9.0))
	_combat.lancer("bond")
	await _temps(1.8)
	var haut: float = _pouvoirs._hauteur_sous_les_pieds()
	_verifier(haut > 3.0 and _combat.lancer("tir_puissant"), "il tire en l'air, à %.1f m du sol" % haut)
	await _temps(1.0)
	_verifier(_perdu(cible) >= 110, "et il touche (%d)" % _perdu(cible))
	await _temps(3.0)

	for cas in [["tenue changée", func() -> void: await _porter("torse", "robe_magicien")],
			["mort", func() -> void: _donnees.personnage.modifier_pv(-999999)],
			["tremplin", func() -> void: _joueur.get_node("VolPlane").decoller()]]:
		await _porter("torse", "cape_elfe")
		await _preparer()
		_combat.lancer("bond")
		await _temps(0.8)
		await cas[1].call()
		await _temps(0.1)
		_verifier(_joueur.chute_max == 0.0 and not _pouvoirs.en_bond(), "%s en plein bond : la chute lente s'arrête" % cas[0])
		if cas[0] == "tremplin":
			_verifier(_joueur.get_node("VolPlane").actif(), "et le tremplin emporte comme d'habitude")
			_joueur.get_node("VolPlane").arreter()
		await _laisser_revenir()
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	await _au_niveau(4)
	await _style("cape_elfe", "arc")
	await _preparer()
	_joueur.get_node("VolPlane").decoller()
	await _temps(0.5)
	_verifier(not _combat.lancer("bond"), "pas pendant le vol d'un tremplin")
	_joueur.get_node("VolPlane").arreter()
	await _temps(3.0)


func _bond_et_foule() -> void:
	print("\n-- Le bond au-dessus de la foule --")
	await _porter("arme", "epee")  # sans flèche automatique
	await _preparer()
	_donnees.personnage.invulnerable = true
	var foule: Array = []
	for i in 6:
		var ennemi := await _poser(Vector3(3.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 6.0), 1000, false)
		ennemi.personnage.definir_pv(500)
		foule.append(ennemi)
	await _temps(1.0)
	_combat.lancer("bond")
	var rentres := 0
	var soignes := 0
	while _pouvoirs.en_bond():
		await physics_frame
		for ennemi in foule:
			rentres += 1 if ennemi.etat == ennemi.Etat.RETOUR else 0
			soignes += 1 if ennemi.personnage.obtenir_pv() > 500 else 0
	_verifier(rentres == 0 and soignes == 0, "aucun ne rentre chez lui, aucun ne se soigne (%d, %d)" % [rentres, soignes])
	for i in 10:
		foule.append(await _poser(Vector3(1.5, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 10.0), 1000, false))
	_combat._recharges.clear()
	await _temps(0.5)
	_combat.lancer("bond")
	await _temps(1.0)
	var perche := 0
	for i in 300:
		await physics_frame
		if _pouvoirs._hauteur_sous_les_pieds() < 3.0 and not _joueur.is_on_floor() and absf(_joueur.velocity.y) < 0.1 or _joueur.is_on_floor() and _pouvoirs._hauteur_sous_les_pieds() > 0.6:
			perche += 1
	_verifier(perche < 60 and _pouvoirs._hauteur_sous_les_pieds() < 0.6, "retombé au milieu d'eux, les pieds au sol en moins d'une seconde (%.2f s sur les têtes)" % (perche / 60.0))
	_donnees.personnage.invulnerable = false


func _sol(point: Vector3) -> Vector3:
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 60.0, point + Vector3.DOWN * 60.0, 1, [_joueur.get_rid()]))
	return point if touche.is_empty() else touche.position


# Bondit en courant dans [param cap] et rend la place la plus extrême atteinte, puis l'arrivée.
func _bondir_en_courant(ou: Vector3, cap: float) -> Array:
	await _placer(ou, cap)
	_joueur.global_position = ou
	await _temps(0.2)
	Input.action_press("avancer")
	_combat.lancer("bond")
	var extreme := Vector2.ZERO
	for i in 900:
		await physics_frame
		extreme = extreme.max(Vector2(absf(_joueur.global_position.x), absf(_joueur.global_position.z)))
		if not _pouvoirs.en_bond():
			break
	Input.action_release("avancer")
	await _temps(0.3)
	return [extreme, _joueur.global_position, root.get_node("Sauvegarde").position_valide(_joueur, _joueur.global_position)]


func _bond_et_lieux() -> void:
	print("\n-- Le bond ne sort jamais de la carte --")
	var fautes := []
	for cas in [[Vector3(238.0, 0.0, 0.0), PI / 2.0], [Vector3(-238.0, 0.0, 0.0), -PI / 2.0], [Vector3(0.0, 0.0, 238.0), 0.0], [Vector3(0.0, 0.0, -238.0), PI]]:
		var bond := await _bondir_en_courant(_sol(cas[0]) + Vector3.UP * 0.2, cas[1])
		if bond[0].x >= 244.5 or bond[0].y >= 244.5 or bond[1].y < -10.0:
			fautes.append(bond)
	_verifier(fautes.is_empty(), "aux quatre bords %s" % [fautes])
	# Le mur fait 5,3 m entre deux tours de 11,5 m : on passe par-dessus, jamais au travers.
	for z in [5.0, 10.0]:
		await _placer(Vector3(50.0, 1.0, z), PI / 2.0)
		Input.action_press("avancer")
		_combat.lancer("bond")
		var dedans := INF
		while _pouvoirs.en_bond():
			await physics_frame
			if absf(_joueur.global_position.x - 60.0) < 0.9:
				dedans = minf(dedans, _joueur.global_position.y)
		Input.action_release("avancer")
		await _temps(0.3)
		_verifier((dedans > 5.2 if z == 5.0 else _joueur.global_position.x < 60.0) and root.get_node("Sauvegarde").position_valide(_joueur, _joueur.global_position),
			"%s : jamais au travers, arrivé en x = %.1f" % ["mur du château" if z == 5.0 else "une de ses tours", _joueur.global_position.x])
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("iles", true)
	await _temps(1.0)
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	var ile: Vector4 = iles.positions[0]
	var centre: Vector3 = iles.centre(0)
	var suivante: Vector3 = iles.centre(1)
	var dessous := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(centre + Vector3.DOWN * 9.0, centre + Vector3.DOWN * 80.0, 1, [_joueur.get_rid()]))
	for cas in [["sous une île", dessous.get("position", Vector3.ZERO)], ["sur le toit du donjon", _sol(Vector3(102.0, 0.0, 0.0))]]:
		await _placer(cas[1] + Vector3.UP * 0.2, 0.0)
		_joueur.global_position = cas[1] + Vector3.UP * 0.2
		await _temps(0.3)
		var bond := await _mesurer_le_bond()
		_verifier((bond.x > 9.5 if cas[0] != "sous une île" else bond.x > 3.0) and bond.y < 6.0 and root.get_node("Sauvegarde").position_valide(_joueur, _joueur.global_position), "%s : %.1f m, puis le sol à une place valable %s" % [cas[0], bond.x, _joueur.global_position])
	var vers := suivante - centre
	var d_une_ile := await _bondir_en_courant(centre + Vector3.UP * 0.5, atan2(vers.x, vers.z))
	_verifier(d_une_ile[2], "d'une île à l'autre : il finit au sol, à une place valable %s (île de %.0f m)" % [d_une_ile[1], ile.w])
	await _tremplin_du_sommet(iles)


func _coup_de_dague() -> void:
	print("\n-- Le coup de dague --")
	await _au_niveau(10)
	await _style("cape_elfe", "arbalete")
	await _preparer()
	for cle: String in _donnees.inventaire.vers_dictionnaire():
		if Styles.sans_rarete(cle) in ["dague", "dague_rouillee"]:
			_donnees.inventaire.retirer(cle, _donnees.inventaire.compter(cle))
	var fiche := Catalogue.obtenir_capacite("coup_dague")
	var forces := [_pouvoirs.degats(120, fiche)]
	for cle in ["dague", "dague:legendaire"]:
		_donnees.inventaire.ajouter(cle)
		forces.append(_pouvoirs.degats(120, fiche))
	_verifier(forces == [68, 137, 410], "sans dague 68, dague commune 137, légendaire trois fois plus %s" % [forces])
	_donnees.inventaire.retirer("dague:legendaire")
	_verifier(is_equal_approx(Styles.recharge(_donnees, fiche), 6.0), "prêt en 6 s, quelle que soit la dague")
	var cible := await _poser(Vector3(0.0, 0.0, 2.0))
	var place := cible.global_position
	var squelette: Skeleton3D = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_combat._charges = 0
	_combat.lancer("coup_dague")
	await _temps(0.1)
	_verifier(squelette.has_node("DagueEnMain") and not squelette.get_node("Equipement_arme").visible, "la dague en main, l'arbalète cachée")
	await _temps(0.6)
	_verifier(_perdu(cible) == 137 and cible.global_position.distance_to(place) < 0.5 and _combat._charges == 0, "%d dégâts, sans le pousser (%.1f m) ni charger le coup brutal" % [_perdu(cible), cible.global_position.distance_to(place)])
	_verifier(not squelette.has_node("DagueEnMain") and squelette.get_node("Equipement_arme").visible, "puis l'arbalète revient")
	for cas in [["mort", func() -> void: _combat.tuer(true)], ["étourdi", func() -> void: Etourdissement.appliquer(_joueur, 0.5)], ["tenue changée", func() -> void: await _porter("torse", "cuirasse")],
			["arme changée", func() -> void: await _porter("arme", "arc")]]:
		await _style("cape_elfe", "arbalete")
		await _preparer()
		_combat.lancer("coup_dague")
		await _temps(0.1)
		await cas[1].call()
		await _temps(0.05)
		_verifier(not squelette.has_node("DagueEnMain") and squelette.get_node("Equipement_arme").visible, "%s en plein geste : plus de dague en main" % cas[0])
		if cas[0] == "mort":
			await _laisser_revenir()
		else:
			await _temps(1.0)
		await _au_niveau(10)
	await _style("cape_elfe", "arc")
	await _preparer()
	cible = await _poser(Vector3(0.0, 0.0, 10.0), 50000)  # encore devant lui après la traversée
	_joueur.get_node("Ciblage").choisir(cible)
	_combat.lancer("coup_dague")
	await _temps(0.6)
	var apres := _perdu(cible)
	await _temps(2.0)
	_verifier(_perdu(cible) > apres, "et l'arc tire de nouveau tout seul (%d)" % (_perdu(cible) - apres))


func _esquive() -> void:
	print("\n-- L'esquive --")
	await _au_niveau(8)
	await _style("cape_elfe", "arc")
	for cartes in [0, 4]:
		_donnees.ameliorations.charger_dictionnaire({"acquises": {"vitesse": cartes} if cartes > 0 else {}, "paliers_choisis": 1})
		await _placer(PLAINE, PI)
		Input.action_press("avancer")
		_combat.lancer("esquive")
		await _temps(0.2)
		var allure := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
		Input.action_release("avancer")
		var attendue := 23.0 * pow(1.08, cartes)
		_verifier(absf(allure - attendue) < attendue * 0.03, "avec %d carte(s) de vitesse : %.1f m/s" % [cartes, allure])
		await _placer(Vector3(40.0, 1.0, 5.0), PI / 2.0)
		Input.action_press("avancer")
		_combat.lancer("esquive")
		await _temps(2.9)
		var mur := _joueur.global_position.x
		await _placer(_sol(Vector3(210.0, 0.0, 0.0)) + Vector3.UP * 0.2, PI / 2.0)
		_joueur.global_position = _sol(Vector3(210.0, 0.0, 0.0)) + Vector3.UP * 0.2
		_combat.lancer("esquive")
		await _temps(2.9)
		Input.action_release("avancer")
		_verifier(mur < 60.0 and _joueur.global_position.x < 244.5, "à cette vitesse, ni le mur du château ni le bord de la carte (%.1f et %.1f)" % [mur, _joueur.global_position.x])
		for cap in [1.3799, 1.3799 + PI]:
			var ou := Vector3(209.287, 4.12, 204.352)
			await _placer(ou if cap < PI else ou + Vector3(sin(1.3799), 0.0, cos(1.3799)) * 16.5 + Vector3.UP * 12.0, cap)
			await _temps(1.0)
			Input.action_press("avancer")
			_combat.lancer("esquive")
			await _temps(1.5)
			Input.action_release("avancer")
			var sol := _sol(_joueur.global_position)
			_verifier(_joueur.global_position.y > sol.y - 0.3, "pente de 32° : jamais sous le sol (%.1f au-dessus)" % (_joueur.global_position.y - sol.y))
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 1})
	await _placer(PLAINE, 0.0)
	_donnees.personnage.invulnerable = true
	for i in 10:
		await _poser(Vector3(1.6, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 10.0), 50000, false)
	_joueur.get_node("Ciblage").choisir(_ennemis[2])
	await _temps(1.0)
	var fleches := [0]
	var noter := func(n: Node) -> void: fleches[0] += 1 if n.is_in_group("projectiles_joueur") else 0
	node_added.connect(noter)
	var depart := _joueur.global_position
	Input.action_press("avancer")
	_combat.lancer("esquive")
	await _temps(1.0)
	_verifier(_a_plat(_joueur.global_position - depart) > 15.0, "entouré de 10 squelettes, il sort (%.1f m en une seconde)" % _a_plat(_joueur.global_position - depart))
	Input.action_release("avancer")
	_joueur.cap = PI
	await _temps(1.9)
	node_added.disconnect(noter)
	_verifier(fleches[0] >= 2, "l'arc tire pendant ce temps (%d flèches)" % fleches[0])
	_donnees.personnage.invulnerable = false
	_verifier(_combat.recharge_restante("esquive") > 25.0, "toutes les 30 secondes")


func _fin_d_esquive() -> void:
	print("\n-- La fin de l'esquive --")
	var chevalier := _joueur.get_node("Knight")
	for cas in [["après 3 s", func() -> void: await _temps(3.05)], ["tenue changée", func() -> void: await _porter("torse", "robe_magicien")],
			["mort", func() -> void: _donnees.personnage.definir_pv(0)]]:
		_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
		await _au_niveau(8)
		await _style("cape_elfe", "arc")
		await _preparer()
		var voisin := await _poser(Vector3(3.0, 0.0, 0.0))
		_combat.lancer("esquive")
		await _temps(0.3)
		var pendant: bool = _donnees.personnage.protege and voisin in _joueur.get_collision_exceptions() \
			and chevalier.find_children("*_Body", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_override != null)
		await cas[1].call()
		var apres: bool = not _donnees.personnage.protege and not voisin in _joueur.get_collision_exceptions() and _combat.facteur_vitesse() == 1.0 \
			and chevalier.find_children("*_Body", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_override == null)
		_verifier(pendant and apres, "%s : protection, foule, vitesse et allure comme avant" % cas[0])
		if cas[0] == "mort":
			await _laisser_revenir()
		else:
			await _temps(0.2)
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	await _au_niveau(8)
	await _style("cape_elfe", "arc")
	await _preparer()
	var proche := await _poser(Vector3(3.0, 0.0, 0.0))
	_combat.lancer("bond")
	await _temps(1.0)
	_combat.lancer("esquive")
	await _temps(1.0)
	var valable: bool = root.get_node("Sauvegarde").position_valide(_joueur, _joueur.global_position)
	await _temps(3.0)
	_verifier(valable and not _donnees.personnage.protege and not proche in _joueur.get_collision_exceptions() and _joueur.is_on_floor(), "esquive en plein bond : les deux finissent, rien ne reste")
	await _preparer()
	_donnees.personnage.invulnerable = true
	_combat._recharges.clear()
	_combat.lancer("esquive")
	await _temps(2.0)
	for i in 10:
		await _poser(Vector3(0.7, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 10.0), 50000)
	await _temps(0.8)
	var place := _joueur.global_position
	await _temps(0.8)
	_verifier(_joueur.global_position.distance_to(place) < 1.0, "finie au milieu de dix squelettes, il n'est pas projeté (%.2f m)" % _joueur.global_position.distance_to(place))
	_donnees.personnage.invulnerable = false


# Le magicien au niveau 6, seul en plaine.
func _mage_au_tourbillon() -> void:
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	await _au_niveau(8)
	await _style("robe_magicien", "baton")
	await _preparer()


func _tourbillon() -> void:
	print("\n-- Le tourbillon --")
	await _mage_au_tourbillon()
	_verifier(_barre()[3] == "tourbillon" and Styles.niveau_du_sort("tourbillon") == 6, "au niveau 6, touche 4 %s" % [_barre()])
	var pris := []
	for i in 12:
		pris.append(await _poser(Vector3(3.0 + i * 6.5 / 11.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 12.0)))
	var loin := await _poser(Vector3(0.0, 0.0, 11.0))
	var avant := loin.global_position
	var centre := _joueur.global_position
	await _temps(0.2)
	_verifier(_combat.lancer("tourbillon"), "il part, sans préparation")
	await _temps(2.0)
	var ecarts := pris.map(func(e: Node3D) -> float: return snappedf(_a_plat(e.global_position - centre), 0.1))
	_verifier(ecarts.max() < 3.0, "12 squelettes à moins de 3 m du centre %s" % [ecarts])
	_verifier(pris.all(func(e: Node) -> bool: return _perdu(e) == 0), "sans une blessure")
	_verifier(_a_plat(loin.global_position - avant) < 0.05, "à 11 m, rien ne bouge")
	await _temps(0.3)
	_verifier(current_scene.find_children("Tourbillon*", "", true, false).is_empty(), "deux secondes, puis il disparaît")
	print("  ceux que rien n'ébranle, les murs, la hauteur")
	await _preparer()
	var solide := await _poser(Vector3(6.0, 0.0, 0.0))
	var gardien: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.has_method("repoussable") and not e.repoussable() and not e.is_in_group("boss") and e is CharacterBody3D)[0]
	var chez_lui := gardien.global_position
	gardien.set_physics_process(false)
	gardien.global_position = _joueur.global_position + Vector3(0.0, 0.0, -8.0)
	var sa_place := gardien.global_position
	var evenement: Node = get_first_node_in_group("evenement_manche")
	await evenement._presenter("boss", true)
	var boss: Node3D = get_first_node_in_group("boss")
	boss.set_physics_process(false)
	boss.global_position = _joueur.global_position + Vector3(0.0, 0.0, 8.0)
	var place := boss.global_position
	await _temps(0.2)
	_combat._recharges.clear()
	_combat.lancer("tourbillon")
	await _temps(1.5)
	_verifier(boss.global_position.distance_to(place) < 0.05 and gardien.global_position.distance_to(sa_place) < 0.05
		and _a_plat(solide.global_position - _joueur.global_position) < 3.0, "ni Cethiel ni un gardien ne bougent, le squelette si")
	gardien.global_position = chez_lui
	gardien.set_physics_process(true)
	boss.global_position = Vector3(0.0, 0.0, 180.0)
	await _placer(Vector3(57.0, 1.0, 5.0), 0.0)
	var derriere := await _poser(Vector3.ZERO)
	derriere.global_position = _sol(Vector3(63.0, 0.0, 5.0)) + Vector3.UP * 0.1
	await _temps(0.3)
	_combat.lancer("tourbillon")
	await _temps(1.5)
	_verifier(derriere.global_position.x > 61.0, "derrière le mur du château, il y reste (x = %.1f)" % derriere.global_position.x)


func _tourbillon_et_suite() -> void:
	print("\n-- Tourbillon, téléportation, boule de feu --")
	await _mage_au_tourbillon()
	var groupe := []
	for i in 12:
		var squelette := await _poser(Vector3(3.0 + i % 3 * 2.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 12.0), 50000, false)
		groupe.append(squelette)
		squelette.provoquer(20.0)
	var centre := _joueur.global_position
	var blessures := []  # à quelle seconde
	var debut := [Time.get_ticks_msec(), Engine.get_physics_frames()]
	var noter := func(pv: int, pv_max: int) -> void: if pv < pv_max: blessures.append((Engine.get_physics_frames() - debut[1]) / 60.0)
	_combat.lancer("tourbillon")
	await _temps(0.1)
	_donnees.personnage.restaurer_tout()
	_donnees.personnage.pv_change.connect(noter)
	for i in 11:
		await _temps(0.5)
		_donnees.personnage.restaurer_tout()  # il doit survivre à la suite
	_donnees.personnage.pv_change.disconnect(noter)
	var perdues := blessures.filter(func(t: float) -> bool: return t < 2.9)
	_verifier(perdues.is_empty() and not blessures.is_empty(), "aucun coup pendant 3 s, puis ils frappent de nouveau (à %.1f s)" % (blessures[0] if not blessures.is_empty() else -1.0))
	await _preparer()
	groupe.clear()
	for i in 12:
		groupe.append(await _poser(Vector3(4.0 + i % 3 * 2.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 12.0), 50000))
	centre = _joueur.global_position
	_combat.lancer("tourbillon")
	await _temps(1.6)
	_combat.lancer("teleportation")
	await _temps(0.2)
	var sorti := _a_plat(_joueur.global_position - centre)
	_joueur.cap = atan2(centre.x - _joueur.global_position.x, centre.z - _joueur.global_position.z)
	_joueur.get_node("CameraPivot").rotation.y = _joueur.cap + PI
	_joueur.get_node("Ciblage").choisir(groupe[0])
	_combat._occupe = 0.0
	_combat._recharges.clear()
	var lancee: bool = _combat.lancer("boule_de_feu")
	await _temps(3.5)
	var touches := groupe.filter(func(e: Node) -> bool: return _perdu(e) > 0).size()
	_verifier(sorti > 13.0 and lancee and touches == 12, "il sort à %.1f m, et la boule de feu en touche %d sur 12" % [sorti, touches])


# Trente flèches qui touchent ensemble : seuls les premiers sons comptent.
func _trop_de_sons() -> void:
	print("\n-- Pas plus de sons qu'on n'en entend --")
	var sons: Node = root.get_node("Sons")
	var plafond := int(Catalogue.reglage("sons_par_image"))
	var partis := []
	for image in 2:
		await physics_frame
		partis.append(0)
		for i in 30:
			if sons.jouer("arbalete_impact", _joueur.global_position) != null:
				partis[image] += 1
	_verifier(plafond > 0 and partis == [plafond, plafond], "30 demandés, %s joués, image après image" % [partis])
	sons._dernier.clear()
	_verifier(sons.jouer("refus") != null, "un son d'interface passe toujours")
	var ailleurs := []
	for carte in ["", "essai", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		ailleurs.append(int(Catalogue.reglage("sons_par_image")))
	_revenir_a_jeanzantest()
	_verifier(ailleurs == [0, plafond, plafond], "la même limite sur la carte d'essai, aucune sur la carte de jeu %s" % [ailleurs])
	var tourbillon := Catalogue.obtenir_capacite("tourbillon")
	var phrases := ["", "guerrier", "elfe", "mage"].map(func(style: String) -> String: return Styles.explication(tourbillon, style))
	_verifier(phrases[0].ends_with("pendant 2 s.") and phrases[1].ends_with(", puis charge.") and phrases[2].ends_with(", puis bondis.") and phrases[3].ends_with(", puis téléporte-toi."),
		"le tourbillon dit quoi faire ensuite : %s" % phrases[3])


# Mort, il revient au départ. Sur Jeanzantest, l'écran de fin attend d'abord
# « Recommencer » (vagues_chateau.gd).
func _laisser_revenir() -> void:
	await _temps(2.0)
	_passer_l_ecran_de_fin()
	await _temps(4.0)


# Une pression, un sort. Rend [secondes avant le départ du second (-1 : perdu), le
# premier a-t-il fait son effet, le mana du premier].
func _enchainer(premier: String, second: String, apres: float, coupure := Callable()) -> Array:
	await _preparer()
	_pouvoirs._instantanee_dans = 99.0
	_combat._charges = 99
	_pouvoirs.remplir_la_jauge()
	var cible := await _poser(Vector3(0.0, 0.0, 2.4), 90000)
	_joueur.get_node("Ciblage").choisir(cible)
	await _temps(0.05)
	var partis := {}
	var appliques := {}
	var noter := func(c: Dictionary) -> void: partis[c["id"]] = Engine.get_physics_frames()
	var noter_effet := func(c: Dictionary) -> void: appliques[c["id"]] = true
	_combat.capacite_lancee.connect(noter)
	_combat.capacite_appliquee.connect(noter_effet)
	_combat.lancer(premier)
	await _temps(apres)
	var presse := Engine.get_physics_frames()
	partis.erase(second)
	_combat.lancer(second)
	if coupure.is_valid():
		await coupure.call()
	await _temps(1.0)
	_combat.capacite_lancee.disconnect(noter)
	_combat.capacite_appliquee.disconnect(noter_effet)
	return [(partis[second] - presse) / 60.0 if partis.has(second) else -1.0, appliques.has(premier), cible]


func _aucun_appui_perdu() -> void:
	print("\n-- Aucun appui perdu : bouger ou se défendre pendant un autre sort --")
	const URGENTS := ["charge", "blocage", "bond", "coup_dague", "esquive", "teleportation", "bouclier_magique", "tourbillon", "baiser_dragon"]
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	await _au_niveau(10)
	await _porter("bouclier", "ecu")
	var perdus := []
	var gaches := []
	var lents := []
	var essais := 0
	for paire in [["cape_elfe", "arc"], ["cape_elfe", "arbalete"], ["robe_magicien", "baton"], ["cuirasse", "epee"], ["cuirasse", "hache"]]:
		await _style(paire[0], paire[1])
		var barre := _barre()
		for premier: String in barre:
			var prepare: bool = Catalogue.obtenir_capacite(premier).get("incantation_s", 0.0) > 0.0
			for second: String in barre.filter(func(id: String) -> bool: return id in URGENTS and id != premier):
				if premier == "blocage":  # une garde, pas un geste : elle a ses règles
					continue
				for apres in [0.05, 0.3]:
					essais += 1
					var fait := await _enchainer(premier, second, apres)
					var nom := "%s, %s puis %s à %.2f s" % [paire[1], premier, second, apres]
					if fait[0] < 0.0:
						perdus.append(nom)
					elif fait[0] > 0.45:
						lents.append("%s : %.2f s" % [nom, fait[0]])
					var coupe: bool = premier == "coup_simple" and second == "charge"
					if not fait[1] and not prepare and not coupe:
						gaches.append(nom)
	_verifier(perdus.is_empty(), "%d enchaînements, aucun appui perdu %s" % [essais, perdus])
	_verifier(lents.is_empty(), "le second part en moins d'une demi-seconde %s" % [lents])
	_verifier(gaches.is_empty(), "le premier, déjà payé, porte toujours %s" % [gaches])
	await _porter("bouclier", "")
	await _style("robe_magicien", "baton")
	await _preparer()
	_pouvoirs._instantanee_dans = 99.0
	_joueur.get_node("Ciblage").choisir(await _poser(Vector3(0.0, 0.0, 8.0), 90000))
	_combat.lancer("boule_de_feu")
	await _temps(0.2)
	_donnees.personnage.definir_mana(5)
	_combat.lancer("tourbillon")
	_verifier(_combat.incante(), "sans assez de mana, la préparation continue")


func _appui_garde_oublie() -> void:
	print("  un appui gardé ne survit ni à la mort, ni à un étourdissement, ni à une autre tenue, ni au tremplin")
	var fautes := []
	for cas in [["cape_elfe", "arc", "tir_puissant", "esquive"], ["cape_elfe", "arc", "tir_puissant", "bond"], ["cuirasse", "epee", "coup_brutal", "charge"]]:
		for coupure in [["mort", func() -> void: _donnees.personnage.definir_pv(0)], ["étourdi", func() -> void: Etourdissement.appliquer(_joueur, 0.5)],
				["tenue", func() -> void: await _porter("torse", "robe_magicien")], ["tremplin", func() -> void: _joueur.get_node("VolPlane").decoller()]]:
			await _au_niveau(10)
			await _style(cas[0], cas[1])
			var fait := await _enchainer(cas[2], cas[3], 0.05, coupure[1])
			if fait[0] >= 0.0 or _combat._appui_garde != "" or _pouvoirs.en_bond() or _pouvoirs.en_esquive() or _pouvoirs.en_charge():
				fautes.append("%s puis %s, %s" % [cas[2], cas[3], coupure[0]])
			_joueur.get_node("VolPlane").arreter()
			if coupure[0] == "mort":
				await _laisser_revenir()
			else:
				await _temps(0.5)
	_verifier(fautes.is_empty(), "rien ne part %s" % [fautes])


func _espace_pendant_le_bond() -> void:
	print("\n-- Espace pendant le bond --")
	await _au_niveau(10)
	await _style("cape_elfe", "arc")
	var hauteurs := {}
	for quand in [0.05, 0.2, 0.4, 0.8]:
		await _preparer()
		var sol := _joueur.global_position.y
		var haut := 0.0
		_combat.lancer("bond")
		for i in 90:
			if i == roundi(quand * 60):
				Input.action_press("sauter")
			await physics_frame
			if i == roundi(quand * 60) + 2:
				Input.action_release("sauter")
			haut = maxf(haut, _joueur.global_position.y - sol)
		hauteurs[quand] = snappedf(haut, 0.1)
	_verifier(hauteurs.values().all(func(h: float) -> bool: return h >= 10.0 and h < 12.0), "jamais moins haut que sans y toucher %s" % [hauteurs])
	await _preparer()
	_combat.lancer("bond")
	await _temps(0.2)
	Input.action_press("sauter")
	await _temps(0.05)
	Input.action_release("sauter")
	await _temps(1.2)
	var avant := _joueur.velocity.y
	Input.action_press("sauter")
	await _temps(0.05)
	Input.action_release("sauter")
	_verifier(avant < 0.0 and _joueur.velocity.y > 5.0, "le double saut reste pour la descente")
	await _temps(4.0)


func _arbalete_lourde() -> void:
	print("\n-- L'arbalète : lente, et lourde --")
	await _au_niveau(10)
	await _style("cape_elfe", "arbalete")
	var tir: Dictionary = _pouvoirs.adapter(Catalogue.obtenir_capacite("tir_rapide"))
	_verifier(tir["nom"] == "Tir lourd" and is_equal_approx(tir["delai_recharge"], 2.0) and _pouvoirs.degats(int(tir["degats"]), tir) == 325, "un carreau de %d toutes les %.1f s" % [_pouvoirs.degats(int(tir["degats"]), tir), tir["delai_recharge"]])
	var multiple := Catalogue.obtenir_capacite("tir_multiple")
	_verifier(_pouvoirs.degats(int(multiple["degats"]), multiple) == 133 and is_equal_approx(_pouvoirs.adapter(multiple)["delai_recharge"], 8.0), "le tir multiple n'a pas changé")
	var sons := {}
	for arme in ["arbalete", "arc"]:
		await _style("cape_elfe", arme)
		await _preparer()
		_joueur.get_node("Ciblage").choisir(null if arme == "arbalete" else await _poser(Vector3(0.0, 0.0, 9.0), 90000))
		var entendu := []
		var noter := func(n: Node) -> void:
			if n.is_in_group("projectiles_joueur") and "son" in n:
				entendu.append(n.son)
		node_added.connect(noter)
		if arme == "arbalete":
			_combat.lancer("tir_rapide")
		await _temps(2.5)
		node_added.disconnect(noter)
		sons[arme] = entendu.slice(0, 1)
	_verifier(sons == {"arbalete": ["tir_lourd"], "arc": ["arbalete"]}, "un son plus grave, pour elle seule : l'arc garde le sien %s" % [sons])
	Catalogue.choisir_reglages("essai")
	var ailleurs := Catalogue.obtenir_capacite("tir_rapide")
	_verifier(ailleurs["nom"] == "Tir rapide" and ailleurs["delai_recharge"] == 0.8 and ailleurs["degats"] == 25, "la carte d'essai garde le sien")
	_revenir_a_jeanzantest()


func _meteores_dans_la_foule() -> void:
	print("\n-- Le bruit des météores dans la foule --")
	await _au_niveau(10)
	await _style("robe_magicien", "baton")
	await _preparer()
	for i in 12:
		await _poser(Vector3(-2.0 + i % 4 * 1.3, 0.0, 10.5 + i / 4 * 1.3), 90000)
	var sons: Node = root.get_node("Sons")
	var impacts: Array = sons.evenements["boule_de_feu_impact"]["fichiers"]
	var nombre := int(Catalogue.obtenir_capacite("pluie_meteores")["nombre"])
	for lecteur: AudioStreamPlayer3D in sons._lecteurs_3d:
		lecteur.stop()
	var entendus := 0
	_pouvoirs.remplir_la_jauge()
	_combat.lancer("pluie_meteores")
	for i in 400:
		await physics_frame
		for lecteur: AudioStreamPlayer3D in sons._lecteurs_3d:
			if lecteur.playing and lecteur.stream != null and lecteur.stream.resource_path in impacts:
				entendus += 1
				lecteur.stop()  # le même ne compte qu'une fois
	# Tous les lecteurs pris, un autre bruit de la même image vole parfois le sien.
	_verifier(entendus >= nombre - 2, "les explosions s'entendent au milieu de 12 squelettes : %d sur %d" % [entendus, nombre])


func _bandeau_et_panneaux() -> void:
	print("\n-- Le bandeau attend qu'on ferme le profil --")
	var annonce: Node = current_scene.get_node("AnnonceSort")
	var hud: Node = current_scene.get_node("Hud")
	annonce._file.clear()
	annonce._reste = 0.0
	await _temps(0.1)
	annonce._file.append("teleportation")
	await _temps(0.1)
	var ouvert: bool = annonce._panneau.visible
	var reste: float = annonce._reste
	hud._basculer_panneau(hud.panneau_profil)
	await _temps(1.0)
	_verifier(ouvert and not annonce._panneau.visible and is_equal_approx(annonce._reste, reste), "caché pendant qu'on lit, et son temps s'arrête")
	hud._basculer_panneau(hud.panneau_profil)
	await _temps(0.1)
	_verifier(annonce._panneau.visible, "refermé, il revient")


# Il ne s'allume qu'une fois Cethiel mort : un bond qui y retombe ne l'emporte pas avant.
func _tremplin_du_sommet(iles: Node3D) -> void:
	var evenement := get_first_node_in_group("evenement_manche")
	var tremplins := iles.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get("eteint") != null)
	var emportes := []
	for combat in [true, false]:
		evenement._preparer_le_tremplin(combat)
		await _temps(0.2)
		var eteint: bool = tremplins[0].eteint
		await _placer(tremplins[0].global_position + Vector3(0.0, 0.3, 0.0), 0.0)
		_joueur.global_position = tremplins[0].global_position + Vector3(0.0, 0.3, 0.0)
		var emporte := false
		_combat._recharges.clear()
		_combat.lancer("bond")
		for i in 270:
			await physics_frame
			emporte = emporte or _joueur.get_node("VolPlane").actif()
		emportes.append([eteint, emporte])
		_joueur.get_node("VolPlane").arreter()
		await _temps(0.5)
	_verifier(emportes == [[true, false], [false, true]], "le tremplin du sommet : éteint tant que Cethiel vit, allumé ensuite %s" % [emportes])


func _armure() -> void:
	print("\n-- L'armure, par pièce et par couleur --")
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	await _au_niveau(10)
	await _style("cuirasse", "epee")
	var recu := func() -> int:
		_donnees.personnage.restaurer_tout()
		_combat.recevoir_degats(1000)
		var perte: int = _donnees.personnage.obtenir_pv_max() - _donnees.personnage.obtenir_pv()
		_donnees.personnage.restaurer_tout()
		return perte
	var completes := []
	for rarete in ["commun", "peu_commun", "rare", "epique", "legendaire"]:
		for piece in [["torse", "cuirasse"], ["casque", "casque"], ["bouclier", "ecu"]]:
			await _porter(piece[0], Butin.cle(piece[1], rarete))
		completes.append(recu.call())
	_verifier(completes == [550, 500, 450, 400, 350], "équipement complet, un coup de 1000 enlève %s" % [completes])
	await _porter("torse", "cuirasse:legendaire")
	await _porter("casque", "casque")
	await _porter("bouclier", "ecu:rare")
	_verifier(recu.call() == 1000 - 390 - 90 - 110, "couleurs mélangées : la somme des parts (%d)" % recu.call())
	var totaux: Dictionary = current_scene.get_node("Hud").fournisseur_donnees.obtenir_totaux()
	_verifier(is_equal_approx(totaux["reduction"], 0.59) and "Armure : 59 % des coups arrêtés" in current_scene.get_node("Hud")._texte_totaux(totaux, "  "), "le profil dit la vraie part")
	await _porter("casque", "")
	await _porter("bouclier", "")
	await _porter("torse", "cuirasse")
	_verifier(recu.call() == 730, "la cuirasse seule : %d" % recu.call())
	var dits := {}
	for cle in ["cuirasse", "cuirasse:legendaire", "casque:rare", "ecu"]:
		dits[cle] = current_scene.get_node("Hud").fournisseur_donnees._effets(Catalogue.obtenir_objet(cle)).filter(func(l: String) -> bool: return l.begins_with("Arrête") or l.begins_with("Armure"))
	_verifier(dits == {"cuirasse": ["Arrête 27 % des coups"], "cuirasse:legendaire": ["Arrête 39 % des coups"], "casque:rare": ["Arrête 11 % des coups"], "ecu": ["Arrête 9 % des coups"]}, "chaque pièce dit la sienne %s" % [dits])
	_verifier(not "moitié" in str(Catalogue.obtenir_objet("cuirasse")["description"]), "la cuirasse ne parle plus de moitié : %s" % Catalogue.obtenir_objet("cuirasse")["description"])

	print("  avec les cartes, 75 % au plus")
	var maximum := int(Catalogue.obtenir_amelioration("armure")["maximum"])
	for cas in [["cuirasse:legendaire", "casque:legendaire", "ecu:legendaire"], ["", "", ""]]:
		for i in 3:
			await _porter(["torse", "casque", "bouclier"][i], cas[i])
		_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2 + maximum * 3, "acquises": {"armure": maximum * 3}})
		await _temps(0.1)
		var cartes: float = Styles.valeur(_donnees, "armure", 1.0)
		var attendu := maxi(roundi(1000.0 * maxf(0.25, (0.35 if cas[0] != "" else 1.0) * cartes)), 1)
		_verifier(recu.call() == attendu, "%s : %d, cartes %.2f" % ["tout en orange" if cas[0] != "" else "sans armure", recu.call(), cartes])
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	var sans_part := Catalogue.lister_objets().filter(func(o: Dictionary) -> bool:
		return int(o.get("armure", 0)) > 0 and o.get("systeme", "") == "" and Styles.armure_de(o["id"]) == 0.0).map(func(o: Dictionary) -> String: return o["id"])
	_verifier(sans_part.is_empty(), "aucune pièce oubliée %s" % [sans_part])
	await _porter("torse", "cuirasse")
	var ailleurs := []
	for carte in ["", "essai"]:
		Catalogue.choisir_reglages(carte)
		ailleurs.append(is_equal_approx(_donnees.personnage.reduction_armure(), minf(_donnees.personnage.armure_portee() / (Catalogue.facteur_de_niveau(10) if Catalogue.systeme_actif("butin_a_niveau") else 1.0) * float(Catalogue.reglages_butin()["reduction_par_point_armure"]), float(Catalogue.reglages_butin()["reduction_armure_max"]))))
	_revenir_a_jeanzantest()
	_verifier(ailleurs == [true, true], "les deux autres cartes gardent leur calcul")


# Les montants retirés par chaque sort à un squelette et au même, de la famille voulue.
func _montants(id: String, famille: String) -> Array:
	await _preparer()
	_pouvoirs._instantanee_dans = 99.0
	_combat._charges = 99
	_combat._occupe = 0.0
	var loin := 12.0 if id == "pluie_meteores" else 1.9
	var recus := [{}, {}]
	for i in 2:
		var ennemi := await _poser(Vector3(-0.45 + i * 0.9, 0.0, loin), 900000)
		ennemi.donnees = ennemi.donnees.duplicate()
		if i == 1:
			ennemi.donnees["famille"] = famille
		ennemi.personnage.pv_change.connect(func(pv: int, _max: int) -> void:
			recus[i][ennemi.get_meta("pv", 900000) - pv] = true
			ennemi.set_meta("pv", pv))
	for visee in 2:
		for sort: String in ["auto_attaque", "tir_puissant", "tir_rapide"]:
			_pouvoirs._fleches[sort] = Styles.fleche_doree_toutes_les("cape_elfe") - 1
		_combat._recharges.clear()
		_combat._occupe = 0.0
		_pouvoirs._instantanee_dans = 99.0
		_joueur.get_node("Ciblage").choisir(_ennemis[visee])
		_pouvoirs.remplir_la_jauge()
		if id != "auto":
			_combat.lancer(id)
		await _temps(6.0 if Catalogue.obtenir_capacite(id).get("ultime", false) else 2.6)
	return recus.map(func(r: Dictionary) -> Array:
		var liste := r.keys()
		liste.sort()
		return liste)


func _contre_les_dragons() -> void:
	print("\n-- Contre les dragons : elfe et magicien aussi --")
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	await _au_niveau(10)
	var fautes := []
	for cas in [["robe_magicien", "baton", ["boule_de_feu", "baiser_dragon", "pluie_meteores"], 1.25],
			["cape_elfe", "arc", ["auto", "tir_puissant", "tir_multiple", "coup_dague", "pluie_fleches"], 1.1],
			["cape_elfe", "arbalete", ["tir_rapide", "tir_multiple"], 1.1],
			["cuirasse", "epee", ["coup_simple", "coup_brutal", "charge", "lancer_hache"], 1.5],
			["cuirasse", "arbalete", ["tir_rapide", "tir_multiple"], 1.5], ["cape_elfe", "epee", ["coup_simple"], 1.1], ["", "baton", ["boule_de_feu", "baiser_dragon"], 1.0]]:
		await _style(cas[0], cas[1])
		for id: String in cas[2]:
			var recus := await _montants(id, "dragon")
			# Une flèche dorée ne tombe pas toujours sur les deux : le double est admis à l'arc.
			var bases: Array = recus[0].duplicate()
			if cas[1] == "arc":
				bases.append_array(recus[0].map(func(m: int) -> float: return m * float(Styles.reglages()["fleche_doree"]["facteur"])))
			var attendus: Array = bases.map(func(m: float) -> int: return roundi(m * cas[3]))
			if recus[0].is_empty() or recus[1].is_empty() or recus[1].any(func(m: int) -> bool: return not attendus.any(func(a: int) -> bool: return absi(a - m) <= 1)):
				fautes.append("%s %s, %s : %s au lieu de %s" % [cas[0], cas[1], id, recus[1], attendus])
	_verifier(fautes.is_empty(), "chaque sort une seule fois : magicien × 1,25, elfe × 1,1, chevalier × 1,5, avec toute arme %s" % [fautes])
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("boss", true)
	var vert: Node3D = load("res://scripts/dragon_cible.gd").new(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/dragon_combat.json")))
	var gardien := {"famille": "gardien"}
	var facteurs := {}
	for cas in [["robe_magicien", "baton"], ["cape_elfe", "arc"], ["cuirasse", "epee"], ["cape_elfe", "epee"]]:
		await _style(cas[0], cas[1])
		var contre := Styles.contre(_donnees)
		facteurs[cas[0] + " " + cas[1]] = [Explosion.force_contre(get_first_node_in_group("boss"), 1000, contre), Explosion.force_contre(vert, 1000, contre), roundi(1000 * float(contre.get(gardien["famille"], 1.0)))]
	vert.free()
	_verifier(facteurs == {"robe_magicien baton": [1250, 1250, 1000], "cape_elfe arc": [1100, 1100, 1000], "cuirasse epee": [1500, 1500, 1500], "cape_elfe epee": [1100, 1100, 1000]},
		"Cethiel, le dragon vert, un gardien %s" % [facteurs])
	var dit := {}
	for id in ["robe_magicien", "cape_elfe", "cuirasse"]:
		dit[id] = Styles.precision(Catalogue.obtenir_objet(id))
	_verifier("+25 % de dégâts contre les dragons" in dit["robe_magicien"] and "+10 % de dégâts contre les dragons" in dit["cape_elfe"] and "+50 % de dégâts contre les dragons" in dit["cuirasse"], "l'info-bulle le dit %s" % [dit])
