extends "res://scripts/test_elfe.gd"
## =============================================================================
## test_quatre_coups_elfe.gd — Flèche explosive et Piqué allumés, et le temps arrêté en l'air
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups_elfe.gd
## Ce que ces deux touches font de plus allumées, le temps qui ne court pas en plein bond, et
## la carte « Trois plongeons ». La règle commune est dans test_quatre_coups.gd.

const QuatreCoups := preload("res://scripts/quatre_coups.gd")
const PIQUE := "pique"

var _coups_recus := {}  # identifiant de l'ennemi -> les dégâts de chaque coup, dans l'ordre
var _quatre: Node:
	get:
		return _pouvoirs.quatre_coups


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_donnees.coup_donne.connect(func(cible: Node3D, _sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
		_coups_recus.get_or_add(cible.get_instance_id(), []).append(pris))
	await _trois_en_eventail()
	await _une_vieille_fleche_plantee()
	await _les_tirs_ne_rapprochent_plus()
	await _comme_du_haut_du_bond()
	await _le_temps_s_arrete_en_l_air()
	await _la_carte()
	await _trois_plongeons()
	await _ce_qui_arrete_la_suite()
	await _quinze_pour_cent_en_tout()
	await _contre_cethiel_et_la_mort()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Cette arme et la cape, personne autour, aucun point, tout est prêt.
func _se_preparer(arme := "arc", gauche := "") -> void:
	_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": gauche, "casque": ""})
	await _preparer()
	_coups_recus.clear()


func _reste(id: String) -> float:
	return _combat.recharge_restante(id)


func _recus(ennemi: Node3D) -> Array:
	return _coups_recus.get(ennemi.get_instance_id(), [])


func _explosives() -> Array:
	return get_nodes_in_group("projectiles_joueur").filter(func(tir: Node) -> bool: return tir.has_method("est_plantee") and not tir.is_queued_for_deletion())


# Attend que [param combien] flèches soient plantées. Faux si cela n'arrive jamais.
func _attendre_les_plantees(combien: int) -> bool:
	for i in 150:
		if _explosives().filter(func(tir: Node) -> bool: return tir.est_plantee()).size() == combien:
			return true
		await physics_frame
	return false


# --- Flèche explosive -----------------------------------------------------------------

# Cinq ennemis en arc de cercle, un devant chaque flèche et un entre deux.
func _en_arc(loin := 12.0) -> void:
	for i in 5:
		await _poser(Vector3(0.0, 0.0, loin).rotated(Vector3.UP, deg_to_rad(7.5 * (i - 2))), 900000)
	_joueur.get_node("Ciblage").choisir(_ennemis[2])
	await _temps(0.1)


func _trois_en_eventail() -> void:
	print("\n-- Flèche explosive allumée : trois en éventail, une seule explosion par ennemi --")
	var fiche := Catalogue.obtenir_capacite(EXPLOSIVE)
	for arme: String in TIRS:
		await _se_preparer(arme)
		await _en_arc()
		var force: int = _pouvoirs.degats(int(fiche["degats_explosion"]), fiche)
		_quatre.allumer()
		_combat.lancer_case(1)
		await _temps(0.3)
		var en_vol := _explosives()
		var guidees := en_vol.filter(func(tir: Node) -> bool: return tir.cible == _ennemis[2]).size()
		_verifier(en_vol.size() == 3 and guidees == 1, "%s : %d flèches partent, %d suit la cible" % [arme, en_vol.size(), guidees])
		var plantees := await _attendre_les_plantees(3)
		var portees := _explosives().map(func(tir: Node) -> int: return _ennemis.find(tir._porteur))
		portees.sort()
		_verifier(plantees and portees == [0, 2, 4] and _coups_recus.is_empty(), "%s : plantées dans trois ennemis différents %s, personne n'est encore blessé" % [arme, portees])
		_verifier(_combat.lancer_case(1) and _explosives().is_empty(), "%s : un second appui fait sauter les trois" % arme)
		_verifier(_ennemis.all(func(e: Node3D) -> bool: return _recus(e) == [2 * force]), "%s : une seule explosion chacun, deux fois plus forte (%d) %s" % [arme, 2 * force, _ennemis.map(_recus)])
		_verifier(_quatre.allumees() == [] and _reste(EXPLOSIVE) > 13.0 and not _combat.lancer_case(1), "%s : puis elle attend, comme éteinte (%.1f s)" % [arme, _reste(EXPLOSIVE)])
	await _se_preparer()
	await _en_arc(2.5)
	_quatre.allumer()
	_combat.lancer_case(1)
	await _temps(4.0)
	_verifier(_explosives().is_empty() and _ennemis.all(func(e: Node3D) -> bool: return _recus(e).size() == 1), "à bout portant et sans rappuyer : elles sautent seules, une seule explosion chacun %s" % [_ennemis.map(_recus)])
	var bulle: String = QuatreCoups.explication(_donnees, fiche)
	_verifier("3 flèches" in bulle and "une seule" in bulle and not "{" in bulle, "au survol : « %s »" % bulle)


func _une_vieille_fleche_plantee() -> void:
	print("\n-- Une vieille flèche déjà plantée ne mange pas l'appui allumé --")
	await _se_preparer()
	await _en_arc()
	var fiche := Catalogue.obtenir_capacite(EXPLOSIVE)
	var force: int = _pouvoirs.degats(int(fiche["degats_explosion"]), fiche)
	var vieille := await _planter()
	_quatre.allumer()
	var parti: bool = _combat.lancer_case(1)
	await _temps(0.3)
	_verifier(parti and _explosives().size() == 4 and _coups_recus.is_empty(), "l'appui tire les trois neuves (%d flèches en tout)" % _explosives().size())
	await _attendre_les_plantees(4)
	_verifier(_combat.lancer_case(1) and _explosives() == [vieille] and _recus(_ennemis[2]) == [2 * force], "rappuyer fait sauter les trois neuves, pas la vieille %s" % [_recus(_ennemis[2])])
	await _temps(2.5)
	_verifier(_explosives().is_empty() and _recus(_ennemis[2]) == [2 * force, force], "la vieille saute seule, au bout de sa mèche %s" % [_recus(_ennemis[2])])


func _les_tirs_ne_rapprochent_plus() -> void:
	print("\n-- Un tir n'enlève plus d'attente à la flèche explosive --")
	for arme: String in TIRS:
		await _se_preparer(arme)
		await _poser(Vector3(0.0, 0.0, 6.0), 900000)
		await _temps(0.1)
		_combat._recharges[EXPLOSIVE] = 8.0
		_combat._recharges["bond"] = 8.0
		await _tirer_le_premier_sort()
		_verifier(_perdu(_ennemis[0]) > 0 and is_equal_approx(_reste(EXPLOSIVE), _reste("bond")), "%s : il touche, et elle attend toujours %.1f s" % [arme, _reste(EXPLOSIVE)])
		var phrase := Styles.explication(Catalogue.obtenir_capacite(TIRS[arme]))
		_verifier(phrase.ends_with(" ennemis.") and not "{" in phrase, "%s : « %s »" % [arme, phrase])


# --- Piqué ----------------------------------------------------------------------------

func _comme_du_haut_du_bond() -> void:
	print("\n-- Piqué allumé : du sol, aussi fort que du haut du bond --")
	var pertes := {}
	for cas: Array in [["éteint", "sol"], ["éteint", "bond"], ["éteint", "double saut"], ["allumé", "sol"], ["allumé", "bond"], ["allumé", "double saut"]]:
		await _se_preparer()
		var pres := await _poser(Vector3(0.0, 0.0, 1.8), 900000)
		var plus_loin := await _poser(Vector3(-3.9, 0.0, 0.8), 900000)
		await _temps(0.1)
		if cas[0] == "allumé":
			_quatre.allumer()
		var vu := await _piquer(cas[1])
		pertes["%s %s" % cas] = [_perdu(pres), _perdu(plus_loin)]
		if cas == ["allumé", "sol"]:
			var choc := _joueur.global_position.y
			var haut := 0.0
			for i in 60:
				await physics_frame
				haut = maxf(haut, _joueur.global_position.y - choc)
			_verifier(vu["parti"] and vu["haut"] < 3.2 and absf(haut - 4.0) < 0.3, "il part du sol, un élan de %.1f m, puis rebondit à %.1f m" % [vu["haut"], haut])
	var du_bond: int = pertes["éteint bond"][0]
	var ecart := du_bond / 50  # le sommet du bond, à quelques centimètres près
	_verifier(pertes["éteint sol"][0] * 2 < du_bond and pertes["éteint sol"][1] == 0, "éteint, il frappe toujours selon la hauteur %s" % [pertes])
	for depuis in ["sol", "bond"]:
		var perdu: Array = pertes["allumé " + depuis]
		_verifier(absi(perdu[0] - 2 * du_bond) <= 2 * ecart and perdu[1] == perdu[0], "allumé, du %s : %d, deux fois le piqué du bond (%d), et aussi loin" % [depuis, perdu[0], du_bond])
	_verifier(absi(pertes["allumé double saut"][0] - 2 * pertes["éteint double saut"][0]) <= 2, "encore plus fort de plus haut (%d)" % pertes["allumé double saut"][0])
	var bulle: String = QuatreCoups.explication(_donnees, Catalogue.obtenir_capacite(PIQUE))
	_verifier("même depuis le sol" in bulle and not "{" in bulle, "au survol : « %s »" % bulle)


# Ce que le temps allumé perd en [param secondes].
func _ecoule(secondes: float) -> float:
	var avant: float = _quatre.temps().x
	await _temps(secondes)
	return snappedf(avant - _quatre.temps().x, 0.01)


func _le_temps_s_arrete_en_l_air() -> void:
	print("\n-- Les 6 s ne courent ni pendant le bond, ni pendant le rebond --")
	await _se_preparer()
	_quatre.allumer()
	_combat.lancer("bond")
	await _temps(0.1)
	var en_bond := await _ecoule(2.0)
	_verifier(_pouvoirs.en_bond() and en_bond == 0.0, "deux secondes de bond : %.2f s de moins" % en_bond)
	await _retomber()
	await _temps(0.1)
	var au_sol := await _ecoule(1.0)
	_verifier(_joueur.is_on_floor() and is_equal_approx(au_sol, 1.0), "au sol, il court de nouveau (%.2f s en une seconde)" % au_sol)

	await _se_preparer()
	_quatre.allumer()
	for quoi in ["un saut simple", "un double saut"]:
		Input.action_press("sauter")
		await _temps(0.1)
		Input.action_release("sauter")
		var en_sautant := await _ecoule(0.2)
		_verifier(not _joueur.is_on_floor() and is_equal_approx(en_sautant, 0.2), "%s ne l'arrête pas (%.2f s en 0,2 s)" % [quoi, en_sautant])

	# Allumé en plein rebond d'un piqué éteint, puis gardé par le bouclier après un piqué allumé.
	for gauche in ["", "ecu"]:
		await _se_preparer("arc", gauche)
		_quatre.hasard = func() -> float: return 0.0
		if gauche != "":
			_quatre.allumer()
		await _piquer()
		if gauche == "":
			_quatre.allumer()
		var en_rebond := await _ecoule(0.7)
		_verifier(_quatre.est_allumee(EXPLOSIVE) and not _joueur.is_on_floor() and en_rebond == 0.0, "%s : le rebond l'arrête (%.2f s en 0,7 s)" % ["avec un écu, la touche 2 restée allumée" if gauche != "" else "allumé pendant le rebond", en_rebond])
		await _retomber()
		var apres := await _ecoule(0.5)
		_verifier(is_equal_approx(apres, 0.5), "retombé, il court (%.2f s en 0,5 s)" % apres)
	_quatre.hasard = randf


# --- La carte « Trois plongeons » -------------------------------------------------------

func _la_carte() -> void:
	print("\n-- La carte « Trois plongeons » --")
	await _se_preparer()
	var cartes: Ameliorations = _donnees.ameliorations
	var carte := Catalogue.obtenir_amelioration("trois_plongeons")
	var proposee := func() -> bool: return cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "trois_plongeons")
	Catalogue.forcer_systeme("quatre_coups", false)
	var sans: bool = proposee.call()
	Catalogue.forcer_systeme("quatre_coups", true)
	var eveillee: bool = not carte.is_empty() and cartes.eveillee(carte)
	_s_equiper({"torse": "cuirasse"})
	var sans_cape: bool = not carte.is_empty() and cartes.eveillee(carte)
	_s_equiper({"torse": "cape_elfe"})
	_verifier(proposee.call() and not sans and eveillee and not sans_cape, "proposée avec les quatre coups, et elle sert avec la cape")
	_verifier(cartes.donner("trois_plongeons", "epique") and not proposee.call(), "une seule fois")


