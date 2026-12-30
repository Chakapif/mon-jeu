extends "res://scripts/test_frappes_talents.gd"
## =============================================================================
## test_talents_arc.gd — L'arbre où chaque point est un choix, et la branche de l'arc
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talents_arc.gd
## Mêmes outils que test_frappes_talents.gd. Après « -- », le nom d'une ou plusieurs
## parties : seulement celles-là.

const SolEnFeu := preload("res://scripts/sol_en_feu.gd")
const FICHE_ARBRE := "res://scripts/bdd/data/fiches_essais/arbre_talents.json"
const LOIN := Vector3(0.0, 0.0, 12.0)


func _lancer() -> void:
	print("=== L'arbre des vrais choix, et l'arc ===")
	await _derouler(FICHE_ARBRE, 0, [["jeu", _nulle_part], ["donnees", _les_donnees], ["points", _les_points], ["choix", _les_choix],
		["cases", _les_cases], ["avant", _une_partie_d_avant], ["arbres", _les_arbres], ["acquis", _les_acquis],
		["perforante", _perforante], ["clouante", _clouante], ["ricochet", _ricochet], ["roulant", _tir_en_roulant],
		["explosive", _les_trois_explosions], ["eventail", _les_deux_eventails], ["guetteur", _guetteur], ["carquois", _carquois],
		["sang_froid", _sang_froid], ["pluie", _les_deux_pluies]])


func _nulle_part() -> void:
	print("-- Carte de jeu : aucun talent --")
	_verifier(_combat.sorts_talents == null and _donnees.talents.points_restants() == 0, "l'arbre y est éteint")


# --- L'arbre --------------------------------------------------------------------------

func _tout_neuf(niveau := 60) -> RefCounted:
	_donnees.reinitialiser()
	_donnees.talents.relire_les_arbres({})
	_donnees.personnage.gagner_niveaux(niveau - 1)
	_combat.get_parent().get_node("Regeneration").avancer_temps(30.0)
	return _donnees.talents


# Ce qu'un talent demande existe : un talent, ou un groupe d'options.
func _se_trouve(voulu: String, tous: Array) -> bool:
	return tous.any(func(o: Dictionary) -> bool: return o["id"] == voulu or o.get("choix", "") == voulu)


func _les_donnees() -> void:
	print("-- Les données --")
	var talents := _tout_neuf()
	var tous: Array = talents.talents()
	for t: Dictionary in tous:
		_verifier(ResourceLoader.exists(t["icone"]) and (not t.has("debloque") or not Catalogue.obtenir_capacite(t["debloque"]).is_empty())
			and talents.demandes(t).all(func(v: String) -> bool: return _se_trouve(v, tous))
			and (t.has("debloque") or t.has("permet") or t.has("effets") or t.has("remplace") or t.has("lu_par")) and not "%" in t["effet"], "%s : un sort ou une règle, jamais un pourcentage" % t["id"])
	var groupes := {}
	for t: Dictionary in tous.filter(func(t: Dictionary) -> bool: return t["branche"] == "elfe"):
		groupes[t.get("choix", t["id"])] = 1 if t.has("choix") else 0
	var sorts := tous.filter(func(t: Dictionary) -> bool: return t["branche"] == "elfe" and t.has("debloque")).size()
	# Dix places, et le tir puissant en plus : tout s'apprend dans l'arbre, il faut choisir.
	_verifier(sorts + groupes.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == 11, "l'arc : onze places pour dix points au plus")


func _les_points() -> void:
	print("-- Vingt points --")
	for cas: Array in [[1, 0], [2, 0], [3, 1], [59, 19], [60, 20]]:
		var talents := _tout_neuf(cas[0])
		_verifier(talents.points_gagnes() == cas[1] and talents.points_restants() == cas[1], "niveau %d : %d points" % cas)
	var talents := _tout_neuf()
	_verifier("5 points" in talents.refus("pluie_fleches"), "le coup ultime demande cinq points : %s" % talents.refus("pluie_fleches"))
	for id: String in ["tir_puissant", "roulade", "souplesse", "fleche_explosive", "brasier"]:
		_verifier(talents.mettre(id), "%s se prend" % id)
	_verifier(talents.refus("pluie_fleches") == "" and talents.mettre("pluie_fleches"), "cinq points : la pluie s'ouvre")
	_verifier(talents.refus_de_reprise("souplesse") != "", "elle garde ses cinq points : %s" % talents.refus_de_reprise("souplesse"))
	_verifier(talents.points_restants() == 14, "il en reste quatorze")
	_tout_prendre(talents, "sicaire")
	_verifier(talents.points_mis("sicaire") == 10 and "au plus" in talents.refus("chasse_ouverte"), "dix au plus dans une branche : %d, « %s »" % [
		talents.points_mis("sicaire"), talents.refus("chasse_ouverte")])


