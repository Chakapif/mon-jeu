extends "res://scripts/test_gardiens_des_coins.gd"
## =============================================================================
## test_saut_de_l_ogre.gd — L'Ogre du coin s'arrête, prévient, et saute sur le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_saut_de_l_ogre.gd
## La vraie carte. Le saut est avancé quand il faut, jamais changé. Les touches passent par
## la barre du héros, avec leur vraie recharge.
## Un seul groupe : -- regles, -- reponses, -- frappes, -- rythme ou -- loin. Sans rien, les cinq.

const MarcheFoule := preload("res://scripts/marche_foule.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const EcranBilan := preload("res://scripts/ecran_bilan.gd")
const TOUCHE_1 := 0  # les cases commencent à 0
const TOUCHE_3 := 2
const TOUCHE_5 := 4
const TENUES := ["cuirasse", "cape_elfe", "robe_magicien"]
const ARMES := ["epee", "arc", "baton"]


func _lancer() -> void:
	await _ouvrir_la_carte()
	_epreuves = _vagues.get_node("Epreuves")
	var groupes := {
		"regles": [_ses_reglages, _il_previent, _a_pied, _sous_la_moitie, _la_mort],
		"reponses": [_touche_3_trop_tot, _touche_3_en_plein_vol, _les_siens_dessous, _les_neuf_melanges],
		"frappes": [_en_frappant],
		"rythme": [_il_alterne, _jamais_pendant, _sur_la_route],
		"loin": [_frappe_de_loin, _perche, _il_meurt_en_sautant],
	}
	var voulus := OS.get_cmdline_user_args()
	for nom: String in groupes:
		if voulus.is_empty() or nom in voulus:
			for essai: Callable in groupes[nom]:
				await essai.call()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _fiche() -> Dictionary:
	return Epreuves.coin(1).get("saut", {})


func _saut() -> Node:
	return _ogre().get_node("Saut")


func _combat() -> Node:
	return _corps.get_node("CombatJoueur")


func _alerte_s() -> float:
	return float(_fiche()["signal_s"]) + float(_fiche()["vol_s"])


# L'Ogre seul, à [param part] de sa vie, le héros debout à [param metres] de lui, prêt à répondre.
func _seul_a_seul(metres: float, part := 1.0) -> void:
	await _ouvrir(metres)
	await _sans_sa_foule()
	_tuer_a_moitie(part)
	await _pret()


func _pret() -> void:
	Etourdissement.lever(_corps)
	_combat().rendre_tous_les_sorts()
	_joueur.personnage.restaurer_tout()
	await _secondes(0.1)


# Son prochain coup est un saut, tout de suite. Vrai s'il commence.
func _provoquer(limite := 3.0) -> bool:
	_ogre()._annuler()  # la massue déjà levée
	_ogre()._attente = 0.0
	_saut().avancer_le_prochain()
	return await _jusqu_a(func() -> bool: return _saut().en_cours(), limite)


func _jusqu_au_signal() -> bool:
	return await _jusqu_a(func() -> bool: return _saut().previent(), 1.0)


func _jusqu_a_l_impact() -> float:
	var secondes := 0.0
	while _ogre() != null and _saut().en_cours() and secondes < 5.0:
		await _secondes(IMAGE)
		secondes += IMAGE
	return secondes


func _jusqu_a(vrai: Callable, limite: float) -> bool:
	var secondes := 0.0
	while not vrai.call() and secondes < limite:
		await _secondes(IMAGE)
		secondes += IMAGE
	return vrai.call()


func _sonne() -> bool:
	return Etourdissement.est_etourdi(_corps)


func _marques() -> int:
	return get_nodes_in_group("signes_du_saut").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size()


func _il_brille() -> bool:
	return _ogre().modele_racine.find_children("*", "MeshInstance3D", true, false).any(
		func(maille: MeshInstance3D) -> bool: return maille.material_overlay != null)


func _s_habiller(tenue: String, arme: String) -> void:
	for cle: String in [tenue, arme]:
		_joueur.inventaire.ajouter(cle)
	_joueur.equiper("torse", tenue)
	_joueur.equiper("arme", arme)
	await _pret()


# --- Les règles -------------------------------------------------------------------

func _ses_reglages() -> void:
	print("\n-- Où ce saut existe --")
	_verifier(not _fiche().is_empty() and range(2, 5).all(func(rang: int) -> bool: return not Epreuves.coin(rang).has("saut")), "l'Ogre du coin saute, et lui seul")
	_verifier(float(_fiche()["toutes_les_s"]) >= 12.0, "jamais deux sauts à moins de %d s" % _fiche()["toutes_les_s"])
	var lentes := TENUES.map(func(tenue: String) -> float: return float(Catalogue.obtenir_capacite(Styles.reglages()["sorts"]["tenue"][Styles.reglages()["tenues"][tenue]][0])["delai_recharge"]))
	_verifier(float(_fiche()["toutes_les_s"]) >= lentes.max() + _alerte_s(), "la touche 3 la plus lente (%d s) est revenue avant le suivant" % lentes.max())
	await _ouvrir(45.0)
	_verifier(_ogre().has_node("Saut"), "il est posé sur l'Ogre du coin")
	var de_vague: CharacterBody3D = GardienDeVague.creer("gardien_ogre")
	_vagues.add_child(de_vague)
	_verifier(not de_vague.has_node("Saut"), "pas sur celui des vagues 20, 40 et 60")
	de_vague.free()


func _il_previent() -> void:
	print("\n-- Il s'arrête, puis il prévient --")
	await _seul_a_seul(16.0)
	await _jusqu_a(func() -> bool: return _ogre().velocity.length() > 1.0, 3.0)
	_verifier(await _provoquer(), "à %.0f m du héros, il se prépare" % Bulle.distance_a_plat(_corps.global_position, _ogre().global_position))
	var ici := _ogre().global_position
	_verifier(not _saut().previent() and _marques() == 0 and not _saut().voix().playing, "d'abord il s'arrête, sans rien dire")
	_verifier(await _jusqu_au_signal() and _ogre().global_position.distance_to(ici) < 0.05, "arrêté net")
	var voix: AudioStreamPlayer3D = _saut().voix()
	_verifier(_marques() == 2 and _il_brille(), "puis on le voit : un signe sur lui, un sur le héros, et tout son corps (%d)" % _marques())
	_verifier(voix.playing and voix.bus == "Avertissements" and voix.max_distance >= 60.0, "et on l'entend : un cri à lui, au-dessus de la foule, jusqu'à %d m" % voix.max_distance)
	_verifier(_ogre().lecteur.current_animation.ends_with("Duck"), "il s'accroupit (%s)" % _ogre().lecteur.current_animation)
	await _secondes(float(_fiche()["signal_s"]) - 0.05)
	_verifier(_ogre().global_position.distance_to(ici) < 0.05, "le signal dure %.1f s, toujours arrêté" % _fiche()["signal_s"])
	var haut := 0.0
	while _saut().en_cours():
		haut = maxf(haut, _ogre().global_position.y - ici.y)
		await _secondes(IMAGE)
	_verifier(haut > 3.0, "puis il saute, à %.1f m de haut" % haut)
	_verifier(Bulle.distance_a_plat(_ogre().global_position, _corps.global_position) < 2.0, "et retombe sur le héros (%.1f m)" % Bulle.distance_a_plat(_ogre().global_position, _corps.global_position))
	_verifier(_marques() == 0 and not _il_brille(), "les signes s'en vont avec lui")
	var sons: Node = root.get_node("Sons")
	var cri: Dictionary = sons.evenements.get("cri_du_saut", {"fichiers": []})
	var partages: Array = sons.evenements.keys().filter(func(autre: String) -> bool:
		return autre != "cri_du_saut" and sons.evenements[autre]["fichiers"].any(func(f: String) -> bool: return f in cri["fichiers"]))
	_verifier(not cri["fichiers"].is_empty() and partages.is_empty(), "ce cri n'est à personne d'autre %s" % [partages])


# Au-dessus de la moitié de sa vie : sonné seulement.
func _a_pied() -> void:
	print("\n-- On n'y échappe pas à pied --")
	await _seul_a_seul(9.0)
	await _provoquer()
	var vie: int = _joueur.personnage.obtenir_pv()
	_increvable = false
	var depart := _corps.global_position
	var loin_de_lui := depart - _ogre().global_position
	_corps.cap = atan2(loin_de_lui.x, loin_de_lui.z)
	Input.action_press("avancer")
	await _jusqu_a_l_impact()
	Input.action_release("avancer")
	var couru := Bulle.distance_a_plat(_corps.global_position, depart)
	_verifier(couru > 6.0 and _sonne(), "il a couru %.1f m, et il est sonné quand même" % couru)
	_verifier(_joueur.personnage.obtenir_pv() == vie, "l'Ogre a plus de la moitié de sa vie : aucun dégât")
	var secondes := 0.0
	_ogre()._attente = 5.0
	while _sonne() and secondes < 4.0:
		await _secondes(IMAGE)
		secondes += IMAGE
	_verifier(absf(secondes - float(_fiche()["etourdi_s"])) < 0.1, "sonné %.2f s" % secondes)
	_increvable = true


func _sous_la_moitie() -> void:
	print("\n-- Sous la moitié de sa vie --")
	await _seul_a_seul(6.0, 0.49)
	await _s_habiller("cuirasse", "epee")
	for piece: Array in [["casque", "casque"], ["bouclier", "ecu"]]:
		_joueur.inventaire.ajouter(piece[1])
		_joueur.equiper(piece[0], piece[1])
	await _pret()
	var maximum: int = _joueur.personnage.obtenir_pv_max()
	await _provoquer()
	_increvable = false
	await _jusqu_a_l_impact()
	var perdu: int = maximum - _joueur.personnage.obtenir_pv()
	_verifier(_sonne() and absi(perdu * 2 - maximum) <= 1, "sonné, et la moitié de sa vie entière en moins, malgré %d %% d'armure (%d sur %d)" % [roundi(_combat().reduction_armure() * 100.0), perdu, maximum])
	_increvable = true


func _la_mort() -> void:
	print("\n-- Déjà blessé sous la moitié --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _seul_a_seul(6.0, 0.49)
	await _provoquer()
	_increvable = false
	_joueur.personnage.definir_pv(roundi(_joueur.personnage.obtenir_pv_max() * 0.49))
	var morts := [0]
	var compter := func(pv: int, _maximum: int) -> void: morts[0] += 1 if pv <= 0 else 0
	_joueur.personnage.pv_change.connect(compter)
	await _jusqu_a_l_impact()
	_joueur.personnage.pv_change.disconnect(compter)
	_verifier(morts[0] == 1 and not _sonne(), "le saut le tue")
	var bilan: Dictionary = _vagues._bilan_de_la_partie(false)
	var ecrit := EcranBilan._cause(bilan)
	_verifier("saut de l'Ogre des cimes" in ecrit and bilan["genre"] == "saut", "et l'écran de fin le dit : « %s »" % ecrit)
	var dites: Array = range(20).map(func(_i: int) -> String: return Assaut.phrase("moqueries." + bilan["genre"]))
	_verifier(dites.all(func(dite: String) -> bool: return "ouche 3" in dite and dite.length() <= 110), "Luthien dit chaque fois quoi faire : « %s »" % dites[0])
	_increvable = true
	await _attendre_l_ecran(6.0)
	await _fermer_l_ecran()
	await _attendre_le_retour()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)


# --- Répondre ---------------------------------------------------------------------

func _touche_3_trop_tot() -> void:
	print("\n-- La touche 3 avant le signal --")
	for tenue: String in TENUES:
		await _seul_a_seul(8.0)
		await _s_habiller(tenue, "epee")
		await _provoquer()
		var partie: bool = _combat().lancer_case(TOUCHE_3)
		_verifier(partie and not _saut().previent(), "%s : pressée dès qu'il s'arrête" % tenue)
		await _jusqu_a_l_impact()
		_verifier(_sonne() and _ogre()._coince <= 0.0, "elle ne compte pas : le héros est sonné, pas l'Ogre")


func _touche_3_en_plein_vol() -> void:
	print("\n-- La touche 3 au dernier moment --")
	await _seul_a_seul(8.0)
	await _s_habiller("robe_magicien", "baton")
	await _provoquer()
	await _jusqu_a(func() -> bool: return _saut().reste() <= 0.1, 3.0)
	var ici := _corps.global_position
	_combat().lancer_case(TOUCHE_3)
	await _jusqu_a_l_impact()
	_verifier(not _sonne() and _ogre()._coince > 0.0, "0,1 s avant qu'il retombe : c'est encore bon")
	_verifier(Bulle.distance_a_plat(_ogre().global_position, ici) < 2.5, "il s'écrase là où était le héros (%.1f m)" % Bulle.distance_a_plat(_ogre().global_position, ici))


func _les_siens_dessous() -> void:
	print("\n-- Les siens sous son saut --")
	await _ouvrir(8.0)
	_epreuves.foule()._avant_renfort = INF
	await _secondes(0.5)
	await _s_habiller("robe_magicien", "baton")
	await _provoquer()
	var ogre := _ogre()
	var siens := _foule()
	for i in siens.size():
		var ou := _corps.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 5.0) * 2.0 if i < 5 else _centre() + Vector3(18.0, 0.0, i * 0.8 - 3.0)
		siens[i].global_position = _vagues._au_sol(ou) + Vector3.UP * 0.1
		siens[i].etourdir(0.0 if i < 5 else 8.0)
	await _jusqu_au_signal()
	var vie: int = ogre.personnage.obtenir_pv()
	_combat().lancer_case(TOUCHE_3)
	await _jusqu_a_l_impact()
	_verifier(_foule().size() == 5 and vie - ogre.personnage.obtenir_pv() == 1700, "cinq dessous : ils meurent, et il perd 10 %% de sa vie (%d debout, %d)" % [_foule().size(), vie - ogre.personnage.obtenir_pv()])
	var mot: Label3D = ogre.get_node_or_null("MotDuCoin")
	_verifier(mot != null and mot.text == "Sonné !", "« Sonné ! » au-dessus de lui")
	var ici := ogre.global_position
	var bouge := 0.0
	var coups := 0
	var secondes := 0.0
	while ogre._coince > 0.0:
		await _secondes(IMAGE)
		secondes += IMAGE
		bouge = maxf(bouge, ogre.global_position.distance_to(ici))
		coups += ogre.zones.size()
	_verifier(absf(secondes - 3.0) < 0.1 and bouge < 0.1 and coups == 0, "sonné %.1f s, sans bouger ni frapper" % secondes)
	_verifier(ogre.get_node_or_null("MotDuCoin") == null and ogre.find_children("Etoiles", "", false, false).is_empty(), "puis il se reprend")


