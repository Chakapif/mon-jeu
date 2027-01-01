extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_tir_tenu.gd — L'arc et l'arbalète tirent tant qu'on garde la touche 1 enfoncée
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tir_tenu.gd
## Avec la vraie touche du clavier : un appui, la touche gardée, en courant, ce qui l'arrête,
## et les autres sorts qui passent toujours devant. La base vient de test_six_sorts.gd.

const TIRS := {"arc": "tir_puissant", "arbalete": "tir_rapide"}
## Secondes entre deux tirs, la touche gardée enfoncée.
const RYTHMES := {"arc": 1.0, "arbalete": 2.0}
## Ce que fait la touche 1 seule, au niveau 1.
const PAR_SECONDE := {"arc": 85.0, "arbalete": 122.0 / 2.0}
const EXPLOSIVE := "fleche_explosive"

var _departs := []  # [identifiant, seconde] de chaque sort parti
var _refus := 0
var _depart_s := 0.0


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_combat.capacite_lancee.connect(func(c: Dictionary) -> void: _departs.append([c["id"], _seconde()]))
	_combat.capacite_refusee.connect(func(_c: Dictionary) -> void: _refus += 1)
	_combat.mana_insuffisant.connect(func(_c: Dictionary) -> void: _refus += 1)
	await _un_appui_une_fleche()
	await _la_touche_gardee()
	await _les_memes_degats()
	await _en_courant()
	await _ce_qui_l_arrete()
	await _les_autres_sorts_passent()
	await _les_touches_2_et_4_s_allument()
	await _sans_bruit_quand_il_ne_peut_pas()
	await _les_autres_armes()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _seconde() -> float:
	return Engine.get_physics_frames() / 60.0


# La vraie touche : l'interface la reçoit, et le jeu sait qu'elle reste enfoncée.
func _touche(code: Key, enfoncee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.keycode = code
	evenement.physical_keycode = code
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()


# Le héros devant un ennemi increvable, l'arme en main, plus rien de parti.
func _en_place(arme: String, avec_ennemi := true) -> Node3D:
	_touche(KEY_1, false)
	_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
	await _preparer()
	var cible: Node3D = await _poser(Vector3(0.0, 0.0, 9.0), 900000) if avec_ennemi else null
	await _temps(0.1)
	_departs.clear()
	_refus = 0
	_depart_s = _seconde()
	return cible


# Les secondes où ce sort est parti, depuis _en_place().
func _parties(id: String) -> Array:
	return _departs.filter(func(d: Array) -> bool: return d[0] == id).map(func(d: Array) -> float: return snappedf(d[1] - _depart_s, 0.01))


# Ce qui sépare chaque départ du suivant.
func _ecarts(id: String) -> Array:
	var quand := _parties(id)
	return range(1, quand.size()).map(func(i: int) -> float: return snappedf(quand[i] - quand[i - 1], 0.01))


func _au_rythme(ecarts: Array, voulu: float) -> bool:
	return not ecarts.is_empty() and ecarts.all(func(e: float) -> bool: return absf(e - voulu) <= 0.05)


func _un_appui_une_fleche() -> void:
	print("\n-- Un appui, une flèche --")
	for arme: String in TIRS:
		var cible := await _en_place(arme)
		_joueur.get_node("Ciblage").choisir(cible)
		await _temps(3.0)
		_verifier(_departs.is_empty() and _perdu(cible) == 0, "%s : un ennemi choisi, rien ne part sans appuyer (%d)" % [arme, _perdu(cible)])
		_touche(KEY_1, true)
		await _temps(0.1)
		_touche(KEY_1, false)
		await _temps(4.0)
		_verifier(_parties(TIRS[arme]).size() == 1 and _perdu(cible) > 0, "%s : un appui bref, une seule flèche %s" % [arme, _parties(TIRS[arme])])
		# Tapée un peu trop tôt : elle n'est pas perdue. Beaucoup trop tôt : si.
		await _en_place(arme)
		_combat._recharges[TIRS[arme]] = 0.25
		_touche(KEY_1, true)
		await _temps(0.05)
		_touche(KEY_1, false)
		await _temps(1.0)
		_verifier(_parties(TIRS[arme]).size() == 1, "%s : tapée 0,25 s trop tôt, elle part quand même %s" % [arme, _parties(TIRS[arme])])
		await _en_place(arme)
		_combat._recharges[TIRS[arme]] = 0.9
		_touche(KEY_1, true)
		await _temps(0.05)
		_touche(KEY_1, false)
		await _temps(1.5)
		_verifier(_parties(TIRS[arme]).is_empty(), "%s : relâchée bien avant, rien ne part après coup %s" % [arme, _parties(TIRS[arme])])
		# La case cliquée à la souris n'est pas une touche gardée.
		await _en_place(arme)
		current_scene.get_node("Hud").emplacements_sorts[0].pressed.emit()
		await _temps(4.0)
		_verifier(_parties(TIRS[arme]).size() == 1, "%s : la case cliquée, une seule aussi" % arme)


func _la_touche_gardee() -> void:
	print("\n-- La touche gardée enfoncée --")
	for arme: String in TIRS:
		await _en_place(arme)
		_touche(KEY_1, true)
		await _temps(6.0)
		_touche(KEY_1, false)
		var jusque_la := _departs.size()
		await _temps(3.0)
		_verifier(_au_rythme(_ecarts(TIRS[arme]), RYTHMES[arme]), "%s : une flèche toutes les %.0f s %s" % [arme, RYTHMES[arme], _ecarts(TIRS[arme])])
		_verifier(jusque_la == int(6.0 / RYTHMES[arme]) or jusque_la == int(6.0 / RYTHMES[arme]) + 1, "%s : %d en 6 s" % [arme, jusque_la])
		_verifier(_departs.size() == jusque_la, "%s : relâchée, plus rien ne part" % arme)
	# Deux fois plus vite en plein bond, et l'anneau et les cartes la pressent encore.
	await _en_place("arc")
	_touche(KEY_1, true)
	_combat.lancer("bond")
	await _temps(3.0)
	# Le premier écart commence au sol.
	_verifier(_au_rythme(_ecarts("tir_puissant").slice(1), 0.5), "en plein bond, deux fois plus vite %s" % [_ecarts("tir_puissant")])
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"cadence_arc": 9}, "paliers_choisis": 2})
	await _en_place("arc")
	_s_equiper({"bouclier": "anneau_elfique:legendaire"})
	var voulu := Styles.recharge(_donnees, Catalogue.obtenir_capacite("tir_puissant"))
	_touche(KEY_1, true)
	await _temps(4.0)
	_verifier(voulu < 0.7 and _au_rythme(_ecarts("tir_puissant"), voulu), "anneau et cartes : toutes les %.2f s %s" % [voulu, _ecarts("tir_puissant")])
	_touche(KEY_1, false)
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})