# Pique, et suit tout jusqu'à ce qu'il soit au sol pour de bon. Pour chaque choc : sa « force »,
# sa « place », et ce que chacun y a « pris ». [param au_choc] reçoit le numéro de chaque choc.
func _plonger(allumee: bool, depuis := "sol", au_choc := Callable()) -> Array:
	var chocs := []
	var noter := func(point: Vector3, force: float) -> void:
		chocs.append({"place": point, "force": force, "pris": _ennemis.map(func(e: Node3D) -> int: return _perdu(e) if is_instance_valid(e) else -1)})
	_pouvoirs.pique.choc.connect(noter)
	if allumee:
		_quatre.allumer()
	await _piquer(depuis)
	var suivis := 0
	var au_sol := 0
	for i in 600:
		if au_choc.is_valid() and chocs.size() > suivis:
			suivis = chocs.size()
			au_choc.call(suivis)
		await physics_frame
		au_sol = au_sol + 1 if _joueur.is_on_floor() and not _combat.en_bond() else 0
		if au_sol > 20:
			break
	_pouvoirs.pique.choc.disconnect(noter)
	for i in range(chocs.size() - 1, 0, -1):
		chocs[i]["pris"] = range(_ennemis.size()).map(func(e: int) -> int: return chocs[i]["pris"][e] - chocs[i - 1]["pris"][e])
	return chocs