func _les_neuf_melanges() -> void:
	print("\n-- Les neuf mélanges --")
	await _seul_a_seul(8.0, 0.49)
	for tenue: String in TENUES:
		for arme: String in ARMES:
			await _s_habiller(tenue, arme)
			var par_la_3 := await _repondre(TOUCHE_3)
			var par_la_5 := await _repondre(TOUCHE_5)
			_verifier(par_la_3 == {"partie": true, "perdu": 0, "sonne": false, "lui": true}, "%s et %s, touche 3 : rien, et l'Ogre est sonné %s" % [tenue, arme, par_la_3])
			_verifier(par_la_5 == {"partie": true, "perdu": 0, "sonne": false, "lui": false}, "%s et %s, touche 5 : rien, et l'Ogre non plus %s" % [tenue, arme, par_la_5])


# Une touche pressée à temps compte, même si le sort attend que le coup en cours ait porté.
func _en_frappant() -> void:
	print("\n-- Une touche pressée pendant un coup --")
	await _seul_a_seul(8.0, 0.49)
	for i in TENUES.size():
		await _s_habiller(TENUES[i], ARMES[i])
		for case: int in [TOUCHE_3, TOUCHE_5]:
			var bilan := await _repondre_en_frappant(case)
			_verifier(bilan == {"frappe": true, "perdu": 0, "sonne": false, "lui": case == TOUCHE_3, "parti": true},
				"%s, touche %d pendant la touche 1 : elle compte %s" % [TENUES[i], case + 1, bilan])


