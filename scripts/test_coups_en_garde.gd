extends "res://scripts/test_quatre_coups.gd"
## =============================================================================
## test_coups_en_garde.gd — Bouclier levé, la touche 1 frappe encore
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coups_en_garde.gd
## Choix de la personne, le 31/12, « Il se charge » : les coups de la touche 1 comptent
## derrière le bouclier et allument les touches 2 et 4, qu'il lâche en le baissant. La
## parade, sans bouclier, suit la même règle.

const SYSTEME := "coups_en_garde"
## Nom, arme, main gauche, coups possibles pendant la garde.
const GARDES := [["épée et écu", "epee", "ecu", 5], ["hache et bouclier rond", "hache", "bouclier_rond", 3], ["dague et écu", "dague", "ecu", 9],
	["parade à l'épée", "epee", "", 2], ["parade à la hache", "hache", "", 1]]

var _partis := []  # [identifiant, seconde] de chaque sort parti


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_combat.capacite_lancee.connect(func(c: Dictionary) -> void: _partis.append([c["id"], _seconde()]))
	_verifier(Catalogue.a_un_systeme(SYSTEME) and Catalogue.systeme_actif(SYSTEME), "le système est allumé sur Jeanzantest")
	await _il_se_charge()
	await _les_autres_attendent()
	await _aucun_appui_perdu()
	await _la_suite_continue()
	await _la_touche_gardee()
	await _ce_qu_on_voit()
	await _la_mort()
	await _sans_ce_systeme()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _seconde() -> float:
	return Engine.get_physics_frames() / 60.0


