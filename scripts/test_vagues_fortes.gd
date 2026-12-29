extends "res://scripts/test_retour_au_sol.gd"
## =============================================================================
## test_vagues_fortes.gd — Chaque vague est plus forte que la précédente
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vagues_fortes.gd
## Vraie carte d'essai. Squelettes des vagues 1, 5, 11 et 999 ; boss des vagues
## 10 et 1000 (toutes les dix vagues, ils remplacent les squelettes).

const VIE := [0.1, 0.02]     # hausse par vague, puis après la vague 20
const DEGATS := [0.05, 0.01]
const RegleDegats := preload("res://scripts/regle_degats.gd")

var _vagues: Node


func _tout() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	await _ouvrir_la_carte()
	Catalogue.forcer_systeme("geants_vague", false)  # au hasard : voir test_geants_vague.gd
	Catalogue.forcer_systeme("vagues_solides", false)  # les vagues ordinaires, encore celles des autres cartes
	_ev.reprise_imposee = false
	_vagues = _carte.get_node("Vagues")
	_reglages()
	for n: int in [1, 5, 11, 999]:
		await _squelettes(n)
	await _a_tout_niveau()
	_fleche()
	await _un_vrai_coup()
	_grands_nombres()
	var dix := await _boss(10)
	var mille := await _boss(1000)
	_comparer(dix, mille)
	print("%d réussis, %d échecs" % [_reussis, _echecs])
	DirAccess.remove_absolute(FICHIER)
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	await _attendre(func(): return false, nombre)


func _hausse(par_vague: Array, n: int, depuis: int) -> float:
	return 1.0 + par_vague[0] * (mini(n, 20) - depuis) + par_vague[1] * maxi(n - 20, 0)


func _vie(n: int, depuis := 1) -> float:
	return _hausse(VIE, n, depuis)


func _force(n: int, depuis := 1) -> float:
	return _hausse(DEGATS, n, depuis)


func _reglages() -> void:
	var reglages := Catalogue.reglages_vagues()
	_verifier([reglages.get("vie_par_vague"), reglages.get("vie_par_vague_ensuite")] == VIE
		and [reglages.get("degats_par_vague"), reglages.get("degats_par_vague_ensuite")] == DEGATS
		and reglages.get("vague_ralentie") == 20.0, "les réglages sont dans vagues.json")
	var avant := 0.0
	var monte := true
	for n in range(1, 1001):
		monte = monte and _vie(n) > avant
		avant = _vie(n)
	_verifier(monte, "la vie monte à chaque vague, sans plafond (vague 20 : × %.1f, vague 1000 : × %.1f)" % [_vie(20), _vie(1000)])
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])


# Sa vie sans la hausse : celle d'un ennemi pareil, arrivé hors des vagues.
func _a_la_vague_1(ennemi: Node) -> int:
	var pareil: Node = load("res://scenes/ennemi.tscn").instantiate()
	pareil.id_pnj = ennemi.id_pnj
	_carte.add_child(pareil)
	var vie: int = pareil.pv_max
	pareil.free()
	return vie


func _comme_sa_fiche(ennemi: Node, vie: float, force: float) -> bool:
	return absf(ennemi.personnage.obtenir_pv_max() - _a_la_vague_1(ennemi) * vie) <= 1.0 \
		and ennemi.pv_max == ennemi.personnage.obtenir_pv_max() \
		and ennemi.personnage.obtenir_pv() == ennemi.pv_max \
		and ennemi.degats == roundi(int(ennemi.donnees["degats"]) * force)