# La touche 1 part 0,15 s avant qu'il retombe, l'autre touche juste après.
func _repondre_en_frappant(case: int) -> Dictionary:
	await _se_remettre()
	await _provoquer()
	await _jusqu_a(func() -> bool: return _saut().reste() <= 0.15, 3.0)
	_increvable = false
	var vie: int = _joueur.personnage.obtenir_pv()
	var frappe: bool = _combat().lancer_case(TOUCHE_1)
	await _secondes(IMAGE)
	frappe = frappe and _combat().en_action()
	_combat().lancer_case(case)
	await _jusqu_a_l_impact()
	var bilan := {"frappe": frappe, "perdu": vie - _joueur.personnage.obtenir_pv(), "sonne": _sonne(), "lui": _ogre()._coince > 0.0}
	await _secondes(0.6)
	bilan["parti"] = _combat().recharges_en_cours().has(_combat()._barre()[case])
	_increvable = true
	return bilan


func _se_remettre() -> void:
	_ogre()._coince = 0.0
	_ogre()._effacer_le_mot()
	_se_poser(8.0)
	await _jusqu_a(func() -> bool: return _corps.is_on_floor() and not _combat().protege() and not _combat().bouclier_leve(), 6.0)
	await _pret()


# 0,3 s après le signal, le temps de réagir.
func _repondre(case: int) -> Dictionary:
	await _se_remettre()
	await _provoquer()
	await _jusqu_au_signal()
	_increvable = false
	var vie: int = _joueur.personnage.obtenir_pv()
	await _secondes(0.3)
	var partie: bool = _combat().lancer_case(case)
	await _jusqu_a_l_impact()
	var bilan := {"partie": partie, "perdu": vie - _joueur.personnage.obtenir_pv(), "sonne": _sonne(), "lui": _ogre()._coince > 0.0}
	_increvable = true
	return bilan


