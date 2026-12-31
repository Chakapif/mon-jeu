extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_gardiens_des_coins.gd — Un gardien et sa petite foule dans son coin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardiens_des_coins.gd
## La vraie carte, un coin ouvert par /epreuve. Les coups du gardien sont les siens, seul le
## héros est posé là où il faut.

const Epreuves := preload("res://scripts/epreuves.gd")
const GardienDeVague := preload("res://scripts/gardien_de_vague.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Danger := preload("res://scripts/danger_des_vagues.gd")
const IMAGE := 1.0 / 60.0

var _epreuves: Node
var _experience := 0


func _lancer() -> void:
	await _ouvrir_la_carte()
	_epreuves = _vagues.get_node("Epreuves")
	_joueur.personnage.experience_gagnee.connect(func(montant: int) -> void: _experience += montant)
	await _l_ogre_dans_son_coin()
	await _sa_petite_foule()
	await _les_renforts()
	await _il_rentre_blesse()
	await _son_coup()
	await _ce_qu_on_dit_de_cette_mort()
	await _il_s_enerve()
	_la_cuirasse()
	await _sa_massue_ecrase_les_siens()
	await _son_propre_coup_le_tue()
	await _il_tombe()
	await _le_coin_se_ferme()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

# Le coin 1 tout neuf, le héros à [param metres] du centre, au niveau 3 et sans armure.
func _ouvrir(metres: float, niveau := 3) -> void:
	_epreuves.fermer()
	_joueur.personnage.definir_niveau(niveau)
	_se_poser(metres)
	Commandes.executer("/epreuve 1")
	await _secondes(0.5)


func _centre() -> Vector3:
	return Vector3(Epreuves.coin(1)["x"], 0.0, Epreuves.coin(1)["z"])


# Sur le chemin du château, à [param metres] du centre du coin.
func _se_poser(metres: float) -> void:
	var porte: Array = Assaut.reglages()["porte"][0]
	var chemin: PackedVector3Array = _vagues._navigation.chemin(_centre(), Vector3(porte[0], 0.0, porte[1]))
	var reste := metres
	for i in range(1, chemin.size()):
		var pas := chemin[i - 1].distance_to(chemin[i])
		if reste <= pas:
			_poser(chemin[i - 1].move_toward(chemin[i], reste) + Vector3.UP * 0.3)
			return
		reste -= pas


func _ogre() -> CharacterBody3D:
	return _epreuves.gardien()


func _foule() -> Array:
	return _epreuves.foule().vivants() if _epreuves.foule() != null else []


func _rapides() -> int:
	return _foule().filter(func(e: Node) -> bool: return e.marche.course > _corps.vitesse).size()


# Tous morts, et plus aucun renfort : l'Ogre est seul.
func _sans_sa_foule() -> void:
	_epreuves.foule()._avant_renfort = INF
	for ennemi in _foule():
		_tuer(ennemi)
	await _secondes(0.1)


# Tout ce que l'épreuve a posé, debout ou mort.
func _ennemis_de_l_epreuve() -> int:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return str(e.get_meta("origine", "")).begins_with("coin") and not e.is_queued_for_deletion()).size()


# Le héros reste aux pieds de l'Ogre jusqu'à ce qu'il lève sa massue.
func _attendre_un_coup(limite := 20.0) -> bool:
	var secondes := 0.0
	while _ogre().zones.is_empty() and secondes < limite:
		_rester_a_ses_pieds()
		await _secondes(IMAGE)
		secondes += IMAGE
	return not _ogre().zones.is_empty()


func _rester_a_ses_pieds() -> void:
	if Bulle.distance_a_plat(_corps.global_position, _ogre().global_position) > 3.5:
		_poser(_ogre().global_position + Vector3(0.0, 0.3, 2.5))


# Jusqu'à ce que sa massue tombe : combien de secondes.
func _attendre_l_impact() -> float:
	var secondes := 0.0
	while _ogre() != null and not _ogre().zones.is_empty():
		await _secondes(IMAGE)
		secondes += IMAGE
	return secondes


# --- Dans son coin ------------------------------------------------------------------