func _les_memes_degats() -> void:
	print("\n-- Autant de dégâts par seconde que la touche 1 d'avant --")
	for arme: String in TIRS:
		var fiche: Dictionary = Catalogue.obtenir_capacite(TIRS[arme])
		var par_seconde := float(fiche["degats"]) / float(fiche["delai_recharge"])
		_verifier(absf(par_seconde - PAR_SECONDE[arme]) < 1.0, "%s : %.0f par seconde au niveau 1 (voulu : %.0f)" % [arme, par_seconde, PAR_SECONDE[arme]])
		var cible := await _en_place(arme)
		_touche(KEY_1, true)
		await _temps(20.0)
		_touche(KEY_1, false)
		await _temps(1.0)
		# Une flèche sur cinq est dorée et fait le double : 1,2 fois en moyenne.
		var attendu: float = Styles.degats(_donnees, roundi(PAR_SECONDE[arme] * 20.0), fiche) * 1.2
		_verifier(absf(_perdu(cible) / attendu - 1.0) < 0.12, "%s : %d de dégâts en 20 s, touche gardée (attendu %d)" % [arme, _perdu(cible), roundi(attendu)])
		# Le mana dépensé non plus ne change pas.
		_verifier(float(fiche["cout_mana"]) / float(fiche["delai_recharge"]) <= 4.0, "%s : %d de mana par flèche" % [arme, fiche["cout_mana"]])