# --- Le rythme --------------------------------------------------------------------

func _il_alterne() -> void:
	print("\n-- Il alterne avec sa massue --")
	await _seul_a_seul(3.0)
	var temps := 0.0
	var sauts: Array[float] = []
	var massues: Array[float] = []
	var saute := false
	var leve := false
	while temps < 45.0:
		if not _saut().en_cours():
			_rester_a_ses_pieds()
		await _secondes(IMAGE)
		temps += IMAGE
		if _saut().en_cours() and not saute:
			sauts.append(temps)
		if not _ogre().zones.is_empty() and not leve:
			massues.append(temps)
		saute = _saut().en_cours()
		leve = not _ogre().zones.is_empty()
	var ecarts := range(1, sauts.size()).map(func(i: int) -> float: return sauts[i] - sauts[i - 1])
	_verifier(massues[0] < sauts[0], "sa massue d'abord, à %.1f s, puis un saut à %.1f s" % [massues[0], sauts[0]])
	_verifier(sauts.size() >= 3 and ecarts.min() >= 12.0, "45 s à ses pieds : %d sauts, jamais à moins de %.1f s" % [sauts.size(), ecarts.min()])
	_verifier(range(1, sauts.size()).all(func(i: int) -> bool: return massues.any(func(m: float) -> bool: return m > sauts[i - 1] and m < sauts[i])),
		"et sa massue entre deux (%d fois en tout)" % massues.size())


