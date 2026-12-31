extends "res://scripts/test_tir_tenu.gd"
## =============================================================================
## test_quatre_coups_magicien.gd — Boule de feu tenue, souffle allumé et Rocher de feu
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups_magicien.gd
## La touche 1 gardée enfoncée, ce que les touches 2 et 4 font de plus allumées, et la carte
## du Rocher. La règle commune est dans test_quatre_coups.gd, les vraies touches du clavier
## viennent de test_tir_tenu.gd.

const BOULE := "boule_de_feu"
const BAISER := "baiser_dragon"
const ROCHER := "rocher_de_feu"
const ASPIRANT := "rocher_aspirant"
const Brulure := preload("res://scripts/brulure.gd")

var _quatre: Node:
	get:
		return _pouvoirs.quatre_coups


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_combat.capacite_lancee.connect(func(c: Dictionary) -> void: _departs.append([c["id"], _seconde(), c.has("fois")]))
	_combat.capacite_refusee.connect(func(_c: Dictionary) -> void: _refus += 1)
	_combat.mana_insuffisant.connect(func(_c: Dictionary) -> void: _refus += 1)
	await _la_boule_tenue()
	await _les_memes_degats_qu_avant()
	await _tout_ce_qui_l_accelere()
	await _les_autres_touches_passent()
	await _aucun_appui_perdu()
	await _loin_de_sa_cible()
	await _en_fuyant()
	await _le_souffle_allume()
	await _il_enflamme()
	await _deux_brulures()
	await _une_foule_qui_brule()
	await _la_touche_4_de_la_robe()
	await _trois_secondes()
	await _ce_qui_l_interrompt()
	await _ou_il_tombe()
	await _ce_qu_il_blesse()
	await _allume_tout_de_suite()
	await _on_le_voit_venir()
	await _sur_un_dragon_en_vol()
	await _la_carte_qui_aspire()
	await _il_aspire_la_foule()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Le bâton et cette tenue, personne autour, aucun point, tout est prêt.
func _en_mage(tenue := "robe_magicien", gauche := "") -> void:
	_touche(KEY_1, false)
	_s_equiper({"arme": "baton", "torse": tenue, "bouclier": gauche, "casque": ""})
	await _preparer()
	_repartir()


func _repartir() -> void:
	_departs.clear()
	_refus = 0
	_depart_s = _seconde()


# --- La boule de feu tenue --------------------------------------------------------------

# Garde la vraie touche 1 enfoncée. Ce qui est parti.
func _garder(secondes: float) -> int:
	_touche(KEY_1, true)
	await _temps(secondes)
	_touche(KEY_1, false)
	return _parties(BOULE).size()


func _la_boule_tenue() -> void:
	print("\n-- Boule de feu : une par seconde tant qu'on garde la touche 1 --")
	await _en_mage("cuirasse")
	var cible := await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	_touche(KEY_1, true)
	await _temps(0.1)
	_touche(KEY_1, false)
	await _temps(3.0)
	_verifier(_parties(BOULE).size() == 1 and _perdu(cible) > 0, "un appui bref : une seule boule %s" % [_parties(BOULE)])
	_repartir()
	var parties := await _garder(10.0)
	_verifier(absi(parties - 10) <= 1 and _au_rythme(_ecarts(BOULE), 1.0), "gardée 10 s : %d boules, une par seconde %s" % [parties, _ecarts(BOULE)])
	await _temps(2.0)
	_verifier(_parties(BOULE).size() == parties, "relâchée, plus rien ne part")
	var phrase := Styles.explication(Catalogue.obtenir_capacite(BOULE))
	_verifier("une par seconde" in phrase and "en fuyant" in phrase, "le texte le dit : « %s »" % phrase)