func _l_ogre_dans_son_coin() -> void:
	print("\n-- L'Ogre dans son coin --")
	_verifier(_epreuves.gardien() == null and _epreuves.vivants() == 0, "avant l'ouverture : personne")
	await _ouvrir(45.0, 2)
	_verifier(_ogre() != null and _ogre().pv_max == 31174, "niveau 2 : 31 174 points de vie (%s)" % (_ogre().pv_max if _ogre() != null else "aucun gardien"))
	await _ouvrir(45.0)
	_verifier(_ogre().pv_max == 34008 and _ogre().personnage.obtenir_pv() == 34008, "niveau 3 : 34 008 points de vie (%d)" % _ogre().pv_max)
	_verifier(_ogre().get_parent() == _vagues and _ogre().id_pnj == "gardien_ogre", "l'Ogre des cimes, sous le nœud des vagues")
	await _secondes(6.0)
	_verifier(Bulle.distance_a_plat(_ogre().global_position, _centre()) < 3.0 and not _ogre().marche.en_poursuite(), "héros à 45 m : il attend au centre")
	_verifier(_ogre().lecteur.current_animation.ends_with(_ogre().anim_repos), "sans frapper dans le vide")
	_verifier(_foule().all(func(e: Node3D) -> bool: return Bulle.distance_a_plat(e.global_position, _centre()) < 14.0), "sa foule autour de lui")
	_verifier(_epreuves.vivants() == 11, "onze en tout, comptés avec la vague")


func _sa_petite_foule() -> void:
	print("\n-- Sa petite foule --")
	_verifier(_foule().size() == 10 and _rapides() == 3, "dix squelettes, dont trois plus rapides que le héros (%d, %d)" % [_foule().size(), _rapides()])
	var un: CharacterBody3D = _foule()[0]
	_verifier(absf(un.get_meta("coup") - Danger.coup(1, 3, 40)) < 0.01, "leurs coups sont ceux de la vague 1 (%.1f)" % un.get_meta("coup"))
	_se_poser(3.0)
	_epreuves.foule()._avant_renfort = INF
	var ensemble := 0
	var frappeurs := {}
	for i in 600:
		await _secondes(IMAGE)
		var levent := _foule().filter(func(e: Node) -> bool: return e._impact_dans >= 0.0)
		ensemble = maxi(ensemble, levent.size())
		for ennemi in levent:
			frappeurs[ennemi] = true
	_verifier(ensemble > 0 and ensemble <= 4 and frappeurs.size() > 1, "quatre au plus frappent ensemble (%d à la fois, %d en tout)" % [ensemble, frappeurs.size()])


func _les_renforts() -> void:
	print("\n-- Les renforts --")
	await _ouvrir(45.0)
	await _secondes(1.0)
	var premiers := _foule()
	_experience = 0
	for i in 6:
		_tuer(premiers[i])
	await _secondes(1.0)
	_verifier(_foule().size() == 4 and _experience == 6 * roundi(50 * Assaut.part_de_recompense(1)), "six tués, %d d'expérience, et personne ne vient : il en reste quatre" % _experience)
	_epreuves.foule()._avant_renfort = 0.0
	_tuer(premiers[6])
	await _secondes(0.5)
	_verifier(get_nodes_in_group("sorties_de_terre").size() == 10 and _foule().size() == 3, "trois debout : la terre rougit à dix endroits")
	await _secondes(2.0)
	var nouveaux := _foule().filter(func(e: Node) -> bool: return not e in premiers)
	_verifier(nouveaux.size() == 10 and nouveaux.filter(func(e: Node) -> bool: return e.marche.course > _corps.vitesse).size() == 3, "puis dix autres en sortent, dont trois rapides")
	_verifier(nouveaux.all(func(e: Node3D) -> bool: return e.is_on_floor() and e.modele_racine.position.y > -0.01), "debout sur le sol")
	_experience = 0
	for ennemi in nouveaux:
		_tuer(ennemi)
	await _secondes(0.5)
	_verifier(_experience == 0 and nouveaux.all(func(e: Node) -> bool: return e.butin.is_empty()), "ils ne rapportent rien")
	_verifier(get_nodes_in_group("sorties_de_terre").is_empty(), "pas de nouveaux avant 15 s")


# --- Le combat ----------------------------------------------------------------------