func _jamais_pendant() -> void:
	print("\n-- Quand il ne saute pas --")
	await _seul_a_seul(8.0)
	Etourdissement.appliquer(_corps, 2.0)
	_verifier(not await _provoquer(1.5), "le héros est sonné : il attend")
	_verifier(await _provoquer(6.0) and not _sonne(), "et repart une fois le héros debout")
	await _jusqu_au_signal()
	await _secondes(0.3)
	paused = true
	for i in 5:
		await process_frame
	paused = false
	await _secondes(IMAGE)
	_verifier(not _saut().previent() and not _sonne() and _marques() == 0, "une carte ouverte en plein signal : ce saut est oublié")
	_verifier(await _jusqu_a(func() -> bool: return _saut().previent(), 3.0) and absf(_saut().reste() - _alerte_s()) < 0.05, "et recommence en entier, %.2f s pour réagir" % _saut().reste())
	await _jusqu_a_l_impact()
	_se_poser(40.0)
	await _pret()
	_verifier(not await _provoquer(4.0), "le héros a quitté le coin : aucun saut")


# S'il quitte son coin pour le château, il garde son saut contre qui lui barre la route.
func _sur_la_route() -> void:
	print("\n-- En marche vers le château --")
	await _seul_a_seul(40.0)
	var ogre := _ogre()
	var porte: Array = Assaut.reglages()["porte"][0]
	var route: PackedVector3Array = _vagues._navigation.chemin(ogre.global_position, Vector3(porte[0], 0.0, porte[1]))
	ogre.marche = MarcheFoule.new(ogre, route, 0, false, 0.0)
	_verifier(not await _provoquer(3.0), "le héros est loin : il marche")
	_poser(ogre.global_position + ogre.global_basis.x * 5.0 + Vector3.UP * 0.3)
	_verifier(await _provoquer(4.0), "le héros est tout près : il saute")
	await _jusqu_a_l_impact()
	_verifier(_sonne(), "et l'étourdit")