func _les_memes_degats_qu_avant() -> void:
	print("\n-- Autant de dégâts et de mana par seconde qu'avant --")
	var fiche := Catalogue.obtenir_capacite(BOULE)
	Catalogue.forcer_systeme("quatre_coups", false)
	var avant := Catalogue.obtenir_capacite(BOULE)
	Catalogue.forcer_systeme("quatre_coups", true)
	var par_s := func(c: Dictionary, champ: String) -> float: return float(c[champ]) / (float(c["incantation_s"]) + float(c["delai_recharge"]))
	for champ: String in ["degats", "degats_explosion", "cout_mana"]:
		_verifier(absf(par_s.call(fiche, champ) / par_s.call(avant, champ) - 1.0) < 0.1, "%s : %.1f par seconde, %.1f avant" % [champ, par_s.call(fiche, champ), par_s.call(avant, champ)])
	_verifier(avant["incantation_s"] == 1.5 and avant["delai_recharge"] == 2.0 and not avant.has("tant_que_tenue"), "sans les quatre coups, la boule d'avant")
	await _en_mage("cuirasse")
	var cible := await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	var a_cote := await _poser(Vector3(2.5, 0.0, 9.0), 900000)
	var parties := await _garder(20.0)
	await _temps(1.0)
	var voulu: int = _pouvoirs.degats(int(fiche["degats"]), fiche) * parties
	var autour: int = _pouvoirs.degats(int(fiche["degats_explosion"]), fiche) * parties
	_verifier(absf(_perdu(cible) / float(voulu) - 1.0) < 0.05 and absf(_perdu(a_cote) / float(autour) - 1.0) < 0.05,
		"20 s tenue : %d sur la cible et %d à côté" % [_perdu(cible), _perdu(a_cote)])


func _tout_ce_qui_l_accelere() -> void:
	print("\n-- La robe, l'anneau et la carte l'accélèrent encore --")
	await _en_mage("cuirasse")
	await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	var nue := await _garder(12.0)
	await _en_mage("robe_magicien")
	await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	var avec_robe := await _garder(12.0)
	_verifier(avec_robe > nue, "la robe : %d boules en 12 s au lieu de %d" % [avec_robe, nue])
	await _en_mage("cuirasse", "anneau_elfique:legendaire")
	await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	var avec_anneau := await _garder(12.0)
	_verifier(avec_anneau > nue, "l'anneau : %d" % avec_anneau)
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"incantation": 9}, "paliers_choisis": 2})
	await _en_mage("cuirasse")
	await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	var avec_carte := await _garder(12.0)
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_verifier(avec_carte > nue, "la carte « Formules abrégées » : %d" % avec_carte)


func _les_autres_touches_passent() -> void:
	print("\n-- Les autres touches passent toujours devant elle --")
	# Pendant les 0,4 s de préparation comme entre deux boules.
	for tenue: String in ["robe_magicien", "cuirasse"]:
		for case: int in ([1, 2] if tenue == "robe_magicien" else [1, 3]):
			for quand: float in [0.2, 0.7]:
				await _en_mage(tenue)
				_pouvoirs._instantanee_dans = 9.0
				await _poser(Vector3(0.0, 0.0, 12.0), 900000)
				_touche(KEY_1, true)
				await _temps(1.0 + quand)
				var preparait: bool = _combat.incante()
				var id: String = _barre()[case]
				var pris: bool = _combat.lancer_case(case)
				await _temps(0.1)
				var parti := _parties(id).size() == 1
				await _temps(2.5)
				_touche(KEY_1, false)
				_verifier(preparait == (quand < 0.4) and pris and parti and _parties(BOULE).size() >= 3, "%s, %s : elle part aussitôt, et les boules reprennent (%d)" % [id, "pendant la préparation" if preparait else "entre deux boules", _parties(BOULE).size()])
	await _en_mage()
	_pouvoirs._instantanee_dans = 9.0
	await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	_touche(KEY_1, true)
	await _temps(0.2)
	_quatre.allumer()
	_combat.lancer_case(1)
	await _temps(0.1)
	var allumee: bool = _departs.any(func(d: Array) -> bool: return d[0] == "baiser_dragon" and d[2])
	_touche(KEY_1, false)
	_verifier(allumee, "une touche allumée part aussi pendant les 0,4 s")
	await _en_mage()
	_pouvoirs._instantanee_dans = 99.0
	await _poser(Vector3(0.0, 0.0, 12.0), 900000)
	_touche(KEY_1, true)
	await _temps(1.2)
	_combat.lancer_case(3)
	var prepare: bool = _combat.incante() and _combat.incantation()["id"] == ROCHER
	_repartir()
	await _temps(5.0)
	_touche(KEY_1, false)
	_verifier(prepare and _parties(ROCHER).size() == 1 and _parties(BOULE).size() >= 1 and _parties(BOULE)[0] > 3.0, "le Rocher se prépare aussitôt, les boules attendent qu'il tombe %s %s" % [_parties(ROCHER), _parties(BOULE)])