func _trois_plongeons() -> void:
	var partis := []
	var noter := func(capacite: Dictionary) -> void: partis.append(capacite["id"])
	_combat.capacite_lancee.connect(noter)
	var vus := {}
	for cas: Array in [[false, "sol"], [true, "sol"], [true, "double saut"]]:
		await _se_preparer()
		for x: float in [-1.0, 0.0, 1.0]:
			await _poser(Vector3(x, 0.0, 1.8), 900000)
		await _temps(0.1)
		partis.clear()
		var chocs := await _plonger(cas[0], cas[1])
		vus[cas] = chocs.map(func(choc: Dictionary) -> int: return choc["pris"].min())
		var fini: bool = _joueur.is_physics_processing() and not _combat.en_bond() and _pouvoirs._traverses.is_empty() and _joueur.chute_max == 0.0
		_verifier(chocs.size() == (3 if cas[0] else 1) and partis.count(PIQUE) == 1 and fini, "%s, du %s : %d choc(s) pour un seul appui, puis tout est comme avant %s" % ["allumé" if cas[0] else "éteint", cas[1], chocs.size(), partis])
		if cas[0]:
			var premier: int = vus[cas][0]
			_verifier(vus[cas].size() == 3 and premier > 0 and vus[cas].slice(1).all(func(pris: int) -> bool: return absi(2 * pris - premier) <= 2), "les deux derniers, moitié moins forts %s" % [vus[cas]])
	_combat.capacite_lancee.disconnect(noter)

	# Une seule attente, celle du premier.
	await _se_preparer()
	var attentes := []
	await _plonger(true, "sol", func(_numero: int) -> void: attentes.append(snappedf(_reste(PIQUE), 0.1)))
	_verifier(attentes.size() == 3 and attentes[0] > 7.0 and attentes[1] < attentes[0] - 0.5 and attentes[2] < attentes[1] - 0.5, "les 8 s d'attente partent une seule fois %s" % [attentes])

	# On les dirige, et l'arc tire entre deux.
	await _se_preparer()
	var chocs := await _plonger(true, "sol", func(_numero: int) -> void: Input.action_press("pas_gauche"))
	Input.action_release("pas_gauche")
	var places := chocs.map(func(choc: Dictionary) -> float: return choc["place"].x - PLAINE.x)
	_verifier(places.size() == 3 and places[1] > places[0] + 4.0 and places[2] > places[1] + 4.0, "en courant, chacun tombe plus loin %s" % [places.map(func(x: float) -> float: return snappedf(x, 0.1))])
	await _se_preparer()
	var loin := await _poser(Vector3(0.0, 0.0, 24.0), 900000)  # hors de portée des trois chocs
	_joueur.get_node("Ciblage").choisir(loin)
	partis.clear()
	_combat.capacite_lancee.connect(noter)
	chocs = await _plonger(true, "sol", func(numero: int) -> void:
		if numero < 3:
			_combat.lancer_case(0))
	_combat.capacite_lancee.disconnect(noter)
	await _temps(1.0)
	_verifier(chocs.size() == 3 and partis.count("tir_puissant") == 2 and _recus(loin).size() == 2, "une flèche tirée pendant chaque remontée part et touche, sans arrêter la suite %s" % [partis])