func _il_rentre_blesse() -> void:
	print("\n-- Le héros fuit --")
	await _ouvrir(8.0)
	await _sans_sa_foule()
	_tuer_a_moitie(0.7)
	var blesse: int = _ogre().personnage.obtenir_pv()
	_se_poser(18.0)
	await _secondes(3.0)
	_verifier(_ogre().marche.en_poursuite() and Bulle.distance_a_plat(_ogre().global_position, _centre()) > 5.0, "à 18 m du centre : il vient (%.1f m)" % Bulle.distance_a_plat(_ogre().global_position, _centre()))
	_se_poser(40.0)
	await _secondes(8.0)
	_verifier(Bulle.distance_a_plat(_ogre().global_position, _centre()) < 3.0 and _ogre().personnage.obtenir_pv() == blesse, "le héros fuit : il rentre, avec ses blessures (%d)" % blesse)
	_ogre().subir_degats(10)
	await _secondes(1.0)
	_verifier(_ogre().marche.en_poursuite(), "frappé de loin : il se retourne")
	_ogre().get_node("Saut")._avant = INF
	var loin := 0.0
	for i in 60:
		_ogre().subir_degats(1)
		await _secondes(0.25)
		loin = maxf(loin, Bulle.distance_a_plat(_ogre().global_position, _centre()))
	_verifier(loin > 15.0 and loin < 23.0, "à pied, il ne quitte jamais son coin (%.1f m au plus)" % loin)


func _tuer_a_moitie(part: float) -> void:
	_ogre().personnage.definir_pv(roundi(_ogre().pv_max * part))


# Ce que perd le héros sous la massue, sans armure.
func _son_coup() -> void:
	print("\n-- Son coup --")
	await _ouvrir(3.0)
	await _sans_sa_foule()
	_joueur.personnage.equipement.charger_dictionnaire({})
	await _secondes(0.1)
	_verifier(await _attendre_un_coup(), "il lève sa massue")
	var annonce: float = _ogre().annonce
	var perdu := [0]
	var noter := func(pv: int, maximum: int) -> void: perdu[0] = maxi(perdu[0], maximum - pv)
	_joueur.personnage.pv_change.connect(noter)
	await _attendre_l_impact()
	_joueur.personnage.pv_change.disconnect(noter)
	_verifier(annonce > 1.7 and annonce < 1.9, "%.2f s pour sortir" % annonce)
	_verifier(_joueur.personnage.obtenir_pv_max() == 1200 and absi(perdu[0] - 216) <= 2, "un coup sans armure : 18 %%, %d sur %d" % [perdu[0], _joueur.personnage.obtenir_pv_max()])


# Le bilan d'une partie finie ici, juste après son coup.
func _ce_qu_on_dit_de_cette_mort() -> void:
	print("\n-- Mort sous sa massue --")
	var bilan: Dictionary = _vagues._bilan_de_la_partie(false)
	_verifier(bilan["cause"] == "Ogre des cimes" and bilan["genre"] == "mini_boss", "tué par l'Ogre du coin : une phrase de mini-boss (%s)" % bilan["genre"])
	var dites: Array = range(20).map(func(_i: int) -> String: return Assaut.phrase("moqueries." + bilan["genre"]))
	_verifier(dites.all(func(dite: String) -> bool: return dite != "" and not "île" in dite), "elle ne parle pas d'une île : « %s »" % dites[0])
	var ou := _corps.global_position
	var de_l_ile: CharacterBody3D = GardienDeVague.creer("gardien_ogre")
	_vagues.add_child(de_l_ile)
	de_l_ile.set_physics_process(false)
	_se_poser(60.0)
	de_l_ile.global_position = _corps.global_position + Vector3(3.0, 0.0, 0.0)
	bilan = _vagues._bilan_de_la_partie(false)
	_verifier(bilan["genre"] == "gardien" and "île" in Assaut.phrase("moqueries.gardien"), "tué par un autre Ogre, celui du coin loin de là : la phrase de l'île (%s)" % bilan["genre"])
	de_l_ile.free()
	_poser(ou)


func _il_s_enerve() -> void:
	print("\n-- Sous la moitié de sa vie --")
	var rythmes := []
	for part in [1.0, 0.45]:
		_ogre().get_node("Saut")._avant = INF  # son saut a son test à lui
		_tuer_a_moitie(part)
		await _attendre_un_coup()
		await _attendre_l_impact()
		rythmes.append(await _attendre_le_coup_suivant())
	_verifier(absf(rythmes[0] - 3.4) < 0.25 and absf(rythmes[1] - 2.2) < 0.25, "un coup toutes les 3,4 s, puis toutes les 2,2 s (%.2f, %.2f)" % rythmes)