# Au plus vite qu'elle puisse revenir : en plein bond, avec un anneau orange, ou l'instantanée de
# la robe, la seule qui met un dixième de seconde à partir. La touche gardée la redemande sans
# prendre la place d'une autre.
func _aucun_appui_perdu() -> void:
	print("\n-- La touche 1 gardée, et une autre pressée juste après une boule --")
	var perdus := []
	var essais := 0
	for cas: Array in [["cape_elfe", "", [3]], ["cape_elfe", "anneau_elfique:legendaire", [1, 2, 4]], ["cuirasse", "anneau_elfique:legendaire", [3]], ["robe_magicien", "anneau_elfique:legendaire", [1, 2]]]:
		for case: int in cas[2]:
			for apres in [0.0, 0.05, 0.25]:
				essais += 1
				await _en_mage(cas[0], cas[1])
				await _poser(Vector3(0.0, 0.0, 12.0), 900000)
				var id: String = _barre()[case]
				if id == "pique":
					_combat.lancer("bond")
				_touche(KEY_1, true)
				for i in 120:
					if not _parties(BOULE).is_empty():
						break
					await physics_frame
				await _temps(apres)
				var en_l_air: bool = _pouvoirs.en_bond()
				_combat.lancer_case(case)
				await _temps(0.6)
				_touche(KEY_1, false)
				if _parties(id).size() != 1 or id == "pique" and not en_l_air:
					perdus.append([cas[0], cas[1], id, apres, _departs.map(func(d: Array) -> String: return d[0])])
				await _temps(1.5)
	_verifier(perdus.is_empty(), "%d essais, aucun appui perdu %s" % [essais, perdus])


func _loin_de_sa_cible() -> void:
	print("\n-- Un ennemi choisi, mais trop loin --")
	await _en_mage("cuirasse")
	var loin := await _poser(Vector3(0.0, 0.0, 60.0), 900000)
	_joueur.get_node("Ciblage").choisir(loin)
	await _temps(0.1)
	_repartir()
	var parties := await _garder(4.0)
	_verifier(parties >= 4, "elle part là où tu regardes, tant que tu gardes la touche (%d)" % parties)


func _en_fuyant() -> void:
	print("\n-- En fuyant, la touche gardée --")
	await _en_mage("cuirasse")
	var derriere := await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	_joueur.get_node("Ciblage").choisir(derriere)
	_joueur.cap = PI  # il court vers -Z, celui qu'il a choisi est à +Z
	await _temps(0.1)
	_repartir()
	var depart := _joueur.global_position
	Input.action_press("avancer")
	_touche(KEY_1, true)
	var en_partant := []  # ce qu'il regarde juste avant chaque départ : 1, là où il court
	var au_depart := []   # et juste après
	var vers_sa_course := func() -> float: return snappedf(_joueur.get_node("Knight").global_basis.z.dot(_joueur.devant()), 0.1)
	for i in 200:
		var avant: float = vers_sa_course.call()
		var deja := _departs.size()
		await physics_frame
		if _departs.size() > deja:
			en_partant.append(avant)
			await physics_frame
			au_depart.append(vers_sa_course.call())
	_touche(KEY_1, false)
	Input.action_release("avancer")
	var couru := _a_plat(_joueur.global_position - depart)
	await _temps(1.0)
	_verifier(_au_rythme(_ecarts(BOULE), 1.0) and couru > 200.0 / 60.0 * _joueur.vitesse * 0.97 and _perdu(derriere) > 0,
		"même rythme %s, sans ralentir (%.1f m en 3,3 s), et elle touche (%d)" % [_ecarts(BOULE), couru, _perdu(derriere)])
	_verifier(en_partant.min() > 0.9 and au_depart.max() < -0.9, "il regarde où il va, et ne se retourne que pour lancer %s %s" % [en_partant, au_depart])


# --- Baiser de dragon -------------------------------------------------------------------

func _brulures() -> int:
	return current_scene.find_children("Brulure*", "Node3D", true, false).filter(func(b: Node) -> bool: return not b.is_queued_for_deletion()).size()


