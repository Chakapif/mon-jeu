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