# D'un coup au suivant, le héros à ses pieds : combien de secondes.
func _attendre_le_coup_suivant() -> float:
	var secondes := 0.0
	while _ogre().zones.is_empty():
		_rester_a_ses_pieds()
		await _secondes(IMAGE)
		secondes += IMAGE
	return secondes + await _attendre_l_impact()


func _la_cuirasse() -> void:
	print("\n-- La cuirasse --")
	_joueur.inventaire.ajouter("cuirasse")
	_joueur.equiper("torse", "cuirasse")
	var de_vague: CharacterBody3D = GardienDeVague.creer("gardien_ogre")
	_vagues.add_child(de_vague)
	de_vague.set_physics_process(false)
	_verifier(Styles.facteur_contre(_joueur, _ogre()) == 1.0 and Styles.facteur_contre(_joueur, de_vague) == 1.5, "ses 50 % en plus : pas ici, mais à la vague 20")
	var contre := Styles.contre(_joueur)
	_verifier(Explosion.force_contre(_ogre(), 100, contre) == 100 and Explosion.force_contre(de_vague, 100, contre) == 150, "pareil pour les explosions et les tirs")
	de_vague.queue_free()


func _pouvoirs() -> Node:
	return _corps.get_node("CombatJoueur").pouvoirs


# --- L'astuce ---------------------------------------------------------------------

# L'Ogre lève sa massue sur le héros, qui sort. [param combien] des siens restent dessous, les
# autres au loin. Ce qui se passe : {"figes", "perdus", "tombes", "heros", "jauge"}.
func _attirer_dessous(combien: int) -> Dictionary:
	await _attendre_un_coup()
	var ogre := _ogre()
	var zone: Dictionary = ogre.zones[0]
	var siens := _foule()
	for i in siens.size():
		siens[i].global_position = _vagues._au_sol(_centre() + Vector3(18.0, 0.0, i * 0.8 - 3.0)) + Vector3.UP * 0.1
		siens[i].etourdir(8.0)
	var devant: Vector3 = (zone["centre"] - ogre.global_position) * Vector3(1.0, 0.0, 1.0)
	_poser(_vagues._navigation.au_plus_pres(zone["centre"] + devant.normalized() * 6.0) + Vector3.UP * 0.2)
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
	var vie_du_heros: int = _joueur.personnage.obtenir_pv()
	var vie: int = ogre.personnage.obtenir_pv()
	var jauge: float = _pouvoirs().jauge
	while ogre.annonce > 0.85:
		await _secondes(IMAGE)
	for i in combien:
		var tour := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / combien)
		siens[i].global_position = _vagues._au_sol(zone["centre"] + tour * (1.2 if i % 2 == 0 else 2.6)) + Vector3.UP * 0.1
		siens[i]._reaction = 0.0
	while ogre.annonce > 0.7:
		await _secondes(IMAGE)
	var figes := siens.slice(0, combien).filter(func(e: Node) -> bool: return e.etat == e.Etat.TOUCHE and e._reaction > 0.8).size()
	while not ogre.zones.is_empty():
		await _secondes(IMAGE)
	return {"figes": figes, "perdus": vie - ogre.personnage.obtenir_pv(), "tombes": siens.size() - _foule().size(),
		"heros": vie_du_heros - _joueur.personnage.obtenir_pv(),
		"jauge": _pouvoirs().jauge - jauge}


func _sa_massue_ecrase_les_siens() -> void:
	print("\n-- Sa massue écrase les siens --")
	_joueur.personnage.equipement.charger_dictionnaire({})
	_corps.get_parent().get_node("Reveil").equiper("mage")
	await _ouvrir(3.0)
	_epreuves.foule()._avant_renfort = INF
	await _secondes(0.5)
	_pouvoirs().jauge = 0.2
	var coup := await _attirer_dessous(5)
	_verifier(coup["figes"] == 5, "juste avant le coup, les cinq dessous se figent (%d)" % coup["figes"])
	_verifier(coup["perdus"] == 3401 and coup["tombes"] == 5, "5 pris : ils meurent, et il perd 10 %% de sa vie (%d, %d)" % [coup["tombes"], coup["perdus"]])
	_verifier(coup["heros"] == 0 and coup["jauge"] == 0.0, "héros sorti à temps : rien, et la jauge ne bouge pas (%d, %.4f)" % [coup["heros"], coup["jauge"]])
	var ogre := _ogre()
	var ici := ogre.global_position
	_verifier(ogre.get_node_or_null("MotDuCoin") != null, "« Massue coincée ! » au-dessus de lui")
	_rester_a_ses_pieds()
	var bouge := 0.0
	var coups := 0
	for i in 170:
		await _secondes(IMAGE)
		_rester_a_ses_pieds()
		bouge = maxf(bouge, ogre.global_position.distance_to(ici))
		coups += ogre.zones.size()
	_verifier(bouge < 0.1 and coups == 0, "massue coincée : presque 3 s sans bouger ni frapper (%.2f m, %d)" % [bouge, coups])
	_verifier(await _attendre_un_coup(2.0) and ogre.get_node_or_null("MotDuCoin") == null, "puis il la relève, et frappe encore")
	await _attendre_l_impact()
	await _douze_pris_et_aucun()