func _le_souffle_allume() -> void:
	print("\n-- Baiser de dragon allumé : deux fois plus large --")
	var fiche := Catalogue.obtenir_capacite(BAISER)
	var force: int = _pouvoirs.degats(int(fiche["degats"]), fiche)
	var vus := {}
	for allumee: bool in [false, true]:
		await _en_mage()
		for degres: float in [0.0, 45.0, -45.0, 75.0]:
			await _poser(Vector3(0.0, 0.0, 10.0).rotated(Vector3.UP, deg_to_rad(degres)), 900000)
		if allumee:
			_quatre.allumer()
		_combat.lancer(BAISER)
		await _temps(0.1)
		vus[allumee] = _ennemis.map(_perdu)
	_verifier(vus[false] == [force, 0, 0, 0], "éteint : droit devant seulement %s" % [vus[false]])
	_verifier(vus[true].slice(0, 3).all(func(p: int) -> bool: return absi(p - 2 * force) <= 1) and vus[true][3] == 0, "allumé : à 45 degrés de chaque côté aussi, deux fois plus fort %s" % [vus[true]])
	var bulle: String = _quatre.explication(_donnees, fiche)
	_verifier("deux fois plus large" in bulle and "3 s" in bulle and not "{" in bulle, "au survol : « %s »" % bulle)


func _il_enflamme() -> void:
	print("\n-- Et ceux qui restent brûlent --")
	var fiche := Catalogue.obtenir_capacite(BAISER)
	var force: int = _pouvoirs.degats(int(fiche["degats"]), fiche)
	var sans_compte := [0]  # des coups qui ne disent pas de quel appui ils viennent
	var noter := func(_cible: Node3D, sort: String, _voulu: int, _pris: int, _evite: String, _critique: bool) -> void:
		if sort != BAISER or root.get_node("Debug").lancer_en_cours().is_empty():
			sans_compte[0] += 1
	await _en_mage()
	var cible := await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	_combat.lancer(BAISER)
	await _temps(0.3)
	var eteintes := _brulures()
	await _temps(3.2)
	_verifier(eteintes == 0 and _perdu(cible) == force, "éteint : personne ne brûle (%d)" % _perdu(cible))

	await _en_mage()
	cible = await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	_quatre.allumer()
	_donnees.coup_donne.connect(noter)
	_combat.lancer(BAISER)
	await _temps(0.1)
	var d_un_coup := _perdu(cible)
	var allumees := _brulures()
	await _temps(1.1)
	var sonne := 0
	for i in 130:
		await physics_frame
		if cible.etat == cible.Etat.TOUCHE:
			sonne += 1
	_donnees.coup_donne.disconnect(noter)
	_verifier(allumees == 1 and absf(_perdu(cible) / float(d_un_coup) - 1.5) < 0.02, "allumé : %d d'un coup, %d après 3 s de feu" % [d_un_coup, _perdu(cible)])
	_verifier(sonne == 0, "sonné une seconde, et le feu ne l'arrête plus après (%d images)" % sonne)
	_verifier(sans_compte[0] == 0, "chaque brûlure compte dans le même appui (soin de 15 % au plus)")
	_verifier(_brulures() == 0, "le feu s'éteint tout seul")

	# Il meurt en brûlant.
	await _en_mage()
	var presque := await _poser(Vector3(0.0, 0.0, 6.0), 2 * force + 5)
	_quatre.allumer()
	_combat.lancer(BAISER)
	await _temps(0.1)
	var vivant: bool = presque.est_vivant()
	await _temps(1.0)
	_verifier(vivant and not presque.est_vivant() and _brulures() == 0, "il meurt en brûlant, et le feu avec lui")


func _deux_brulures() -> void:
	print("\n-- Une seule brûlure par ennemi, la plus forte --")
	var pertes := []
	for suite: Array in [[600, 300], [300, 600]]:
		await _en_mage()
		var cible := await _poser(Vector3(0.0, 0.0, 6.0), 900000)
		for total: int in suite:
			Brulure.poser(cible, total, 3.0, 0.5, Color.WHITE, BAISER, {})
		var feux := _brulures()
		await _temps(3.3)
		pertes.append([_perdu(cible), feux])
	_verifier(pertes == [[600, 1], [600, 1]], "600 puis 300, 300 puis 600 : %s" % [pertes])


# Cent coups dans la même image la faisaient durer quatre fois plus longtemps.
func _une_foule_qui_brule() -> void:
	print("\n-- Une foule qui brûle : jamais tous blessés dans la même image --")
	await _en_mage()
	for i in 60:
		await _poser(Vector3(-4.5 + i % 10, 0.0, 4.0 + i / 10), 900000)
	var par_image := {}
	var noter := func(_cible: Node3D, _sort: String, _voulu: int, _pris: int, _evite: String, _critique: bool) -> void:
		par_image[Engine.get_physics_frames()] = par_image.get(Engine.get_physics_frames(), 0) + 1
	_donnees.coup_donne.connect(noter)
	for ennemi in _ennemis:
		Brulure.poser(ennemi, 600, 3.0, 0.5, Color.WHITE, BAISER, {})
	await _temps(2.8)
	var feux := _brulures()
	await _temps(0.6)
	_donnees.coup_donne.disconnect(noter)
	_verifier(par_image.values().max() <= 10, "60 ennemis : %d coups au plus par image" % par_image.values().max())
	_verifier(_ennemis.all(func(e: Node3D) -> bool: return _perdu(e) == 600) and feux == 60 and _brulures() == 0, "chacun perd autant, et brûle 3 s (%d à 2,8 s, %d à 3,4 s)" % [feux, _brulures()])