func _les_choix() -> void:
	print("-- Un choix à la fois --")
	var talents := _tout_neuf(9)
	_verifier("d'abord" in talents.refus("souplesse"), "sans la roulade : %s" % talents.refus("souplesse"))
	talents.mettre("tir_puissant")
	talents.mettre("roulade")
	talents.mettre("souplesse")
	_verifier(talents.points_restants() == 0 and talents.refus("tir_en_roulant") == "", "plus de point, mais l'autre option se prend à la place")
	_verifier(talents.mettre("tir_en_roulant") and talents.rang("souplesse") == 0 and talents.permet("tir_en_roulant")
		and not talents.permet("roulade_enchainee") and talents.points_mis() == 3, "Tir en roulant remplace Souplesse")
	_verifier("d'abord" in talents.refus_de_reprise("roulade"), "la roulade tient tant que sa façon est prise")
	_verifier(talents.refus("brasier") != "" and not talents.mettre("fleche_explosive"), "sans point, rien de plus")
	_combat.get_parent().get_node("Regeneration").signaler_combat()
	_verifier(talents.refus_de_reprise("tir_puissant") == talents.EN_COMBAT and not talents.mettre("souplesse") and not talents.vider(),
		"en plein combat : %s" % talents.refus_de_reprise("tir_puissant"))
	_combat.get_parent().get_node("Regeneration").avancer_temps(30.0)
	_verifier(talents.reprendre("tir_puissant") and talents.points_restants() == 1, "au calme, un point se reprend partout")


func _les_cases() -> void:
	print("-- Chaque sort revient dans sa case --")
	var talents := _tout_neuf()
	var sorts: CarnetSorts = _donnees.personnage.sorts
	for id: String in ["roulade", "fleche_explosive"]:
		talents.mettre(id)
	sorts.ranger(["fleche_explosive", "coup_puissant", "roulade", "blocage", "dash", "boule_de_feu"])
	var voulue := sorts.obtenir_barre()
	_verifier(talents.vider() and not sorts.connait("roulade") and sorts.obtenir_barre()[0] == "", "tout rendu : leurs cases sont vides")
	talents.mettre("tir_en_eventail")
	talents.mettre("roulade")
	_verifier(sorts.obtenir_barre()[2] == "roulade", "la roulade revient en 3 : %s" % [sorts.obtenir_barre()])
	talents.reprendre("tir_en_eventail")
	talents.mettre("fleche_explosive")
	_verifier(sorts.obtenir_barre() == voulue, "la flèche explosive revient en 1 : %s" % [sorts.obtenir_barre()])