func _douze_pris_et_aucun() -> void:
	for ennemi in _foule().slice(0, 2):
		_tuer(ennemi)
	_epreuves.foule()._avant_renfort = 0.0
	await _secondes(2.2)
	_epreuves.foule()._avant_renfort = INF
	_verifier(_foule().size() >= 12, "des renforts (%d debout)" % _foule().size())
	var coup := await _attirer_dessous(12)
	_verifier(coup["tombes"] == 12 and coup["perdus"] == 6802, "12 pris : 20 %% de sa vie au plus (%d, %d)" % [coup["tombes"], coup["perdus"]])
	await _secondes(3.2)
	coup = await _attirer_dessous(0)
	_verifier(coup["perdus"] == 0 and _ogre().get_node_or_null("MotDuCoin") == null, "aucun pris : il ne perd rien, et rien ne le retient")


func _son_propre_coup_le_tue() -> void:
	print("\n-- Son propre coup le tue --")
	await _ouvrir(3.0)
	_epreuves.foule()._avant_renfort = INF
	await _secondes(0.5)
	var vaincus := [0]
	_ogre().vaincu.connect(func() -> void: vaincus[0] += 1)
	_ogre().personnage.definir_pv(300)
	_experience = 0
	var coup := await _attirer_dessous(4)
	_verifier(coup["perdus"] == 300 and _ogre() == null and vaincus[0] == 1, "4 pris, il lui restait 300 points : il tombe, battu une seule fois")
	_verifier(_joueur.assaut.epreuve["etat"] == Assaut.VAINCU and _experience == 400 + 10 * 8, "l'expérience est la même (%d)" % _experience)
	await _secondes(0.5)
	_verifier(_epreuves.vivants() == 0, "et toute sa foule avec lui")


# --- La fin ------------------------------------------------------------------------

func _il_tombe() -> void:
	print("\n-- L'Ogre tombe --")
	await _ouvrir(12.0)
	_epreuves.foule()._avant_renfort = INF
	await _sans_les_premiers(9)
	_experience = 0
	_ogre().subir_degats(_ogre().personnage.obtenir_pv())
	_verifier(_experience == 400 + roundi(50 * Assaut.part_de_recompense(1)), "battu : 400 d'expérience, et 8 du dernier squelette (%d)" % _experience)
	_verifier(_joueur.assaut.epreuve["etat"] == Assaut.VAINCU and _epreuves.vivants() == 0, "le coin est gagné, et tous tombent avec lui")
	await _secondes(1.0)
	_verifier(_epreuves.gardien() == null and _foule().is_empty() and _ennemis_de_l_epreuve() > 0, "son corps reste un moment")
	await _secondes(20.0)
	_verifier(get_nodes_in_group("sorties_de_terre").is_empty() and _epreuves.vivants() == 0, "20 s plus tard : aucun renfort")
	await _secondes(50.0)
	_verifier(_ennemis_de_l_epreuve() == 0, "70 s plus tard : ni squelette debout, ni corps au sol, ni Ogre (%d)" % _ennemis_de_l_epreuve())


func _sans_les_premiers(combien: int) -> void:
	for ennemi in _foule().slice(0, combien):
		_tuer(ennemi)
	await _secondes(0.1)


func _le_coin_se_ferme() -> void:
	print("\n-- Fermé sans l'avoir battu --")
	await _ouvrir(12.0)
	_verifier(_epreuves.vivants() == 11, "rouvert : un Ogre et dix squelettes neufs")
	_epreuves.fermer()
	await _secondes(0.2)
	_verifier(_epreuves.vivants() == 0 and _ennemis_de_l_epreuve() == 0, "fermé : ils s'en vont tout de suite (%d)" % _ennemis_de_l_epreuve())