# --- Rocher de feu ----------------------------------------------------------------------

func _rochers() -> Array:
	return current_scene.find_children("RocherDeFeu*", "Node3D", true, false).filter(func(r: Node) -> bool: return not r.is_queued_for_deletion())


func _suspendu() -> Node3D:
	var trouves := current_scene.find_children("RocherSuspendu*", "Node3D", true, false).filter(func(r: Node) -> bool: return not r.is_queued_for_deletion())
	return null if trouves.is_empty() else trouves[0]


# Le lance et attend qu'il soit parti. Les secondes de préparation, -1 : jamais parti.
func _preparer_un_rocher(secondes := 3.5) -> float:
	_repartir()
	_combat.lancer_case(3)
	for i in roundi(secondes * 60.0):
		if not _parties(ROCHER).is_empty():
			return _parties(ROCHER)[0]
		await physics_frame
	return -1.0 if _parties(ROCHER).is_empty() else _parties(ROCHER)[0]


func _la_touche_4_de_la_robe() -> void:
	print("\n-- Rocher de feu : la nouvelle touche 4 de la robe --")
	await _en_mage()
	var fiche := Catalogue.obtenir_capacite(ROCHER)
	_verifier(_barre()[3] == ROCHER and not "tourbillon" in _barre() and Styles.niveau_du_sort(ROCHER) == 1, "robe, touche 4 : le Rocher %s" % [_barre()])
	if fiche.is_empty():
		return
	var icones := _barre().map(func(id: String) -> String: return Catalogue.obtenir_capacite(id)["icone"])
	_verifier(icones.count(fiche["icone"]) == 1 and ResourceLoader.exists(fiche["icone"]), "son image n'est celle d'aucun autre : %s" % fiche["icone"].get_file())
	var bulle: String = current_scene.get_node("Hud").emplacements_sorts[3]._get_tooltip(Vector2.ZERO)
	_verifier(["Rocher de feu", "20 m", "5 m", "3 s", "Recharge : 12 s", "Allumée", "même en courant"].all(func(m: String) -> bool: return m in bulle) and not "{" in bulle, "au survol : %s" % [bulle.split("\n")])
	var robe := Styles.description(Catalogue.obtenir_objet("robe_magicien:rare"), "mage")
	_verifier("Rocher de feu" in robe and not "ourbillon" in robe and "Rocher de feu" in Styles.ses_sorts(Catalogue.obtenir_objet("robe_magicien")), "la robe le dit : « %s »" % robe)
	_s_equiper({"torse": "robe_magicien:legendaire"})
	_verifier(is_equal_approx(Styles.recharge(_donnees, fiche), 12.0 * 0.85), "une robe orange le rend plus vite : %.1f s" % Styles.recharge(_donnees, fiche))
	_s_equiper({"arme": "epee", "torse": "robe_magicien"})
	var cartes := ["degats_magie", "incantation", "rayon_magie"].filter(func(id: String) -> bool: return _donnees.ameliorations.eveillee(Catalogue.obtenir_amelioration(id)))
	_verifier(cartes.size() == 3, "robe et épée : les cartes de magie servent au Rocher %s" % [cartes])

	Catalogue.forcer_systeme("quatre_coups", false)
	_s_equiper({"arme": "baton"})
	robe = Styles.description(Catalogue.obtenir_objet("robe_magicien:rare"), "mage")
	_verifier(_barre()[3] == "tourbillon" and "ourbillon" in robe and not "Rocher" in robe, "sans les quatre coups, le Tourbillon est toujours là %s" % [_barre()])
	Catalogue.forcer_systeme("quatre_coups", true)
	_donnees.actualiser_le_style()


