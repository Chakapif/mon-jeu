extends "res://scripts/test_epreuve_quittee.gd"
## =============================================================================
## test_gardien_en_marche.gd — Pas battu à temps, le gardien d'un coin marche sur le château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardien_en_marche.gd
## La vraie carte, la vraie vague, le vrai fichier de partie. La foule tombe quand elle gênerait
## la mesure, le gardien marche et frappe tout seul.
## Un seul groupe : -- marche, -- foule, -- attente, -- quitter ou -- fin. Sans rien, les cinq.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const IMAGE := 1.0 / 60.0
const EN_CHEMIN := Vector3(30.0, 0.0, -100.0)  # sur la route du nord

var _experience := 0


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_offrandes_manches.cfg"
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_auto.chemin = CHEMIN
	_auto.demarrer()
	await _ouvrir()
	var groupes := {
		"marche": [_il_part, _il_casse_la_herse, _dans_la_cour, _battu_au_chateau],
		"foule": [_son_astuce_en_chemin, _son_saut_en_chemin, _a_l_abri_en_plein_saut],
		"attente": [_sans_vague, _lancee_aupres_de_luthien, _battu_dans_son_coin, _la_vague_de_cethiel],
		"quitter": [_quitte_en_chemin, _quitte_tous_abattus, _quitte_au_pied_du_donjon, _sans_vague_dans_le_fichier],
		"fin": [_la_commande_d_un_seul_coup, _la_commande, _les_arrets, _le_heros_meurt],
	}
	var voulus := OS.get_cmdline_user_args()
	for nom: String in groupes:
		if voulus.is_empty() or nom in voulus:
			for essai: Callable in groupes[nom]:
				await essai.call()
	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

# Le coin 1 ouvert depuis [param temps] s, aucune vague, la [param vague] à venir, le héros loin.
func _coin_ouvert(vague: int, temps: float) -> void:
	_vagues.arreter()
	_epreuves.fermer()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.reveil = Assaut.FAIT
	_joueur.assaut.prochaine = vague
	_joueur.assaut.essai = true
	_joueur.quetes.abandonner("quete_vagues")
	_epreuves.forcer(1)
	_poser(LOIN)
	await _secondes(0.3)
	_epreuve()["temps_s"] = temps


func _ogre() -> CharacterBody3D:
	return _epreuves.gardien()


func _part_de_vie() -> float:
	return float(_ogre().personnage.obtenir_pv()) / _ogre().pv_max


func _herse() -> Node3D:
	return _vagues.get_node("Herse")


# Le château ne tombe pas pendant qu'on regarde ailleurs. Rend les secondes passées.
func _jusqu_a(vrai: Callable, limite: float) -> float:
	var secondes := 0.0
	while not vrai.call() and secondes < limite:
		_joueur.assaut.vie = 1.0
		await _secondes(IMAGE)
		secondes += IMAGE
	return secondes


func _en_route() -> bool:
	return _epreuve().get("etat", "") == Assaut.EN_ROUTE


# Tous ceux de la vague, sauf le gardien. Les paquets pas encore partis tombent en arrivant.
func _abattre_la_foule() -> void:
	await _jusqu_a(func() -> bool:
		for ennemi in _vagues.ennemis_vivants():
			if ennemi != _ogre():
				_tuer(ennemi)
		return _vagues.restants() == int(_ogre() in _vagues.ennemis_vivants()), 27.0)


# La vague 2 et le gardien partis tout de suite, la foule abattue.
func _en_marche(vague := 2) -> void:
	await _coin_ouvert(vague, 10.0)
	Commandes.executer("/epreuve depart")
	await _jusqu_a(_en_route, 2.0)
	await _abattre_la_foule()


func _a_pied_jusqu_a_la_porte() -> float:
	var porte: Array = Assaut.reglages()["porte"][0]
	var chemin: PackedVector3Array = _vagues._navigation.chemin(_ogre().global_position, Vector3(porte[0], 0.0, porte[1]))
	return range(1, chemin.size()).reduce(func(total: float, i: int) -> float: return total + chemin[i - 1].distance_to(chemin[i]), 0.0)


# --- Du coin au château ---------------------------------------------------------------

var _depuis_l_alerte := 0.0


func _compter(delta := IMAGE) -> void:
	_depuis_l_alerte += delta