func _ce_qui_arrete_la_suite() -> void:
	var fautes := []
	for cas: Array in [["étourdi", func() -> void: Etourdissement.appliquer(_joueur, 0.5)], ["tenue changée", func() -> void: _s_equiper({"torse": "cuirasse"})],
			["bond", func() -> void: _combat.lancer("bond")], ["tremplin", func() -> void: _joueur.get_node("VolPlane").decoller()],
			["emmené ailleurs", func() -> void: _joueur.global_position += Vector3(20.0, 0.0, 0.0)]]:
		await _se_preparer()
		var chocs := [0]
		var compter := func(_point: Vector3, _force: float) -> void: chocs[0] += 1
		_pouvoirs.pique.choc.connect(compter)
		_quatre.allumer()
		await _piquer()
		await _temps(0.2)
		cas[1].call()
		await _temps(0.3)
		_joueur.get_node("VolPlane").arreter()
		for i in 900:
			await physics_frame
			if _joueur.is_on_floor():
				break
		await _temps(0.5)
		_pouvoirs.pique.choc.disconnect(compter)
		if chocs[0] != 1 or not _joueur.is_physics_processing() or _combat.en_bond() or not _pouvoirs._traverses.is_empty():
			fautes.append("%s (%d chocs)" % [cas[0], chocs[0]])
	_verifier(fautes.is_empty(), "étourdi, tenue changée, bond, tremplin ou emmené ailleurs : plus de plongeon après %s" % [fautes])
	# Un plafond bas coupe le rebond : il replonge quand même.
	await _se_preparer()
	var toit := _dresser_un_mur(0.0)
	toit.get_child(0).shape.size = Vector3(12.0, 0.4, 12.0)
	toit.global_position = _joueur.global_position + Vector3(0.0, 4.6, 0.0)
	await _temps(0.1)
	var sous_un_toit := await _plonger(true)
	toit.free()
	_verifier(sous_un_toit.size() == 3, "sous un plafond bas, il replonge quand même (%d chocs)" % sous_un_toit.size())
	# Sorti d'une île en plein rebond : il garde la main pour revenir, au lieu de plonger dans le vide.
	await _se_preparer()
	var ile := _dresser_un_mur(0.0)
	ile.get_child(0).shape.size = Vector3(8.0, 1.0, 8.0)
	ile.global_position = PLAINE + Vector3(0.0, 300.0, 0.0)
	_joueur.global_position = PLAINE + Vector3(0.0, 300.6, 0.0)
	await _temps(0.3)
	var au_bord := [0]
	var compter_au_bord := func(_point: Vector3, _force: float) -> void: au_bord[0] += 1
	_pouvoirs.pique.choc.connect(compter_au_bord)
	_quatre.allumer()
	await _piquer()
	Input.action_press("avancer")
	await _temps(1.0)
	Input.action_release("avancer")
	var dehors: bool = _pouvoirs._hauteur_sous_les_pieds() == INF
	_pouvoirs.pique.choc.disconnect(compter_au_bord)
	_verifier(dehors and au_bord[0] == 1 and not _pouvoirs.pique.en_cours() and _joueur.is_physics_processing(), "au-dessus du vide, il ne replonge pas (%d choc)" % au_bord[0])
	ile.free()