func _trois_secondes() -> void:
	print("\n-- Éteint : trois secondes en marchant lentement --")
	await _en_mage()
	Input.action_press("avancer")
	await _temps(0.3)
	var depart := _joueur.global_position
	_repartir()
	_combat.lancer_case(3)
	await _temps(1.0)
	var allure: float = _a_plat(_joueur.global_position - depart) / _joueur.vitesse
	_combat.recevoir_degats(40)
	_combat.lancer_case(3)  # rappuyer ne recommence pas
	await _temps(1.9)
	var trop_tot := _parties(ROCHER).size()
	var prepare: bool = _combat.incante()
	await _temps(0.2)
	Input.action_release("avancer")
	_verifier(absf(allure - 0.4) < 0.05, "il marche à %d %% de son allure" % roundi(allure * 100.0))
	_verifier(prepare and trop_tot == 0 and _parties(ROCHER).size() == 1, "un coup reçu ne l'arrête pas, rappuyer non plus : il part au bout de 3 s %s" % [_parties(ROCHER)])
	_verifier(_combat.recharge_restante(ROCHER) > 11.8, "puis 12 s d'attente (%.1f)" % _combat.recharge_restante(ROCHER))
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"incantation": 1, "rayon_magie": 1}, "paliers_choisis": 2})
	await _en_mage()
	var presse := await _preparer_un_rocher()
	var large: float = _pouvoirs.adapter(Catalogue.obtenir_capacite(ROCHER))["rayon_explosion"]
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_verifier(absf(presse - 3.0 * 0.88) < 0.05 and large > 5.5, "« Formules abrégées » : %.2f s ; « Explosions plus larges » : %.1f m" % [presse, large])


func _ce_qui_l_interrompt() -> void:
	print("\n-- Ce qui l'interrompt --")
	var perdus := {}
	for cas: Array in [["assommé ou attrapé", func() -> void: Etourdissement.appliquer(_joueur, 0.5)], ["téléportation", func() -> void: _combat.lancer_case(2)],
			["mort", func() -> void: _donnees.personnage.definir_pv(0)]]:
		await _en_mage()
		_repartir()
		_combat.lancer_case(3)
		await _temps(1.0)
		var preparait: bool = _combat.incante() and _suspendu() != null
		cas[1].call()
		await _temps(0.5)
		perdus[cas[0]] = preparait and not _combat.incante() and _suspendu() == null
		if cas[0] == "mort":
			await _revenir()
		await _temps(2.5)
		perdus[cas[0]] = perdus[cas[0]] and _parties(ROCHER).is_empty() and _combat.recharge_restante(ROCHER) == 0.0
	_verifier(not false in perdus.values(), "préparation perdue, rien n'est tombé, prêt à recommencer %s" % [perdus])


func _ou_il_tombe() -> void:
	print("\n-- Il tombe là où tu regardes, à 20 m au plus --")
	await _en_mage()
	await _preparer_un_rocher()
	await physics_frame
	var rocher: Node3D = _rochers()[0] if not _rochers().is_empty() else null
	_verifier(rocher != null, "le Rocher tombe")
	if rocher == null:
		return
	var ecart := rocher.global_position - _joueur.global_position
	_verifier(_a_plat(ecart) > 18.0 and _a_plat(ecart) <= 20.05 and ecart.normalized().z > 0.95 and absf(ecart.y) < 1.5, "personne devant : à %.1f m, au sol" % _a_plat(ecart))
	for loin: float in [10.0, 28.0]:
		await _en_mage()
		await _poser(Vector3(0.0, 0.0, loin), 900000)
		await _preparer_un_rocher()
		await physics_frame
		ecart = _rochers()[0].global_position - _joueur.global_position
		_verifier(absf(_a_plat(ecart) - minf(loin, 20.0)) < 1.0 and _a_plat(ecart) <= 20.05, "un ennemi à %d m : il tombe à %.1f m" % [loin, _a_plat(ecart)])
	await _en_mage()
	await _placer(Vector3(57.0, 1.0, 5.0), PI / 2.0)
	await _preparer_un_rocher()
	await physics_frame
	_verifier(_rochers()[0].global_position.x < 60.5 and _rochers()[0].global_position.x > 57.0, "contre un mur, il tombe à son pied (x = %.1f)" % _rochers()[0].global_position.x)
	await _temps(1.0)