func _en_courant() -> void:
	print("\n-- En courant --")
	for arme: String in TIRS:
		var cible := await _en_place(arme)
		_joueur.cap = PI / 2.0
		var depart := _joueur.global_position
		_joueur.get_node("Ciblage").choisir(cible)
		Input.action_press("avancer")
		_touche(KEY_1, true)
		var de_face := []
		for i in 240:
			await physics_frame
			if i > 5:
				var vers := (cible.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
				de_face.append(_joueur.get_node("Knight").global_basis.z.dot(vers.normalized()))
		_touche(KEY_1, false)
		Input.action_release("avancer")
		var couru := _a_plat(_joueur.global_position - depart)
		await _temps(0.6)
		_verifier(_au_rythme(_ecarts(TIRS[arme]), RYTHMES[arme]) and couru > 4.0 * _joueur.vitesse * 0.97 and _perdu(cible) > 0,
			"%s : même rythme %s, il court toujours aussi vite (%.1f m en 4 s) et touche (%d)" % [arme, _ecarts(TIRS[arme]), couru, _perdu(cible)])
		_verifier(de_face.min() > 0.9, "%s : il reste tourné vers l'ennemi entre deux flèches (%.2f)" % [arme, de_face.min()])


# Vrai si plus rien ne part après [param coupure], la touche toujours enfoncée ; puis si un
# nouvel appui suffit à repartir.
func _coupe(coupure: Callable, reprise: Callable) -> Array:
	await _en_place("arc")
	_touche(KEY_1, true)
	await _temps(1.5)
	var avant := _departs.size()
	await coupure.call()
	var pendant := _departs.size()
	await reprise.call()
	await _temps(2.5)
	var apres := _departs.size()
	_touche(KEY_1, false)
	await _temps(0.1)
	_combat._recharges.clear()
	_touche(KEY_1, true)
	await _temps(0.3)
	_touche(KEY_1, false)
	return [avant, pendant - avant, apres - pendant, _departs.size() - apres]


func _ce_qui_l_arrete() -> void:
	print("\n-- Ce qui l'arrête net --")
	var hud: Node = current_scene.get_node("Hud")
	var chat: CanvasLayer = root.get_children().filter(func(n: Node) -> bool: return n.get_script() == load("res://scripts/terminal_test.gd"))[0]
	var menu: Node = current_scene.get_node("MenuPause")
	var cas := {
		"le sac": [func() -> void:
			hud._basculer_panneau(hud.panneau_sac)
			await _temps(2.5), func() -> void: hud._fermer_tous_les_panneaux()],
		"la carte": [func() -> void:
			current_scene.get_node("Carte").ouvrir()
			await _temps(2.5), func() -> void: current_scene.get_node("Carte").fermer()],
		"le chat": [func() -> void:
			chat.ouvrir()
			await _images_de_dessin(30), func() -> void: chat.fermer()],
		"le menu": [func() -> void:
			menu.ouvrir()
			await _images_de_dessin(30), func() -> void: menu.fermer()],
		"une autre arme": [func() -> void:
			_s_equiper({"arme": "epee"})
			await _temps(2.5), func() -> void: _s_equiper({"arme": "arc"})],
		"la mort": [func() -> void:
			_donnees.personnage.definir_pv(0)
			await _temps(1.0), func() -> void: await _se_relever()],
	}
	for quoi: String in cas:
		var vu: Array = await _coupe(cas[quoi][0], cas[quoi][1])
		_verifier(vu[0] == 2 and vu[1] == 0 and vu[2] == 0 and vu[3] == 1, "%s : plus rien ne part, même après, puis un nouvel appui tire %s" % [quoi, vu])
	# Étourdi, il attend et reprend : le joueur n'a pas lâché.
	await _en_place("arc")
	_touche(KEY_1, true)
	await _temps(0.5)
	Etourdissement.appliquer(_joueur, 1.5)
	await _temps(1.4)
	var etourdi := _departs.size()
	await _temps(1.0)
	_touche(KEY_1, false)
	_verifier(etourdi == 1 and _departs.size() == 2 and _refus == 0, "étourdi, rien ne part, puis il reprend (%d, %d)" % [etourdi, _departs.size()])


func _images_de_dessin(combien: int) -> void:
	for i in combien:
		await process_frame


func _se_relever() -> void:
	for i in 900:
		await physics_frame
		_passer_l_ecran_de_fin()
		if _combat.est_vivant() and not _joueur.get_node("RetourAuSpawn").en_cours():
			break
	await _au_niveau(10)
	_s_equiper({"arme": "arc"})
	await _temps(0.3)


# La touche 1 toujours enfoncée : chaque autre sort part à l'heure, à tout moment du tir.
func _les_autres_sorts_passent() -> void:
	print("\n-- Un autre sort passe toujours devant --")
	for arme: String in TIRS:
		var retards := {}
		var fautes := []
		for case: int in [1, 2, 3, 4, 5]:
			for i in 6:
				await _en_place(arme)
				_pouvoirs.remplir_la_jauge()
				_touche(KEY_1, true)
				await _temps(1.0 + i * RYTHMES[arme] / 6.0)
				var id: String = _barre()[case]
				var appui := _seconde() - _depart_s
				_touche(KEY_1 + case, true)
				_touche(KEY_1 + case, false)
				await _temps(0.5)
				var quand := _parties(id)
				if quand.size() != 1:
					fautes.append("%s, %.2f s : %s" % [id, appui, quand])
					continue
				retards[id] = maxf(retards.get(id, 0.0), snappedf(quand[0] - appui, 0.01))
				# Et la touche 1, toujours tenue, reprend après.
				await _temps(RYTHMES[arme] + 1.0)
				if _parties(TIRS[arme])[-1] < quand[0]:
					fautes.append("%s : le tir ne reprend pas" % id)
		_verifier(fautes.is_empty() and retards.size() == 5 and retards.values().max() <= 0.25, "%s : les cinq autres touches partent tout de suite %s %s" % [arme, retards, fautes])
	_touche(KEY_1, false)
	# Au plus vite que l'arc puisse tirer, en plein bond, la flèche est encore partie avant que la
	# touche gardée la redemande.
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"cadence_arc": 9}, "paliers_choisis": 2})
	var perdus := []
	for i in 6:
		await _en_place("arc")
		_s_equiper({"bouclier": "anneau_elfique:legendaire"})
		_combat.lancer("bond")
		_touche(KEY_1, true)
		await _temps(0.7 + i * 0.05)
		_combat.lancer_case(3)
		await _temps(0.5)
		_touche(KEY_1, false)
		if _parties("pique").size() != 1:
			perdus.append([i, _departs])
		await _temps(1.5)
	_verifier(perdus.is_empty(), "en plein bond, au plus vite : le piqué part toujours %s" % [perdus])
	_s_equiper({"bouclier": ""})
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	# Il ne coupe jamais la flèche explosive qu'on vient de lancer.
	await _en_place("arc")
	_combat.lancer_case(1)
	_touche(KEY_1, true)
	await _temps(0.5)
	_touche(KEY_1, false)
	await _temps(1.0)
	_verifier(get_nodes_in_group("projectiles_joueur").any(func(t: Node) -> bool: return t.has_method("est_plantee") and t.est_plantee()), "la flèche explosive déjà partie se plante quand même")