# --- Au bord du coin ----------------------------------------------------------------

func _au_centre() -> float:
	return Bulle.distance_a_plat(_ogre().global_position, _centre())


# Tirer d'au-delà de son coin ne met pas à l'abri.
func _frappe_de_loin() -> void:
	print("\n-- Frappé de l'extérieur du coin --")
	await _seul_a_seul(30.0)
	_verifier(not await _provoquer(3.0), "à %.0f m du centre, sans le frapper : aucun saut" % Bulle.distance_a_plat(_corps.global_position, _centre()))
	_ogre().subir_degats(10)
	_verifier(await _provoquer(1.0), "frappé de là : il saute")
	await _jusqu_a_l_impact()
	_verifier(_sonne() and Bulle.distance_a_plat(_ogre().global_position, _corps.global_position) < 2.0, "et retombe sur le héros, à %.0f m du centre" % _au_centre())
	await _pret()
	_ogre().subir_degats(10)
	_verifier(_au_centre() > 22.0 and not await _provoquer(1.0), "hors de son coin, il ne saute pas de plus loin en plus loin")
	await _secondes(12.0)
	_verifier(_au_centre() < 3.0, "puis il rentre (%.1f m du centre)" % _au_centre())


# Perché, aucun chemin ne mène à lui.
func _perche() -> void:
	print("\n-- Perché dans le coin --")
	await _seul_a_seul(10.0)
	var rocher := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(3.0, 6.0, 3.0)
	rocher.add_child(forme)
	current_scene.add_child(rocher)
	rocher.global_position = _vagues._au_sol(_corps.global_position) + Vector3.UP * 3.0
	_poser(rocher.global_position + Vector3.UP * 3.2)
	await _secondes(1.0)
	_verifier(await _provoquer() and _corps.global_position.y > _ogre().global_position.y + 4.0, "il saute aussi, %.1f m plus haut" % (_corps.global_position.y - _ogre().global_position.y))
	await _jusqu_a_l_impact()
	_verifier(_sonne(), "et l'atteint")
	await _secondes(2.0)
	var ici := _ogre().global_position
	var a_cote := ici - rocher.global_position
	_verifier(_ogre().is_on_floor() and absf(ici.y - _ogre()._ramener(ici).y) < 0.5 and maxf(absf(a_cote.x), absf(a_cote.z)) > 1.5,
		"puis il est debout au pied du rocher, pas dedans (%.1f m plus bas que le héros)" % (_corps.global_position.y - ici.y))
	rocher.queue_free()


func _il_meurt_en_sautant() -> void:
	print("\n-- Il meurt en plein saut --")
	await _seul_a_seul(14.0)
	await _provoquer()
	await _jusqu_a(func() -> bool: return _saut().reste() <= 0.2, 3.0)
	var ogre := _ogre()
	ogre.subir_degats(ogre.personnage.obtenir_pv())
	await _secondes(0.2)
	_verifier(not ogre.est_vivant() and _marques() == 0 and not _sonne(), "plus aucun signe, et le héros n'a rien")
	_verifier(absf(ogre.global_position.y - _vagues._au_sol(ogre.global_position).y) < 0.5, "son corps est au sol")