# Sept meurent au premier choc, sept au deuxième : une même touche allumée, un seul compte.
func _quinze_pour_cent_en_tout() -> void:
	await _au_niveau(Catalogue.niveau_max())
	_donnees.ameliorations.reinitialiser()
	_donnees.ameliorations.donner("trois_plongeons", "epique")
	_donnees.ameliorations.donner("soif_de_sang", "legendaire")
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	var premier: int = (await _plonger(true))[0]["pris"][0]
	await _se_preparer()
	for i in 14:
		await _poser(Vector3(0.0, 0.0, 1.5 + 0.1 * i).rotated(Vector3.UP, i * 0.45), 1 if i < 7 else premier + 1)
	var vie: Personnage = _donnees.personnage
	vie.definir_pv(vie.obtenir_pv_max() / 2)
	await physics_frame
	var avant := vie.obtenir_pv()
	var rendus := []
	await _plonger(true, "sol", func(_numero: int) -> void: rendus.append(snappedf((vie.obtenir_pv() - avant) * 100.0 / vie.obtenir_pv_max(), 0.1)))
	_verifier(rendus.size() == 3 and absf(rendus[0] - 12.6) < 0.2 and absf(rendus[2] - 15.0) < 0.2, "« Soif de sang » : 15 %% de vie au plus pour les trois ensemble %s" % [rendus])
	_donnees.ameliorations.reinitialiser()
	_donnees.actualiser_le_style()