func _squelettes(n: int) -> void:
	_immortel = true
	var pire := [0]
	_vagues.lancer(n)
	_verifier(await _attendre(func(): return not _vagues.ennemis_vivants().is_empty(), 600), "vague %d : elle arrive" % n)
	await _attendre(func():
		pire[0] = maxi(pire[0], _vagues.ennemis_vivants().size())
		return false, 300)
	var vivants: Array = _vagues.ennemis_vivants()
	var justes := vivants.filter(func(e): return _comme_sa_fiche(e, _vie(n), _force(n))).size()
	_verifier(justes == vivants.size(), "vague %d : vie × %.1f et dégâts × %.2f (%d sur %d ; le premier : %d PV, %d dégâts)" % [
		n, _vie(n), _force(n), justes, vivants.size(), vivants[0].pv_max, vivants[0].degats])
	var barre: Node = vivants[0].get_node_or_null("BarreVie")
	_verifier(barre != null and barre.visible, "vague %d : barre de vie en place" % n)
	_verifier(pire[0] <= 20, "vague %d : %d vivants au plus" % [n, pire[0]])
	var ordinaires := get_nodes_in_group("ennemis").filter(func(e):
		return e.has_method("distance_bord") and "id_pnj" in e and str(e.id_pnj).begins_with("squelette") \
			and e.get_parent() != _vagues and e.est_vivant())
	_verifier(not ordinaires.is_empty() and ordinaires.all(func(e): return int(e.pv_max) == _a_la_vague_1(e) \
			and int(e.degats) == int(e.donnees["degats"])), "vague %d : les %d ennemis de la carte ne changent pas" % [n, ordinaires.size()])
	if n == 999:
		var debut := Time.get_ticks_usec()
		_vagues._demarrer_la_vague()
		var ms := (Time.get_ticks_usec() - debut) / 1000.0
		_verifier(ms < 50.0, "vague 999 : %d squelettes préparés en %.1f ms" % [_vagues._a_creer.size(), ms])
	_vagues.arreter()
	await _images(10)


## La même hausse à tout niveau : à la vague 11, un guerrier a deux fois plus de
## vie qu'un autre arrivé hors des vagues, et la garde quand le héros progresse.
func _a_tout_niveau() -> void:
	var perso = root.get_node("Joueur").personnage
	var depart: int = perso.obtenir_niveau()
	for niveau: int in [1, 60]:
		perso.definir_niveau(niveau)
		await _images(3)
		_vagues.lancer(11)
		await _attendre(func(): return _guerrier() != null, 1200)
		var guerrier := _guerrier()
		_verifier(guerrier.pv_max == 2 * _a_la_vague_1(guerrier), "niveau %d, vague 11 : un guerrier a deux fois sa vie (%d PV)" % [niveau, guerrier.pv_max])
		if niveau == 1:
			_verifier(await _au_niveau_suivant(func(): return absi(guerrier.pv_max - 2 * _a_la_vague_1(guerrier)) <= 1 \
				and guerrier.personnage.obtenir_pv_max() == guerrier.pv_max),
				"vague 11, le héros monte d'un niveau : le guerrier garde deux fois sa vie")
		_vagues.arreter()
		await _images(10)
	perso.definir_niveau(depart)
	await _images(3)


## Lit [param controle] un niveau plus haut, puis remet le niveau et la vie du
## héros : les coups comptés en part de sa vie en dépendent.
func _au_niveau_suivant(controle: Callable) -> bool:
	var perso = root.get_node("Joueur").personnage
	var niveau: int = perso.obtenir_niveau()
	var vie: int = perso.pv_max_sans_equipement()
	perso.gagner_niveaux(1)
	await _images(3)
	var bon: bool = perso.obtenir_niveau() == niveau + 1 and controle.call()
	perso.definir_niveau(niveau)
	perso.definir_pv_max(vie)
	perso.restaurer_tout()
	await _images(3)
	return bon


## Ce que retire un coup de [param ennemi], avant armure : une part de la vie du
## héros, comptée pour l'équipement de référence.
func _subis(ennemi: Node, degats: int) -> int:
	var perso = root.get_node("Joueur").personnage
	var vie: int = perso.pv_max_sans_equipement()
	return roundi(vie * ennemi.part_du_coup
		* RegleDegats.avant_armure(float(perso.degats_subis(degats)) / vie, ennemi.rarete_de_reference()))


func _hors_des_vagues() -> Node:
	return get_nodes_in_group("ennemis").filter(func(e): return "part_du_coup" in e and e.get_parent() != _vagues)[0]