func _une_partie_d_avant() -> void:
	print("-- Une partie d'avant cet arbre --")
	var talents := _tout_neuf()
	var sorts: CarnetSorts = _donnees.personnage.sorts
	var vieux := ["oeil_d_aigle", "oeil_d_aigle", "roulade", "fleche_explosive", "pluie_fleches"]
	for id: String in ["roulade", "fleche_explosive", "pluie_fleches_elfe"]:
		sorts.apprendre_sort(Sort.depuis_dictionnaire(Catalogue.obtenir_capacite(id)))
	sorts.ranger(["coup_puissant", "pluie_fleches_elfe", "blocage", "dash", "fleche_explosive", "roulade"])
	var sus := sorts.obtenir_sorts_connus().map(func(s: Sort) -> String: return s.id)
	talents.relire_les_arbres({"utilise": 1.0, "arbres": [[], vieux, []]})
	talents.commencer_le_chargement()
	talents.charger_dictionnaire({"rangs": {"oeil_d_aigle": 2.0, "roulade": 1.0, "pluie_fleches": 1.0}, "barres": {"elfe": []}}, sus)
	_verifier(talents.points_mis() == 0 and talents.points_restants() == 20, "ses points sont tous rendus : vingt à placer")
	_verifier(talents.talents_perdus().size() == 3, "trois sorts à reprendre : %s" % [talents.perdus])
	# Ses sorts de départ d'avant sont oubliés aussi : tout s'apprend dans l'arbre.
	_verifier(sorts.obtenir_barre() == ["", "", "", "", "", ""], "plus rien dans la barre : %s" % [sorts.obtenir_barre()])
	var montree := ["", "pluie_fleches_elfe", "", "", "fleche_explosive", "roulade"]
	_verifier(talents.barre_montree() == montree and talents.places_gardees().size() == 3,
		"les sorts à reprendre gardent leur case, grisés : %s" % [talents.barre_montree()])
	_verifier(talents.arbres_a_ecrire()["anciens"]["arbres"][1] == vieux, "ses anciens arbres restent écrits dans la partie")
	# Enregistrée, puis relue, avant d'avoir rien repris.
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify({"arbres": talents.arbres_a_ecrire(), "talents": talents.vers_dictionnaire(),
		"connus": sorts.obtenir_sorts_connus().map(func(s: Sort) -> String: return s.id)}))
	talents.relire_les_arbres(ecrit["arbres"])
	talents.commencer_le_chargement()
	talents.charger_dictionnaire(ecrit["talents"], ecrit["connus"])
	_verifier(talents.barre_montree() == montree, "relue, la barre montre encore leurs cases : %s" % [talents.barre_montree()])
	var case: Dictionary = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees).obtenir_sorts()[4]
	_verifier(case.get("a_reprendre", "") == "fleche_explosive" and "À reprendre : « Flèche explosive »" in case["detail"].call(),
		"sa case, grisée, dit où le reprendre : %s" % [case.get("detail", Callable()).call() if case.has("detail") else case])
	for id: String in ["fleche_explosive", "souffle_explosif", "roulade", "souplesse", "tir_puissant", "perforante", "pluie_fleches"]:
		_verifier(talents.mettre(id), "%s se reprend" % id)
	var barre := sorts.obtenir_barre()
	_verifier(barre[1] == "pluie_fleches_elfe" and barre[4] == "fleche_explosive" and barre[5] == "roulade", "chacun revient dans sa case : %s" % [barre])
	_verifier(talents.arbres_a_ecrire()["anciens"]["arbres"][1] == vieux, "et les anciens arbres sont toujours là")


func _les_arbres() -> void:
	print("-- Trois arbres --")
	var talents := _tout_neuf()
	for id: String in ["roulade", "tir_en_roulant", "guetteur"]:
		talents.mettre(id)
	_verifier(talents.utiliser(1) and talents.points_mis() == 0, "le deuxième est vide")
	talents.mettre("foudre")
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(talents.arbres_a_ecrire()))
	_verifier(talents.utiliser(0) and talents.rang("tir_en_roulant") == 1 and talents.permet("guetteur") and talents.rang("foudre") == 0, "le premier revient entier")
	talents.perdre_les_points()
	_verifier(talents.points_mis() == 3, "après une mort, il se remet")
	talents.relire_les_arbres(ecrit)
	_verifier(talents.utilise == 1 and talents.points_enregistres(0) == 3 and talents.points_enregistres(1) == 1, "relus d'un fichier")