func _il_part() -> void:
	print("\n-- Pas battu à 2 min 30 --")
	await _coin_ouvert(2, 119.0)
	var ogre := _ogre()
	ogre.personnage.definir_pv(roundi(ogre.pv_max * 0.4))
	_epreuves.alerte.connect(func(_rang: int) -> void:
		_depuis_l_alerte = 0.0
		physics_frame.connect(_compter), CONNECT_ONE_SHOT)
	await _jusqu_a(func() -> bool: return _depuis_l_alerte >= 29.0, 32.0)
	_verifier(_vagues.numero == 2 and not _en_route() and Bulle.distance_a_plat(ogre.global_position, _epreuves.centre(1)) < 3.0, "29 s après l'alerte, il est encore dans son coin")
	var vie: int = ogre.personnage.obtenir_pv()
	var total: int = _vagues._total
	ogre.rester_coince(5.0)  # en plein combat, la massue coincée
	await _jusqu_a(_en_route, 5.0)
	_verifier(absf(_depuis_l_alerte - 30.0) < 0.5, "il part %.1f s après l'alerte" % _depuis_l_alerte)
	_verifier("Ogre des cimes" in _message() and "château" in _message(), "et c'est dit : %s" % _message())
	_verifier(_ogre() == ogre and _gardiens() == 1 and ogre.personnage.obtenir_pv() == vie, "lui-même, avec ses blessures (%d)" % vie)
	var loin := _a_pied_jusqu_a_la_porte()
	_verifier(loin > 70.0 and loin < 90.0 and ogre.global_position.z < -60.0, "à %.0f m de la porte, sur la route du nord" % loin)
	_verifier(ogre in _vagues.ennemis_vivants() and _vagues._total == total + 1, "il compte avec la vague")
	_verifier(_epreuves.vivants() == 0 and _foule().is_empty(), "sa petite foule ne vient pas")
	_verifier(get_nodes_in_group("epreuves_ouvertes").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(), "plus de colonne dans le coin")
	_verifier("Ogre des cimes marche sur le château" in _suivi() and not "La Rivière" in _suivi(), "le suivi dit où il est : %s" % _suivi())
	await _abattre_la_foule()
	var ici := ogre.global_position
	await _secondes(2.0)
	_verifier(ogre.get_node_or_null("MotDuCoin") == null and absf(Bulle.distance_a_plat(ogre.global_position, ici) - 4.4) < 0.7, "il marche, à 2,2 m/s (%.1f m en 2 s)" % Bulle.distance_a_plat(ogre.global_position, ici))
	_verifier(_vagues.en_cours(), "toute la foule abattue : la vague ne finit pas sans lui")


func _il_casse_la_herse() -> void:
	print("\n-- La herse --")
	_verifier(_herse().baissee() and _herse().reste > 0.3, "témoin : la foule ne l'a pas cassée (il en reste %.2f)" % _herse().reste)
	await _jusqu_a(func() -> bool: return _herse().distance(_ogre().global_position) < 4.0, 60.0)
	_verifier(_depuis_l_alerte > 60.0 and _depuis_l_alerte < 75.0, "à la porte %.0f s après l'alerte" % _depuis_l_alerte)
	var coups := [0]
	_ogre().coup_donne.connect(func() -> void: coups[0] += 1)
	await _jusqu_a(func() -> bool: return not _herse().baissee(), 10.0)
	_verifier(not _herse().baissee() and coups[0] <= 1, "cassée d'un seul coup")


func _dans_la_cour() -> void:
	print("\n-- Dans la cour --")
	await _jusqu_a(func() -> bool: return _vagues.dedans() > 0, 20.0)
	_verifier(_vagues.dedans() == 6, "il pèse %d squelettes" % _vagues.dedans())
	_joueur.assaut.vie = 1.0
	await _secondes(10.0)
	var perdu: float = (1.0 - _joueur.assaut.vie) * 1000.0
	_verifier(absf(perdu - 92.8) < 3.0, "le château perd %.0f points sur 1 000 en 10 s, il tomberait en 1 min 48" % perdu)
	_verifier(_experience == 0, "témoin : rien gagné encore")