func _guerrier() -> Node:
	for ennemi: Node in _vagues.ennemis_vivants():
		if ennemi.id_pnj == "squelette_guerrier":
			return ennemi
	return null


## Une flèche emporte les dégâts de celui qui la tire.
func _fleche() -> void:
	var tireur: Node = load("res://scenes/ennemi.tscn").instantiate()
	tireur.id_pnj = "squelette_arbaletrier"
	_vagues.add_child(tireur)
	tireur.set_physics_process(false)
	if tireur.has_method("renforcer"):
		tireur.renforcer(_vie(11), _force(11))
	tireur._joueur = _joueur()
	tireur._tirer()
	var fleches := get_nodes_in_group("projectiles_ennemis")
	_verifier(fleches.size() == 1 and fleches[0].degats == _subis(tireur, roundi(int(tireur.donnees["degats"]) * _force(11))),
		"vague 11 : la flèche a les dégâts du tireur")
	for fleche in fleches:
		fleche.free()
	tireur.free()


## Le coup d'un squelette de la vague 11 retire bien ce qu'il annonce.
func _un_vrai_coup() -> void:
	_vagues.lancer(11)
	await _attendre(func(): return not _vagues.ennemis_vivants().is_empty(), 600)
	_immortel = false
	var perso = root.get_node("Joueur").personnage
	perso.invulnerable = false
	var ennemi: Node3D = _vagues.ennemis_vivants()[0]
	var retire := [0]
	var avant := [perso.obtenir_pv()]
	perso.pv_change.connect(func(pv: int, _m: int):
		if pv < avant[0] and retire[0] == 0:
			retire[0] = avant[0] - pv
		avant[0] = pv)
	for autre: Node3D in _vagues.ennemis_vivants():
		if autre != ennemi:
			autre.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.global_position = _joueur().global_position + Vector3(1.2, 0.0, 0.0)
	await _attendre(func(): return retire[0] > 0, 600)
	var attendus: int = roundi(_subis(ennemi, ennemi.degats) * (1.0 - _joueur().get_node("CombatJoueur").reduction_armure()))
	_verifier(ennemi.part_du_coup == 0.35 and _hors_des_vagues().part_du_coup == 1.0,
		"un squelette de vague frappe à 35 %, les autres à 100 %")
	_verifier(retire[0] == attendus and ennemi.degats > int(ennemi.donnees["degats"]),
		"vague 11 : un coup retire %d (attendu %d, sa fiche %d)" % [retire[0], attendus, ennemi.donnees["degats"]])
	_immortel = true
	_vagues.arreter()
	await _images(5)


func _grands_nombres() -> void:
	var cadre: Node = _joueur().get_node("Ciblage")._cadre
	cadre.montrer("Cethiel", 3589000, 3589000)
	var texte: String = cadre.chiffres.text
	_verifier(texte == "3\u00a0589\u00a0000 / 3\u00a0589\u00a0000", "grands nombres lisibles sur la barre (%s)" % texte)
	_verifier(cadre.chiffres.get_minimum_size().x <= cadre.barre.custom_minimum_size.x, "ils tiennent dans la barre")
	cadre.montrer("Squelette", 75, 1000)
	_verifier(cadre.chiffres.text == "75 / 1000", "petits nombres : comme avant (%s)" % cadre.chiffres.text)
	cadre.cacher()