func _les_acquis() -> void:
	print("-- Les anciens bonus viennent avec les niveaux --")
	var talents := _tout_neuf(1)
	_verifier(is_equal_approx(talents.valeur("vitesse", 10.0), 10.0) and is_equal_approx(talents.valeur("vie_max", 1.0), 1.0), "au niveau 1, rien ne change")
	talents = _tout_neuf(10)
	_verifier(is_equal_approx(talents.valeur("vitesse", 10.0), 11.6) and is_equal_approx(talents.valeur("vie_max", 1.0), 1.2), "la vitesse et la vie, entières au niveau 10")
	talents = _tout_neuf(1)
	var debut: float = talents.valeur("tir_puissant.degats", 100.0)
	talents = _tout_neuf()
	_verifier(debut < 102.0 and is_equal_approx(talents.valeur("tir_puissant.degats", 100.0), 140.0), "le tir puissant : +%.0f %% au niveau 1, +40 %% au niveau 60" % (debut - 100.0))
	for cas: Array in [["epee", 1.15], ["arc", 1.15], ["baton", 1.0]]:
		_donnees.inventaire.ajouter(cas[0])
		_donnees.equiper("arme", cas[0])
		_verifier(is_equal_approx(_donnees.base_automatique(), _donnees.base_automatique(false) * cas[1]), "%s : l'attaque, × %.2f au niveau 60" % cas)
		_verifier(is_equal_approx(talents.valeur("boule_de_feu.degats", 100.0), 140.0 if cas[0] == "baton" else 100.0), "le bonus de la boule de feu : avec le bâton seulement")
	_donnees.equiper("arme", "arc")
	var simple: Dictionary = _donnees.capacite("coup_puissant")
	talents.mettre("prodigue")
	var fort: Dictionary = _donnees.capacite("coup_puissant")
	_verifier(fort["cout_mana"] > simple["cout_mana"] and fort["degats"] > simple["degats"], "Prodigue : %d mana et %d, puis %d et %d" % [
		simple["cout_mana"], simple["degats"], fort["cout_mana"], fort["degats"]])
	talents.mettre("econome")
	var doux: Dictionary = _donnees.capacite("coup_puissant")
	_verifier(talents.rang("prodigue") == 0 and doux["cout_mana"] < simple["cout_mana"] and doux["degats"] == simple["degats"], "Économe, à la place : %d mana" % doux["cout_mana"])


# --- Les flèches ------------------------------------------------------------------------

func _viser(e: Node3D) -> void:
	await _images(5)
	_joueur.get_node("Ciblage").choisir(e)
	await _images(2)


func _tirer(id: String, secondes := 1.2) -> void:
	_verifier(_combat.lancer(id), "%s part" % id)
	await _secondes(secondes)


func _perforante() -> void:
	print("-- Tir puissant : perforante --")
	for avec: bool in [false, true]:
		await _armer("arc")
		_permettre(["perforante"] if avec else [])
		var file := [_poser(LOIN), _poser(LOIN + Vector3(0.0, 0.0, 3.0)), _poser(LOIN + Vector3(0.0, 0.0, 6.0))]
		var a_cote := _poser(LOIN + Vector3(5.0, 0.0, 3.0))
		await _viser(file[1])
		await _tirer("coup_puissant")
		var recus := file.map(_perdus)
		_verifier(recus.all(func(n: int) -> bool: return n > 0) if avec else recus[1] > 0 and recus[0] == 0 and recus[2] == 0,
			"%s : la file reçoit %s" % ["avec" if avec else "sans", recus])
		_verifier(_perdus(a_cote) == 0, "pas celui d'à côté")


func _clouante() -> void:
	print("-- Tir puissant : clouante --")
	await _armer("arc")
	_permettre(["clouante"])
	var e := _poser(LOIN)
	e.vitesse = 3.0
	await _viser(e)
	await _tirer("coup_puissant", 0.9)
	var controles := ControlesEnnemi.de(e)
	_verifier(controles != null and controles.ralenti() and e.vitesse < 0.5, "cloué au sol (vitesse %.2f)" % e.vitesse)
	await _secondes(2.4)
	_verifier(not controles.ralenti() and e.vitesse > 0.5, "puis il repart (%.2f)" % e.vitesse)


func _ricochet() -> void:
	print("-- Tir puissant : ricochet --")
	await _armer("arc")
	_permettre(["ricochet"])
	var trois := [_poser(LOIN), _poser(LOIN + Vector3(5.0, 0.0, 0.0)), _poser(LOIN + Vector3(10.0, 0.0, 0.0))]
	var loin := _poser(LOIN + Vector3(-14.0, 0.0, 0.0))
	await _viser(trois[0])
	await _tirer("coup_puissant", 2.0)
	var recus := trois.map(_perdus)
	_verifier(recus[0] > recus[1] and recus[1] > recus[2] and recus[2] > 0 and _perdus(loin) == 0, "de l'un à l'autre, moins fort : %s" % [recus])
	await _armer("arc")
	_permettre([])
	var seul := _poser(LOIN)
	await _viser(seul)
	await _tirer("coup_puissant")
	var une := _perdus(seul)
	await _armer("arc")
	_permettre(["ricochet"])
	seul = _poser(LOIN)
	await _viser(seul)
	await _tirer("coup_puissant")
	_verifier(_perdus(seul) > une, "seul, il la reprend : %d, contre %d" % [_perdus(seul), une])