# Au quatrième tir à l'arc, au deuxième à l'arbalète, qui compte double (quatre_coups.gd).
func _les_touches_2_et_4_s_allument() -> void:
	print("\n-- En touchant sans arrêt, la flèche explosive s'allume --")
	for cas in [["arc", 4], ["arbalete", 2]]:
		await _en_place(cas[0])
		_combat._recharges[EXPLOSIVE] = 15.0
		_touche(KEY_1, true)
		var attendait := 0.0
		for i in 1000:
			await physics_frame
			if _combat.recharge_restante(EXPLOSIVE) == 0.0:
				break
			attendait = _combat.recharge_restante(EXPLOSIVE)
		var tirs := _parties(TIRS[cas[0]]).size()
		_touche(KEY_1, false)
		_verifier(tirs == cas[1] and _pouvoirs.quatre_coups.est_allumee(EXPLOSIVE) and attendait > 10.0, "%s : allumée au tir %d (voulu : %d), alors qu'elle attendait encore %.1f s" % [cas[0], tirs, cas[1], attendait])


func _sans_bruit_quand_il_ne_peut_pas() -> void:
	print("\n-- Il attend sans rien dire --")
	var cible := await _en_place("arc")
	_combat._recharges["tir_puissant"] = 0.9
	_touche(KEY_1, true)
	await _temps(1.5)
	_verifier(_refus == 0 and _departs.size() == 1, "pressée pendant l'attente et gardée : aucun refus (%d), la flèche part dès qu'elle est prête" % _refus)
	_touche(KEY_1, false)
	cible = await _en_place("arc")
	_joueur.get_node("Ciblage").choisir(cible)
	cible.global_position = _joueur.global_position + Vector3(0.0, 0.0, 45.0)
	await _temps(0.1)
	_touche(KEY_1, true)
	await _temps(2.0)
	var refus := _refus
	var parties := _departs.size()
	cible.global_position = _joueur.global_position + Vector3(0.0, 0.0, 12.0)
	await _temps(0.5)
	_verifier(refus == 1 and parties == 0 and _departs.size() == 1, "cible trop loin : dit une seule fois (%d), puis il tire dès qu'elle approche (%d)" % [refus, _departs.size()])
	_touche(KEY_1, false)
	await _en_place("arc")
	_donnees.personnage.definir_mana(0)
	_touche(KEY_1, true)
	await _temps(0.2)
	_verifier(_refus <= 1, "sans mana : dit une seule fois (%d)" % _refus)
	_touche(KEY_1, false)


# L'épée et le bâton gardent leur touche 1 : un appui, un coup.
func _les_autres_armes() -> void:
	print("\n-- Les autres armes ne changent pas --")
	for arme in ["epee", "hache", "dague_rouillee"]:  # le bâton est dans test_quatre_coups_magicien.gd
		var cible := await _en_place(arme)
		cible.global_position = _joueur.global_position + Vector3(0.0, 0.0, 2.0)
		_touche(KEY_1, true)
		await _temps(5.0)
		_touche(KEY_1, false)
		_verifier(_departs.size() == 1, "%s : un appui, un coup, même la touche gardée (%d)" % [arme, _departs.size()])