func _battu_au_chateau() -> void:
	print("\n-- Battu là-bas --")
	_joueur.personnage.experience_gagnee.connect(func(montant: int) -> void: _experience += montant)
	var ici := _ogre().global_position
	_tuer(_ogre())
	_verifier(_experience == 400, "400 d'expérience (%d)" % _experience)
	_verifier(_fiches_du_coin().size() == 1 and _cles(_fiches_du_coin()[0]) == Array(Epreuves.objets(1, Epreuves.couleur(_joueur.assaut.graine_de_la_partie(), 1))),
		"ses trois objets, de la couleur tirée au début de la partie %s" % [_cles(_fiches_du_coin()[0]) if not _fiches_du_coin().is_empty() else []])
	_verifier(Assaut.dans_la_cour(_fiches_du_coin()[0]["centre"]) and Bulle.distance_a_plat(_fiches_du_coin()[0]["centre"], ici) < 12.0, "dans la cour, là où il est tombé")
	await _secondes(0.5)
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 3, "lui et la foule abattus : la vague finit")
	_verifier(_epreuve().is_empty() and _gardiens() == 1, "l'épreuve est finie, son corps reste un moment")
	await _secondes(6.0)
	_verifier(_gardiens() == 0, "puis s'en va")


# --- Avec toute la foule ----------------------------------------------------------------

# En route, posé en chemin, le héros à ses pieds et la foule figée au loin.
func _au_milieu_du_chemin() -> void:
	await _coin_ouvert(2, 10.0)
	Commandes.executer("/epreuve depart")
	await _jusqu_a(_en_route, 2.0)
	await _secondes(5.0)
	_ogre().global_position = _vagues._navigation.au_plus_pres(_vagues._au_sol(EN_CHEMIN))
	_poser(_ogre().global_position + Vector3(0.0, 0.3, 2.5))
	for ennemi in _vagues.ennemis_vivants():
		if ennemi != _ogre():
			ennemi.etourdir(60.0)
	await _secondes(0.1)


func _son_astuce_en_chemin() -> void:
	print("\n-- Son astuce, avec les squelettes de la vague --")
	await _au_milieu_du_chemin()
	var ogre := _ogre()
	ogre.get_node("Saut")._avant = INF
	await _jusqu_a(func() -> bool: return not ogre.zones.is_empty(), 10.0)
	_verifier(not ogre.zones.is_empty(), "le héros à ses pieds : il lève sa massue")
	var zone: Dictionary = ogre.zones[0]
	var siens: Array = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e != ogre and e.repoussable()).slice(0, 5)
	for i in siens.size():
		siens[i].global_position = _vagues._au_sol(zone["centre"] + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 5.0) * 1.5) + Vector3.UP * 0.1
	_poser(_vagues._navigation.au_plus_pres(ogre.global_position + Vector3(0.0, 0.0, 12.0)) + Vector3.UP * 0.3)
	var vie: int = ogre.personnage.obtenir_pv()
	var abattus: int = _vagues._abattus
	await _jusqu_a(func() -> bool: return ogre.zones.is_empty(), 3.0)
	_verifier(vie - ogre.personnage.obtenir_pv() == roundi(ogre.pv_max * 0.1) and _vagues._abattus == abattus + 5, "5 pris dessous : ils tombent, comptés dans la vague, et il perd 10 %% de sa vie (%d)" % (vie - ogre.personnage.obtenir_pv()))
	_verifier(ogre.get_node_or_null("MotDuCoin") != null, "et sa massue reste coincée")
	_verifier(Styles.facteur_contre(_joueur, ogre) == 1.0, "la cuirasse ne fait pas plus mal contre lui")


func _son_saut_en_chemin() -> void:
	print("\n-- Son saut --")
	var ogre := _ogre()
	await _secondes(4.0)
	_poser(ogre.global_position + Vector3(0.0, 0.3, 8.0))
	ogre.get_node("Saut").avancer_le_prochain()
	await _jusqu_a(func() -> bool: return ogre.get_node("Saut").en_cours(), 6.0)
	_verifier(ogre.get_node("Saut").en_cours(), "il saute encore sur le héros qu'il poursuit")
	await _jusqu_a(func() -> bool: return not ogre.get_node("Saut").en_cours(), 3.0)