func _tir_en_roulant() -> void:
	print("-- Roulade : tir en roulant --")
	for avec: bool in [false, true]:
		await _armer("arc")
		_permettre(["tir_en_roulant"] if avec else [])
		var e := _poser(Vector3(0.0, 0.0, 6.0))
		await _viser(e)
		await _tirer("roulade")
		_verifier((_perdus(e) > 0) == avec, "%s : %d" % ["avec" if avec else "sans", _perdus(e)])
	await _armer("epee")
	_permettre(["tir_en_roulant"])
	var pres := _poser(Vector3(0.0, 0.0, 6.0))
	await _viser(pres)
	await _tirer("roulade")
	_verifier(_perdus(pres) == 0, "à l'épée, rien ne part")


func _les_trois_explosions() -> void:
	print("-- Flèche explosive : trois façons --")
	var pris := {}
	for facon: String in ["", "souffle_explosif", "brasier", "grappe"]:
		await _armer("arc")
		_permettre([facon] if facon != "" else [])
		var e := _poser(LOIN)
		var voisin := _poser(LOIN + Vector3(3.0, 0.0, 0.0))
		await _viser(e)
		_verifier(_combat.lancer("fleche_explosive"), "%s : elle part" % (facon if facon != "" else "sans choix"))
		await _attendre_la_fleche()
		_combat.lancer("fleche_explosive")
		await _images(12)
		var a_terre: bool = ControlesEnnemi.de(voisin) != null and ControlesEnnemi.de(voisin).a_terre()
		_verifier(a_terre == (facon == "souffle_explosif"), "%s : %s" % [facon, "à terre" if a_terre else "debout"])
		var feux := _scene.get_children().filter(func(n: Node) -> bool: return n is SolEnFeu)
		_verifier(feux.size() == (1 if facon == "brasier" else 0), "%s : %d sol en feu" % [facon, feux.size()])
		if facon == "brasier":
			var avant := _perdus(e)
			e.global_position = feux[0].global_position
			await _secondes(2.2)
			_verifier(_perdus(e) > avant, "y rester brûle : %d de plus" % (_perdus(e) - avant))
			await _secondes(7.7)
			_verifier(not is_instance_valid(feux[0]), "le feu s'éteint")
		else:
			await _secondes(1.0)
		pris[facon] = _perdus(e) + _perdus(voisin)
	_verifier(pris["grappe"] > pris[""], "la grappe fait plus : %d, contre %d" % [pris["grappe"], pris[""]])


func _les_deux_eventails() -> void:
	print("-- Tir en éventail : deux façons --")
	var de_loin := {}
	for facon: String in ["", "serre"]:
		await _armer("arc")
		_permettre([facon] if facon != "" else [])
		var e := _poser(Vector3(0.0, 0.0, 20.0))
		await _viser(e)
		await _tirer("tir_en_eventail", 1.6)
		de_loin[facon] = _perdus(e)
	_verifier(de_loin["serre"] >= de_loin[""] * 2.0, "serré, à 20 m : %d, contre %d" % [de_loin["serre"], de_loin[""]])
	for facon: String in ["", "bout_portant"]:
		await _armer("arc")
		_permettre([facon] if facon != "" else [])
		var e := _poser(Vector3(0.0, 0.0, 3.0))
		await _viser(e)
		var place := e.global_position
		await _tirer("tir_en_eventail", 1.2)
		var recule := _a_plat(place, e.global_position)
		_verifier((recule > 2.0) == (facon == "bout_portant"), "%s, à 3 m : il recule de %.1f m" % [facon if facon != "" else "sans choix", recule])


