extends "res://scripts/test_tir_tenu.gd"
## =============================================================================
## test_quatre_coups_magicien.gd — Boule de feu tenue, souffle allumé et Rocher de feu
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups_magicien.gd
## La touche 1 gardée enfoncée, ce que les touches 2 et 4 font de plus allumées, et la carte
## du Rocher. La règle commune est dans test_quatre_coups.gd, les vraies touches du clavier
## viennent de test_tir_tenu.gd.

const BOULE := "boule_de_feu"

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
	await _loin_de_sa_cible()
	await _en_fuyant()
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
		for case: int in ([1, 2, 3] if tenue == "robe_magicien" else [1, 3]):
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