# Le héros passe la porte pendant que l'Ogre se prépare.
func _a_l_abri_en_plein_saut() -> void:
	print("\n-- Le héros rentre pendant son saut --")
	var ogre := _ogre()
	var saut: Node = ogre.get_node("Saut")
	var herse := _herse()
	herse.reste = 1.0
	ogre.global_position = _vagues._au_sol(herse.devant(ogre.global_position, 12.0)) + Vector3.UP * 0.1
	_poser(_vagues._au_sol(herse.devant(ogre.global_position, 5.0)) + Vector3.UP * 0.3)
	Etourdissement.lever(_corps)
	ogre._annuler()
	ogre._attente = 0.0
	saut.avancer_le_prochain()
	await _jusqu_a(func() -> bool: return saut.previent(), 6.0)
	_verifier(saut.previent() and herse.baissee(), "devant la herse baissée, il prévient")
	_poser(_vagues._au_sol(herse.devant(ogre.global_position, -5.0)) + Vector3.UP * 0.3)
	_verifier(herse.dans_la_cour(_corps.global_position), "le héros est dans la cour")
	await _jusqu_a(func() -> bool: return not saut.en_cours(), 3.0)
	_verifier(herse.baissee() and herse.dehors(ogre.global_position) and not Etourdissement.est_etourdi(_corps), "l'Ogre reste dehors, et le héros n'a rien")


# --- Jamais sans vague --------------------------------------------------------------------

# La partie du premier essai : il est resté dans son coin, son temps a dépassé 2 min 30.
func _sans_vague() -> void:
	print("\n-- Aucune vague : il attend --")
	await _coin_ouvert(3, 400.0)
	await _quitter_et_revenir()
	await _secondes(60.0)
	_verifier(not _en_route() and not _vagues.en_cours() and _gardiens() == 1 and Bulle.distance_a_plat(_ogre().global_position, _epreuves.centre(1)) < 3.0,
		"partie du premier essai rouverte, 60 s plus tard : il est dans son coin")


func _lancee_aupres_de_luthien() -> void:
	print("\n-- La vague 3 lancée auprès de Luthien --")
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(0.2)
	_verifier(_epreuve()["temps_s"] >= 400.0, "le temps ne revient pas à 120 s (%.0f)" % _epreuve()["temps_s"])
	await _abattre_la_foule()
	await _secondes(1.0)
	_verifier(_vagues.en_cours() and _vagues.restants() == 0 and not _en_route(), "la foule abattue, lui dans son coin : la vague l'attend")
	await _jusqu_a(_en_route, 40.0)
	_verifier(absf(_vagues._depuis - 30.0) < 0.5 and _gardiens() == 1, "il part %.1f s après la vague, et il n'y en a qu'un" % _vagues._depuis)
	_tuer(_ogre())
	await _secondes(0.5)
	_verifier(_joueur.assaut.offrandes.size() == 1 and _epreuve().is_empty() and not _vagues.en_cours(), "battu en chemin : ses trois objets, l'épreuve et la vague sont finies")


func _battu_dans_son_coin() -> void:
	print("\n-- Battu dans son coin, pendant la vague --")
	await _coin_ouvert(2, 50.0)
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(0.2)
	await _abattre_la_foule()
	_verifier(_vagues.en_cours() and _vagues._depuis < 25.0, "témoin : la vague l'attend")
	_tuer(_ogre())
	await _secondes(0.5)
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 3, "elle finit avec lui")


# Pas de foule à suivre, et le combat du lac a sa propre fin.
func _la_vague_de_cethiel() -> void:
	print("\n-- La vague de Cethiel --")
	await _coin_ouvert(10, 400.0)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(35.0)
	_verifier(_vagues.numero == 10 and _vagues._total == 0 and not _en_route() and _gardiens() == 1, "aucune foule : il reste dans son coin")
	_verifier(not &"epreuve" in _vagues._retenues, "et ne retient pas la fin du combat")
	if not _joueur.personnage.est_vivant():  # le combat du lac l'a tué : les essais suivants le veulent debout
		await _attendre_l_ecran(6.0)
		await _fermer_l_ecran()
		await _attendre_le_retour()
	_vagues.arreter()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	await _secondes(0.5)


# --- Quitter -----------------------------------------------------------------------------