func _guetteur() -> void:
	print("-- Guetteur --")
	await _armer("arc")
	_permettre(["guetteur"])
	var e := _poser(LOIN)
	e.etat = e.Etat.REPOS
	e._perdu_de_vue = 0.0
	e.set_physics_process(false)  # sinon il voit le héros avant la flèche
	await _viser(e)
	_verifier(e.n_a_rien_vu(), "il n'a rien vu")
	_combat._recharges.clear()
	await _tirer("coup_puissant")
	var premier := _perdus(e)
	e.etat = e.Etat.POURSUITE
	_combat._recharges.clear()
	await _tirer("coup_puissant")
	var second := _perdus(e) - premier
	_verifier(second > 0 and premier > second * 1.6, "la première : %d, la suivante : %d" % [premier, second])


func _carquois() -> void:
	print("-- Carquois vivant --")
	await _armer("arc")
	_permettre(["carquois_vivant"])
	var e := _poser(Vector3(0.0, 0.0, 6.0))
	await _viser(e)
	var arc: Node = _des_talents.arc
	var tir: Dictionary = _donnees.talents.capacite(Catalogue.capacite_selon_arme("coup_rapide", "arc").merged({"id": "auto_attaque"}, true), "tir_auto")
	var vues := []
	for i in 10:
		var avant := get_nodes_in_group("projectiles_joueur").size()
		arc.compter_une_simple(tir, e)
		vues.append(get_nodes_in_group("projectiles_joueur").size() - avant)
	_verifier(vues == [0, 0, 0, 0, 2, 0, 0, 0, 0, 2], "deux de plus à la cinquième : %s" % [vues])
	await _secondes(1.0)


func _sang_froid() -> void:
	print("-- Sang-froid --")
	await _armer("arc")
	_permettre(["sang_froid"])
	var file := [_poser(LOIN), _poser(LOIN + Vector3(0.0, 0.0, 3.0))]
	var avant: float = _donnees.capacite("coup_puissant")["portee"]
	await _viser(file[0])
	await _secondes(1.3)
	_verifier(is_equal_approx(_donnees.capacite("coup_puissant")["portee"], avant + 15.0), "immobile : %.0f m au lieu de %.0f" % [
		_donnees.capacite("coup_puissant")["portee"], avant])
	await _tirer("coup_puissant")
	_verifier(file.all(func(e: Node3D) -> bool: return _perdus(e) > 0), "et la flèche traverse : %s" % [file.map(_perdus)])
	_joueur.velocity = Vector3(5.0, 0.0, 0.0)
	_des_talents.arc._physics_process(0.016)
	_verifier(is_equal_approx(_donnees.capacite("coup_puissant")["portee"], avant), "dès qu'il bouge, c'est fini")
	_joueur.velocity = Vector3.ZERO
	_permettre([])
	await _images(3)
	_verifier(_donnees.talents.du_moment.is_empty(), "rien ne reste")


func _les_deux_pluies() -> void:
	print("-- Pluie de flèches : deux façons --")
	var recus := {}
	for facon: String in ["", "barrage"]:
		await _armer("arc")
		_permettre([facon] if facon != "" else [])
		var sens: Vector3 = _des_talents.direction_de_coup()
		var e := _poser(sens * 8.0)
		var autre := _poser(sens.rotated(Vector3.UP, 0.35) * 8.0)
		await _viser(e)
		_combat.stats.restaurer_mana(9999)
		_verifier(_combat.lancer("pluie_fleches_elfe"), "%s : elle part" % (facon if facon != "" else "sans choix"))
		await _secondes(1.0)
		_verifier(_combat.facteur_vitesse() == (0.0 if facon == "barrage" else 1.0), "%s : vitesse %.1f" % [facon, _combat.facteur_vitesse()])
		await _secondes(3.0)
		recus[facon] = [_perdus(e), _perdus(autre)]
		_des_talents.ultimes.arreter()
	_verifier(recus[""][1] > 0 and recus["barrage"][1] == 0, "le barrage ne vise que lui : %s" % recus)
	_verifier(recus["barrage"][0] > recus[""][0] * 1.4, "et bien plus fort : %d, contre %d" % [recus["barrage"][0], recus[""][0]])
	_verifier(_combat.facteur_vitesse() == 1.0, "fini : il remarche")