func _contre_cethiel_et_la_mort() -> void:
	print("\n-- Trois plongeons contre Cethiel, puis la mort en plein rebond --")
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	await _temps(1.0)
	_donnees.ameliorations.donner("trois_plongeons", "epique")
	_donnees.personnage.invulnerable = true
	await _se_preparer()
	var boss: Node3D = get_first_node_in_group("boss")
	for quoi in ["set_physics_process", "set_process"]:
		boss.propagate_call(quoi, [false])
	_joueur.global_position = boss.global_position + Vector3(0.0, 0.5, -7.5)
	_joueur.get_node("Ciblage").choisir(boss)
	await _temps(0.3)
	var chocs := await _plonger(true)
	_verifier(chocs.size() == 3 and _recus(boss).size() == 3 and _joueur.is_physics_processing() and not _combat.en_bond() and boss.distance_bord(_joueur.global_position) > 0.2,
		"trois chocs contre elle %s, et rien ne reste coincé (à %.1f m de son flanc)" % [_recus(boss), boss.distance_bord(_joueur.global_position)])
	_donnees.personnage.invulnerable = false
	await _se_preparer()
	_quatre.allumer()
	await _piquer()
	await _temps(0.2)
	_combat.tuer(true, "essai")
	await _temps(0.5)
	_verifier(not _combat.est_vivant() and not _pouvoirs.pique.en_cours() and _joueur.is_physics_processing(), "mort en plein rebond : il ne replonge pas")