func _ce_qu_il_blesse() -> void:
	print("\n-- Lourd : tout ce qui est à 5 m, une fois chacun --")
	var fiche := Catalogue.obtenir_capacite(ROCHER)
	for allumee: bool in [false, true]:
		await _en_mage()
		var force: int = _pouvoirs.degats(int(fiche["degats"]), fiche) * (2 if allumee else 1)
		for ou: Vector3 in [Vector3(0.0, 0.0, 10.0), Vector3(4.0, 0.0, 10.5), Vector3(-3.0, 0.0, 12.0), Vector3(8.5, 0.0, 10.5), Vector3(-7.0, 0.0, 15.0)]:
			await _poser(ou, 900000)
		var places := _ennemis.map(func(e: Node3D) -> Vector3: return e.global_position)
		if allumee:
			_quatre.allumer()
		await _preparer_un_rocher()
		await _temps(0.4)
		var avant := _ennemis.map(_perdu)
		await _temps(0.5)
		_verifier(avant.max() == 0 and _ennemis.map(_perdu) == [force, force, force, 0, 0], "%s : %d à tous ceux qui sont dessous, personne avant le choc %s" % ["allumé" if allumee else "éteint", force, _ennemis.map(_perdu)])
		_verifier(range(5).all(func(i: int) -> bool: return _a_plat(_ennemis[i].global_position - places[i]) < 0.3), "il n'attire personne, et ne pousse personne")


func _allume_tout_de_suite() -> void:
	print("\n-- Allumé : tout de suite, même en courant --")
	await _en_mage()
	await _poser(Vector3(0.0, 0.0, 18.0), 900000)
	Input.action_press("avancer")
	await _temps(0.3)
	_quatre.allumer()
	_repartir()
	var depart := _joueur.global_position
	var parti: bool = _combat.lancer_case(3) and _parties(ROCHER).size() == 1
	await _temps(0.5)
	Input.action_release("avancer")
	var couru: float = _a_plat(_joueur.global_position - depart) / _joueur.vitesse / 0.5
	await _temps(0.4)
	_verifier(parti and not _combat.incante() and absf(couru - 1.0) < 0.05 and _perdu(_ennemis[0]) > 0, "parti à l'appui, sans ralentir (%d %%), %d de dégâts" % [roundi(couru * 100.0), _perdu(_ennemis[0])])
	_verifier(_quatre.allumees() == [] and _combat.recharge_restante(ROCHER) > 11.0, "puis tout s'éteint, et 12 s d'attente")
	# Les touches s'allument pendant qu'il le prépare : rappuyer le fait tomber aussitôt.
	await _en_mage()
	_combat.lancer_case(3)
	await _temps(1.0)
	_quatre.allumer()
	_repartir()
	_combat.lancer_case(3)
	_verifier(_departs.size() == 1 and _departs[0][2] and not _combat.incante(), "allumé pendant la préparation : rappuyer le lance tout de suite")


func _on_le_voit_venir() -> void:
	print("\n-- On le voit venir --")
	await _en_mage()
	await _poser(Vector3(0.0, 0.0, 12.0), 900000)
	await _temps(1.0)
	_combat.lancer_case(3)
	await _temps(0.5)
	var petit := _suspendu().scale.x if _suspendu() != null else 0.0
	await _temps(2.2)
	var pendu := _suspendu()
	_verifier(pendu != null and petit > 0.0 and pendu.scale.x > petit * 1.5, "il grossit au-dessus de sa cible pendant la préparation (%.2f, puis %.2f)" % [petit, pendu.scale.x if pendu != null else 0.0])
	if pendu == null:
		return
	var haut: Vector3 = pendu.global_position - _ennemis[0].global_position
	_verifier(haut.y > 6.0 and _a_plat(haut) < 1.0, "suspendu à %.1f m au-dessus d'elle" % haut.y)
	var ici := pendu.global_position
	while _rochers().is_empty():
		await physics_frame
	await physics_frame
	var chute: Node3D = _rochers()[0].find_children("Chute", "Node3D", true, false)[0]
	_verifier(_suspendu() == null and chute.global_position.distance_to(ici) < 1.5, "il tombe d'où il pendait (%.1f m d'écart)" % chute.global_position.distance_to(ici))
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "rien ne croit que cette zone vise le héros")
	await _temps(8.0)
	_verifier(_rochers().is_empty(), "le cratère s'efface")