func _touche_1(enfoncee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.keycode = KEY_1
	evenement.physical_keycode = KEY_1
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()


func _departs(id: String) -> Array:
	return _partis.filter(func(p: Array) -> bool: return p[0] == id).map(func(p: Array) -> float: return p[1])


# Tape la touche 1 à chaque image tant que [param encore] le dit, dix secondes au plus.
func _marteler(encore: Callable) -> void:
	for i in 600:
		if not encore.call():
			return
		_combat.lancer_case(0)
		await physics_frame


# Cette garde levée devant un ennemi increvable.
func _garder(arme := "epee", gauche := "ecu") -> Node3D:
	await _se_preparer(arme, "cuirasse", gauche)
	var cible := await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	await _temps(0.1)
	_partis.clear()
	_verifier(_combat.lancer_case(4) and _combat.bouclier_leve(), "la garde est levée (%s, %s)" % [arme, gauche])
	return cible


func _il_se_charge() -> void:
	print("\n-- La touche 1 frappe derrière la garde, et compte --")
	for garde: Array in GARDES:
		var cible := await _garder(garde[1], garde[2])
		var allumees_a := [-1.0]
		var debut := _seconde()
		var pv: int = _pv()
		await _marteler(func() -> bool:
			cible.global_position = _joueur.global_position + Vector3(0.0, 0.0, 1.8)
			if _combat.bouclier_leve():
				_combat.recevoir_degats(50)
			if allumees_a[0] < 0.0 and _quatre.allumees() == ALLUMEES:
				allumees_a[0] = _seconde() - debut
			return _combat.bouclier_leve())
		var coups := _departs("coup_simple").size()
		_verifier(coups >= garde[3] and _perdu(cible) > 0, "%s : %d coups portés, la garde levée" % [garde[0], coups])
		_verifier(_pv() >= pv, "%s : elle protège toujours autant" % garde[0])
		if garde[3] >= 4:
			_verifier(allumees_a[0] > 0.0, "%s : les touches 2 et 4 s'allument derrière elle (%.1f s)" % [garde[0], allumees_a[0]])


func _les_autres_attendent() -> void:
	print("\n-- Les touches 2, 4 et 6 partent quand il baisse sa garde --")
	for cas: Array in [["allumée", true], ["éteinte", false]]:
		for case: int in [1, 3, 5]:
			if cas[1] and case == 5:
				continue
			await _garder()
			var id: String = _barre()[case]
			_pouvoirs.remplir_la_jauge()
			if cas[1]:
				_quatre.allumer(1.0)  # il n'en reste qu'une seconde : l'appui fait tenir le temps
			await _temps(0.3)
			var refuse: bool = not _combat.lancer_case(case)
			await _temps(3.4)
			var pendant := _departs(id).size()
			await _temps(1.2)
			_verifier(refuse and pendant == 0 and _departs(id).size() == 1, "%s %s : rien bouclier levé, puis elle part toute seule, une fois (%s, %d, %d)" % [id, cas[0], refuse, pendant, _departs(id).size()])
			_combat.interrompre()
			_pouvoirs.ultimes.arreter()
	await _garder()
	_combat.lancer_case(1)
	await _temps(0.2)
	_combat.lancer_case(3)
	await _temps(5.5)
	_verifier(_departs("coup_brutal").is_empty() and _departs("lancer_hache").size() == 1, "deux touches : la dernière l'emporte %s" % [_partis])


func _aucun_appui_perdu() -> void:
	print("\n-- Aucun appui perdu --")
	await _garder()
	await _temps(1.0)
	_quatre.allumer()
	_combat.lancer_case(1)
	await _marteler(func() -> bool: return _combat.bouclier_leve())
	_combat.lancer_case(0)
	await _temps(1.2)
	_verifier(_departs("coup_brutal").size() == 1, "en frappant jusqu'au bout, la touche 2 part juste après %s" % [_partis.slice(-3)])

	await _garder()
	_combat.lancer_case(1)
	_combat.lancer_case(0)
	await _temps(0.1)
	_verifier(_combat.lancer_case(2), "la charge part toujours, bouclier levé")
	await _temps(5.5)
	_verifier(_departs("charge").size() == 1 and _departs("coup_brutal").size() == 1, "et ne mange pas la touche 2 %s" % [_partis])

	# La touche 2 attendait la fin d'un coup simple : lever le bouclier ne l'oublie pas.
	await _se_preparer("epee", "cuirasse", "ecu")
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	_partis.clear()
	_quatre.allumer()
	_combat.lancer_case(0)
	await _images(2)
	_combat.lancer_case(1)
	_combat.lancer_case(4)
	await _temps(5.5)
	_verifier(_departs("coup_brutal").size() == 1, "pressée juste avant la garde, elle part après %s" % [_partis])
	await _se_preparer("epee", "cuirasse", "ecu")
	_partis.clear()
	_combat.lancer("coup_brutal")
	await _images(2)
	_combat.lancer_case(2)
	_combat.lancer_case(4)
	await _temps(1.0)
	_verifier(_departs("charge").size() == 1 and _combat.bouclier_leve(), "la charge, elle, n'attend que la fin du coup %s" % [_partis])
	_combat.interrompre()

	await _garder()
	_combat._recharges["coup_brutal"] = 20.0
	_combat.lancer_case(1)
	await _temps(5.5)
	_verifier(_departs("coup_brutal").is_empty(), "pas prête à temps : rien ne part")


func _la_suite_continue() -> void:
	print("\n-- Lever la garde ne coupe pas la suite de coups --")
	await _se_preparer("epee", "cuirasse", "ecu")
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	_partis.clear()
	var debut := _seconde()
	await _marteler(func() -> bool:
		if _seconde() - debut > 1.6 and not _combat.bouclier_leve():
			_combat.lancer_case(4)
		return _seconde() - debut < 4.0)
	var quand := _departs("coup_simple")
	var ecarts := range(1, quand.size()).map(func(i: int) -> float: return snappedf(quand[i] - quand[i - 1], 0.01))
	_verifier(_combat.bouclier_leve() and quand.size() >= 5 and ecarts.max() < 0.76, "un coup toutes les 0,7 s, avant comme après %s" % [ecarts])


func _la_touche_gardee() -> void:
	print("\n-- La touche 1 gardée enfoncée continue --")
	for cas: Array in [["arc", "tir_puissant", 1.0], ["arbalete", "tir_rapide", 2.0], ["baton", "boule_de_feu", 1.0]]:
		await _se_preparer(cas[0], "cuirasse", "ecu")
		await _poser(Vector3(0.0, 0.0, 9.0), 900000)
		_partis.clear()
		_touche_1(true)
		await _temps(2.2)  # au bâton, la garde se lève en pleine préparation
		_combat.lancer_case(4)
		await _temps(3.6)
		var levee: bool = _combat.bouclier_leve()
		_touche_1(false)
		var quand := _departs(cas[1])
		var ecarts := range(1, quand.size()).map(func(i: int) -> float: return snappedf(quand[i] - quand[i - 1], 0.01))
		_verifier(levee and quand.size() >= int(5.0 / cas[2]) and ecarts.max() < cas[2] + 0.1, "%s : toujours un tir toutes les %.0f s %s" % [cas[0], cas[2], ecarts])
		await _temps(1.0)


func _os(nom: String) -> Quaternion:
	var squelette: Skeleton3D = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	return squelette.get_bone_pose_rotation(squelette.find_bone(nom))


# De combien ces os tournent au plus pendant un coup simple donné bouclier levé.
func _bouge(arme: String, gauche: String, noms: Array) -> Array:
	await _garder(arme, gauche)
	await _temps(0.5)
	var avant := noms.map(_os)
	var plus := noms.map(func(_n: String) -> float: return 0.0)
	_combat.lancer_case(0)
	for i in 30:
		await _joueur.get_node("ArbreAnimation").mixer_applied  # la pose qu'on verra
		for n in noms.size():
			plus[n] = maxf(plus[n], rad_to_deg(avant[n].angle_to(_os(noms[n]))))
	return plus.map(roundi)


func _ce_qu_on_voit() -> void:
	print("\n-- Le bouclier reste devant lui, l'autre bras frappe --")
	var bras := ["upperarm.l", "lowerarm.l", "upperarm.r"]
	var avec: Array = await _bouge("epee", "ecu", bras)
	_verifier(avec[0] < 10 and avec[1] < 10 and avec[2] > 20, "le bras du bouclier reste devant, celui de l'épée frappe %s degrés" % [avec])
	var sans: Array = await _bouge("epee", "", bras)
	_verifier(sans[2] > 20, "la parade : le coup se voit aussi %s degrés" % [sans])
	await _garder()
	var brille := [0]
	await _marteler(func() -> bool:
		if _combat._bouclier < 1.0 and _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false).any(func(m: MeshInstance3D) -> bool:
				return m.material_overlay != null and m.material_overlay == _pouvoirs._reflet_de_garde):
			brille[0] += 1
		return _combat.bouclier_leve())
	_verifier(brille[0] >= 15, "en frappant aussi, il clignote pendant la dernière seconde (%d images)" % brille[0])
	for id in ["blocage", "parade"]:
		var texte := Styles.explication(Catalogue.obtenir_capacite(id))
		_verifier("touche 1" in texte, "au survol : « %s »" % texte)