func _quitte_en_chemin() -> void:
	print("\n-- Quitter pendant sa marche --")
	await _coin_ouvert(2, 10.0)
	Commandes.executer("/epreuve depart")
	await _jusqu_a(_en_route, 2.0)
	_ogre().personnage.definir_pv(roundi(_ogre().pv_max * 0.61))
	await _secondes(7.0)
	for ennemi in _vagues.ennemis_vivants().slice(0, 20):
		if ennemi != _ogre():
			_tuer(ennemi)
	await _secondes(0.5)
	var ou := _ogre().global_position
	var vie := _part_de_vie()
	var total: int = _vagues._total
	var debout: int = _vagues.restants()
	await _quitter_et_revenir()
	await _secondes(1.5)
	_verifier(_gardiens() == 1 and _en_route() and _ogre() in _vagues.ennemis_vivants(), "un seul, en route avec la vague")
	_verifier(Bulle.distance_a_plat(_ogre().global_position, ou) < 1.0 and absf(_part_de_vie() - vie) < 0.001, "au même endroit, avec ses blessures (%.2f m, %.3f pour %.3f)" % [
		Bulle.distance_a_plat(_ogre().global_position, ou), _part_de_vie(), vie])
	_verifier(_vagues._total == total and _vagues.restants() == debout and _foule().is_empty(), "la vague a le même compte, sans petite foule (%d sur %d)" % [_vagues.restants(), _vagues._total])
	var ici := _ogre().global_position
	_verifier(not _ogre().is_physics_processing(), "il attend qu'on se repère, comme les autres")
	await _secondes(5.0)
	_verifier(Bulle.distance_a_plat(_ogre().global_position, ici) > 3.0, "puis il repart")


func _quitte_tous_abattus() -> void:
	print("\n-- Quitter, la foule abattue et lui debout --")
	await _abattre_la_foule()
	await _secondes(0.5)
	await _quitter_et_revenir()
	await _secondes(4.0)
	_verifier(_vagues.en_cours() and _gardiens() == 1 and _en_route(), "en route : la vague l'attend encore")
	await _coin_ouvert(2, 119.5)
	await _secondes(1.0)
	await _abattre_la_foule()
	await _secondes(0.5)
	_verifier(_vagues.en_cours() and not _en_route(), "témoin : il est encore dans son coin")
	await _quitter_et_revenir()
	await _secondes(1.0)
	_verifier(_vagues.en_cours() and _gardiens() == 1 and _ogre() != null, "dans son coin : la vague l'attend aussi")
	await _jusqu_a(_en_route, 40.0)
	_verifier(_en_route() and _gardiens() == 1, "et il part à son heure (%.1f s)" % _vagues._depuis)


# Vu du ciel, le premier sol au-dessus de lui est le rebord du donjon.
func _quitte_au_pied_du_donjon() -> void:
	print("\n-- Quitter pendant qu'il frappe le donjon --")
	await _en_marche()
	_joueur.assaut.atteinte = true
	var siege: Node = _vagues.get_node("SiegeDuDonjon")
	_ogre().global_position = siege._ou[0] + Vector3.UP * 0.1
	_ogre().marche.reprendre_au_plus_pres()
	await _jusqu_a(func() -> bool: return siege.a_une_place(_ogre()) and _ogre().marche.arrive(), 20.0)
	var ici := _ogre().global_position
	var rebord: float = _vagues._au_sol(ici).y
	_verifier(siege.a_une_place(_ogre()) and ici.y < 1.0 and rebord > 3.0, "témoin : il est au pied du mur (%.1f m), sous le rebord (%.1f m)" % [ici.y, rebord])
	await _quitter_et_revenir()
	await _secondes(1.5)
	_verifier(_en_route() and _ogre().global_position.distance_to(ici) < 1.0, "partie rouverte : toujours en bas, à %.2f m de là" % _ogre().global_position.distance_to(ici))
	_vagues.arreter()


func _sans_vague_dans_le_fichier() -> void:
	print("\n-- « En route » sans vague, dans un fichier abîmé --")
	await _coin_ouvert(2, 60.0)
	_ogre().personnage.definir_pv(roundi(_ogre().pv_max * 0.5))
	await _secondes(0.5)
	_auto.conclure()
	_epreuve().merge({"etat": Assaut.EN_ROUTE, "x": EN_CHEMIN.x, "z": EN_CHEMIN.z, "temps_s": 200.0}, true)
	await _quitter_et_revenir()
	await _secondes(4.0)
	_verifier(not _en_route() and _gardiens() == 1 and Bulle.distance_a_plat(_ogre().global_position, _epreuves.centre(1)) < 3.0
		and absf(_part_de_vie() - 0.5) < 0.01, "il retourne au coin, avec ses blessures")


# --- Les commandes et la fin d'une partie ----------------------------------------------------