## Les boss de la vague [param n], tels qu'ils arrivent : vies et dégâts relevés.
func _boss(n: int) -> Dictionary:
	_joueur().get_node("VolPlane").arreter()
	_joueur().global_position = Vector3(0.0, 1.0, 0.0)
	load("res://scripts/commandes_terminal.gd").executer("/vague %d" % n)
	_verifier(await _attendre(func(): return _ev.est_la_manche() and _ev.memoire.manche == n), "vague %d : celle des boss" % n)
	await _images(10)
	await _au_lac(_ev)
	_immortel = true
	await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 2, 4000)
	await _images(10)
	var trouve := {}
	_verifier(_vagues.ennemis_vivants().is_empty(), "vague %d : pas de squelettes en plus" % n)
	var boss: Node3D = _ev._corps_du_boss()
	trouve["Cethiel, vie"] = boss.personnage.obtenir_pv_max()
	_verifier(boss.personnage.obtenir_pv() == boss.pv_max and boss._barre.valeur() == boss.pv_max, "vague %d : barre de Cethiel pleine" % n)
	# Ses griffes, telles qu'elles s'abattent.
	var coups := []
	var griffes: Node = boss.get_node("Griffes")
	var noter := func(degats: int): coups.append(degats)
	griffes.a_griffe.connect(noter)
	await _attendre(func():
		_joueur().global_position = boss.global_position + boss.avant() * (boss.rayon_corps + 1.0) + Vector3.UP * 0.2
		return not coups.is_empty(), 1500)
	griffes.a_griffe.disconnect(noter)
	# Le héros monte d'un niveau : le boss garde sa vie renforcée.
	_verifier(await _au_niveau_suivant(func(): return boss.personnage.obtenir_pv_max() == trouve["Cethiel, vie"] \
		and boss.pv_max == trouve["Cethiel, vie"]), "vague %d, le héros monte d'un niveau : Cethiel garde sa vie" % n)
	trouve["Cethiel, griffes"] = coups[0] if not coups.is_empty() else 0
	# Relevé, il garde la même force.
	await _images(200)
	boss.subir_degats(100000000)
	await _attendre(func(): return _ev.memoire.etat.get("phase") == "montee")
	_ev._relever_le_boss(boss.global_position)
	trouve["Cethiel relevé, vie"] = boss.personnage.obtenir_pv()
	# Le dragon volant, avec ses paliers.
	var dragon := _combat_dragon()
	await _images(10)
	var vie: int = dragon.cible.personnage.obtenir_pv_max()
	trouve["dragon, vie"] = vie
	_verifier(dragon._barre._barre.max_value == vie, "vague %d : barre du dragon à sa taille" % n)
	_verifier(dragon.cible.plancher == roundi(vie * 5.0 / 6.0), "vague %d : premier palier du dragon à 5/6 (%d sur %d)" % [n, dragon.cible.plancher, vie])
	coups.clear()
	dragon.coup_porte.connect(func(_genre: String, degats: int): coups.append(degats), CONNECT_ONE_SHOT)
	dragon._blesser("morsure", {})
	trouve["dragon, morsure"] = coups[0]
	# Le monstre de la première île.
	var iles: Node3D = _carte.get_node("Essais/IlesVolantes")
	await _attendre(func(): return iles.get_node_or_null("Gardiens") != null, 900)
	var gardiens: Node = iles.get_node("Gardiens")
	gardiens.reinitialiser()
	_joueur().velocity = Vector3.ZERO
	_joueur().global_position = iles.to_global(iles.centre(0)) + Vector3(0.0, 0.2, 3.0)
	await _attendre(func(): return is_instance_valid(gardiens.gardien) and gardiens.gardien.actif, 600)
	var monstre: Node = gardiens.gardien
	trouve["gardien, vie"] = monstre.personnage.obtenir_pv_max()
	var force = monstre.get("force")
	trouve["gardien, force"] = force if force != null else 1.0
	_verifier(monstre.personnage.obtenir_pv() == monstre.pv_max, "vague %d : gardien à pleine vie" % n)
	print("  vague %d : %s" % [n, trouve])
	return trouve


func _comparer(dix: Dictionary, mille: Dictionary) -> void:
	_verifier(dix["gardien, force"] == 1.0, "vague 10 : rien ne change")
	for quoi: String in dix:
		var fois := _vie(1000, 10) if "vie" in quoi else _force(1000, 10)
		var ecart: float = absf(float(mille[quoi]) / float(dix[quoi]) - fois)
		_verifier(ecart < fois * 0.03, "vague 1000 : %s × %.1f (%s puis %s)" % [quoi, fois, dix[quoi], mille[quoi]])