func _la_mort() -> void:
	print("\n-- La mort oublie ce qui attendait --")
	await _garder()
	_combat.lancer_case(1)
	var attend: String = _combat.retenu_par_la_garde()
	_donnees.personnage.definir_pv(0)
	await _images(3)
	_verifier(attend == "coup_brutal" and _combat.retenu_par_la_garde() == "", "plus rien ne part après elle")


func _sans_ce_systeme() -> void:
	print("\n-- Système éteint : on n'attaque pas, bouclier levé --")
	Catalogue.forcer_systeme(SYSTEME, false)
	OS.remove_logger(_oreille)
	await _ouvrir()
	await _au_niveau(10)
	_combat.capacite_lancee.connect(func(c: Dictionary) -> void: _partis.append([c["id"], _seconde()]))
	await _garder()
	var refuses := [0, 1, 3].filter(func(case: int) -> bool: return not _combat.lancer_case(case))
	await _temps(5.5)
	_verifier(refuses == [0, 1, 3] and _partis.size() == 1, "les touches 1, 2 et 4 sont refusées et oubliées %s" % [_partis])
	_verifier(not "touche 1" in Styles.explication(Catalogue.obtenir_capacite("blocage")), "et son texte ne le promet pas")
	Catalogue.forcer_systeme(SYSTEME, true)