func _la_commande() -> void:
	print("\n-- /epreuve depart --")
	await _coin_ouvert(2, 10.0)
	var dit := Commandes.executer("/epreuve depart")
	await _secondes(1.0)
	_verifier(_vagues.numero == 2 and _en_route() and _gardiens() == 1, "la vague part, et lui aussi, tout de suite : %s" % dit)
	_verifier("déjà" in Commandes.executer("/epreuve depart"), "une seconde fois : %s" % Commandes.executer("/epreuve depart"))
	await _coin_ouvert(2, 119.5)
	await _secondes(5.0)
	_verifier(_vagues.en_cours() and not _en_route(), "témoin : la vague est partie seule, lui pas encore")
	dit = Commandes.executer("/epreuve depart")
	await _secondes(0.2)
	_verifier(_en_route(), "la vague déjà partie : lui seul part, sans attendre : %s" % dit)


# Un bouton de la liste F2 ne lance qu'une commande, et l'Ogre d'avant est peut-être battu.
func _la_commande_d_un_seul_coup() -> void:
	print("\n-- /epreuve 1 moitie, /epreuve 1 depart --")
	await _coin_ouvert(2, 10.0)
	_ogre().personnage.definir_pv(1)
	_ogre().subir_degats(10)
	await _secondes(0.5)
	_verifier(_epreuve()["etat"] == Assaut.VAINCU and "Aucun" not in Commandes.executer("/epreuve 1 moitie"), "l'Ogre vient d'être battu : un autre est là")
	await _secondes(0.5)
	_verifier(_epreuves.garde_son_coin() and _ogre().sous_la_moitie() and _part_de_vie() > 0.45, "juste sous la moitié de sa vie : %.2f" % _part_de_vie())
	_epreuves.fermer()
	await _secondes(0.2)
	var dit := Commandes.executer("/epreuve 1 depart")
	await _secondes(1.0)
	_verifier(_vagues.numero == 2 and _en_route() and _gardiens() == 1 and _part_de_vie() > 0.99, "coin fermé, /epreuve 1 depart : la vague part, et un Ogre neuf avec elle : %s" % dit)
	dit = Commandes.executer("/epreuve 1 depart")
	await _secondes(1.0)
	_verifier(_vagues.numero == 2 and _en_route() and _gardiens() == 1, "une seconde fois : un seul Ogre, reparti de loin : %s" % dit)
	await _abattre_la_foule()
	Commandes.executer("/epreuve 1 depart")
	await _secondes(1.0)
	_verifier(_vagues.numero == 2 and _vagues.en_cours() and _en_route() and _gardiens() == 1, "quand il ne reste que lui : la vague ne finit pas, il repart de loin")
	_epreuves.fermer()
	_verifier(Commandes.executer("/epreuve 1 ogre").begins_with("Usage") and not _epreuves.ouverte(), "un mot inconnu : dit comment faire, n'ouvre rien")


func _les_arrets() -> void:
	print("\n-- /vague stop, /stop --")
	Commandes.executer("/vague porte")
	await _secondes(0.2)
	_verifier(_en_route() and _herse().distance(_ogre().global_position) < 30.0, "/vague porte l'amène avec la foule")
	Commandes.executer("/vague stop")
	_verifier(not _vagues.en_cours() and _epreuve().is_empty() and _gardiens() == 0, "/vague stop : plus de vague, plus de gardien")
	await _en_marche()
	_ogre().personnage.definir_pv(roundi(_ogre().pv_max * 0.5))
	await _secondes(0.5)
	_vagues.arreter()  # ce que fait /stop
	await _secondes(1.0)
	_verifier(not _en_route() and _gardiens() == 1 and Bulle.distance_a_plat(_ogre().global_position, _epreuves.centre(1)) < 3.0
		and absf(_part_de_vie() - 0.5) < 0.01, "la vague arrêtée sans fermer le coin : il y retourne, blessé")


func _le_heros_meurt() -> void:
	print("\n-- Le héros meurt pendant sa marche --")
	await _en_marche()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_increvable = false
	_joueur.personnage.definir_pv(0)
	for i in 900:
		await physics_frame
		if _vagues._ecran != null and _vagues._ecran.est_ouvert():
			_vagues._ecran._fermer()
			break
	for i in 900:
		await physics_frame
		if _joueur.personnage.est_vivant() and not _corps.get_node("RetourAuSpawn").en_cours():
			break
	_increvable = true
	await _secondes(0.5)
	_verifier(not _vagues.en_cours() and _epreuve().is_empty() and _gardiens() == 0 and _du_coin() == 0, "partie neuve : ni vague, ni gardien, ni corps")