func _sur_un_dragon_en_vol() -> void:
	print("\n-- Sur le dragon vert, en vol --")
	await _en_mage()
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("dragon_volant", true)
	await _temps(1.0)
	var volant: Node = evenement._acteur("dragon_volant")
	var cible: CharacterBody3D = volant.get_node("Combat").cible
	await _en_mage()
	_donnees.personnage.invulnerable = true
	volant.process_mode = Node.PROCESS_MODE_DISABLED
	cible.touchable = true
	cible.plancher = 0
	cible.global_position = _joueur.global_position + Vector3(0.0, 9.0, 12.0)
	_joueur.get_node("Ciblage").choisir(cible)
	await _temps(0.1)
	var pv: int = cible.personnage.obtenir_pv()
	_quatre.allumer()
	_combat.lancer_case(3)
	await _temps(1.0)
	_donnees.personnage.invulnerable = false
	_verifier(cible.personnage.obtenir_pv() < pv, "choisi, il le prend en plein vol (%d)" % (pv - cible.personnage.obtenir_pv()))
	_joueur.get_node("Ciblage").choisir(null)
	await _temps(1.0)


# --- La carte qui aspire la foule --------------------------------------------------------

func _la_carte_qui_aspire() -> void:
	print("\n-- La carte qui aspire la foule --")
	await _en_mage()
	var cartes: Ameliorations = _donnees.ameliorations
	var carte := Catalogue.obtenir_amelioration(ASPIRANT)
	var proposee := func() -> bool: return cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == ASPIRANT)
	Catalogue.forcer_systeme("quatre_coups", false)
	var sans: bool = proposee.call()
	Catalogue.forcer_systeme("quatre_coups", true)
	var eveillee: bool = not carte.is_empty() and cartes.eveillee(carte)
	_s_equiper({"torse": "cape_elfe"})
	var sans_robe: bool = not carte.is_empty() and cartes.eveillee(carte)
	_s_equiper({"torse": "robe_magicien"})
	_verifier(proposee.call() and not sans and eveillee and not sans_robe, "proposée avec les quatre coups, et elle sert avec la robe")
	_verifier(cartes.donner(ASPIRANT, "epique") and not proposee.call(), "très forte, une seule fois")


func _il_aspire_la_foule() -> void:
	print("\n-- Allumé avec la carte : il aspire à 10 m, puis il explose --")
	var pris := {}
	for allumee: bool in [false, true]:
		await _en_mage()
		_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
		_donnees.ameliorations.donner(ASPIRANT, "epique")
		var centre := Vector3(0.0, 0.0, 14.0)
		await _poser(centre, 900000)  # celui qu'il vise
		for i in 12:
			await _poser(centre + Vector3(9.0, 0.0, 0.0).rotated(Vector3.UP, (i + 0.5) * TAU / 12.0), 900000)
		var brute: Node3D = await _poser(centre + Vector3(-6.0, 0.0, 0.0), 900000)
		brute.inebranlable = true
		await _poser(centre + Vector3(11.0, 0.0, 0.0), 900000)
		var places := _ennemis.map(func(e: Node3D) -> Vector3: return e.global_position)
		if allumee:
			_quatre.allumer()
		_joueur.get_node("Ciblage").choisir(_ennemis[0])
		await _preparer_un_rocher()
		await _temps(0.5 if not allumee else 0.9)
		var ou: Vector3 = _rochers()[0].global_position if not _rochers().is_empty() else Vector3.INF
		var avant := _ennemis.map(_perdu)
		var foule := _ennemis.slice(1, 13)
		var serres := foule.map(func(e: Node3D) -> float: return snappedf(_a_plat(e.global_position - ou), 0.1))
		await _temps(0.4)
		var bouges := range(_ennemis.size()).map(func(i: int) -> float: return _a_plat(_ennemis[i].global_position - places[i]))
		if not allumee:
			_verifier(bouges.max() < 0.3 and foule.all(func(e: Node) -> bool: return _perdu(e) == 0), "éteint, il n'aspire personne (%.1f m au plus)" % bouges.max())
			continue
		pris = {"foule": foule.map(_perdu), "brute": _perdu(brute)}
		_verifier(avant.max() == 0 and serres.max() < 3.0, "avant le choc, douze ennemis à 9 m sont à moins de 3 m %s" % [serres])
		_verifier(pris["foule"].min() > 0 and pris["foule"].min() == pris["foule"].max(), "puis il les écrase tous les douze %s" % [pris["foule"]])
		_verifier(bouges[13] < 0.1 and bouges[14] < 0.1, "la Brute et celui qui est à 11 m n'ont pas bougé (%.2f m, %.2f m)" % [bouges[13], bouges[14]])
		await _temps(0.5)
		_verifier(current_scene.find_children("Tourbillon*", "", true, false).is_empty(), "l'aspiration est finie")
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
