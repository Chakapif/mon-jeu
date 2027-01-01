extends "res://scripts/test_talents_epee.gd"
## =============================================================================
## test_talents_magie.gd — Les choix de la magie et du Sicaire, et la mana rendue
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talents_magie.gd
## Mêmes outils que test_talents_epee.gd. Après « -- », le nom d'une ou plusieurs parties.
## Les quatre sorts du Sicaire eux-mêmes : test_sicaire.gd.


func _lancer() -> void:
	print("=== Les choix de la magie et du Sicaire ===")
	await _derouler(FICHE_ARBRE, 0, [["boule", _les_trois_boules], ["foudre", _les_deux_foudres], ["teleportation", _depart_explosif],
		["bouclier", _les_deux_boucliers], ["meteores", _les_deux_pluies_de_feu], ["mage", _la_regle_du_mage], ["mana", _la_reserve],
		["plaies", _venin_et_sang], ["volte", _les_deux_voltes], ["detourner", _les_deux_gardes], ["mille", _mille_coupures],
		["sicaire", _la_regle_du_sicaire]])


func _plein() -> void:
	_combat.stats.restaurer_mana(9999)


func _les_trois_boules() -> void:
	print("-- Boule de feu : trois façons --")
	await _avec(["terre_brulee"], "baton")
	var e := _poser(LOIN)
	await _viser(e)
	_plein()
	_verifier(_combat.lancer("boule_de_feu"), "elle se prépare")
	await _secondes(3.0)
	var feux := _scene.get_children().filter(func(n: Node) -> bool: return n is SolEnFeu)
	_verifier(_perdus(e) > 0 and feux.size() == 1, "elle éclate et le sol brûle (%d)" % _perdus(e))
	_donnees.personnage.gagner_niveaux(maxi(60 - _donnees.personnage.obtenir_niveau(), 0))
	var vues := {}
	for facon: String in ["", "feu_en_marche", "boule_enorme"]:
		await _prendre(["boule_de_feu", facon] if facon != "" else ["boule_de_feu"])  # la façon demande d'abord le sort
		var fiche: Dictionary = _donnees.capacite("boule_de_feu")
		vues[facon] = [fiche["degats"], snappedf(fiche["incantation_s"], 0.01), snappedf(fiche["rayon_explosion"], 0.1), fiche["annulee_en_bougeant"]]
	_verifier(vues["feu_en_marche"][3] == false and vues["feu_en_marche"][0] < vues[""][0], "en marchant : moins forte %s" % vues)
	_verifier(vues["boule_enorme"][0] > vues[""][0] and vues["boule_enorme"][1] > vues[""][1] and vues["boule_enorme"][2] > vues[""][2], "énorme : plus longue, plus forte, plus large")
	_donnees.talents.vider()


func _les_deux_foudres() -> void:
	print("-- Foudre : deux façons --")
	var recus := {}
	for facon: String in ["", "foudre_en_chaine", "foudre_vengeresse"]:
		await _avec([facon] if facon != "" else [], "baton")
		var file := [_poser(LOIN), _poser(LOIN + Vector3(5.0, 0.0, 0.0)), _poser(LOIN + Vector3(10.0, 0.0, 0.0))]
		var loin := _poser(LOIN + Vector3(-14.0, 0.0, 0.0))
		await _viser(file[0])
		_plein()
		ControlesEnnemi.de(file[0])._sonner(6.0)
		await _tirer("foudre", 3.0)
		recus[facon] = file.map(_perdus)
		_verifier(_perdus(loin) == 0, "%s : rien à 14 m" % facon)
	_verifier(recus["foudre_en_chaine"][1] > recus["foudre_en_chaine"][2] and recus["foudre_en_chaine"][2] > 0 and recus[""][1] == 0, "en chaîne : %s" % recus)
	_verifier(recus["foudre_vengeresse"][0] > recus[""][0] * 1.3, "vengeresse, sur un étourdi")


func _depart_explosif() -> void:
	print("-- Téléportation : départ explosif --")
	for avec: bool in [false, true]:
		await _avec(["depart_explosif"] if avec else [], "baton")
		var e := _poser(Vector3(0.0, 0.0, -2.5))
		await _images(4)
		_plein()
		await _tirer("teleportation_mage", 0.8)
		_verifier((_perdus(e) > 0) == avec, "%s : %d" % ["avec" if avec else "sans", _perdus(e)])


func _les_deux_boucliers() -> void:
	print("-- Bouclier magique : deux façons --")
	await _avec(["eclat"], "baton")
	var e := _poser(Vector3(0.0, 0.0, 3.0))
	await _images(4)
	_plein()
	_combat.lancer("bouclier_mage")
	await _secondes(1.0)
	_verifier(_perdus(e) == 0, "rien tant qu'il tient")
	var place := e.global_position
	await _secondes(2.8)
	_verifier(_perdus(e) > 0 and _a_plat(place, e.global_position) > 1.5, "fini, il éclate et repousse (%d)" % _perdus(e))
	await _avec(["absorbant"], "baton")
	await _secondes(11.0)
	_plein()
	_combat.lancer("bouclier_mage")
	await _images(3)
	_combat.stats.consommer_mana(roundi(_combat.stats.mana_max * 0.5))
	var avant: int = _combat.stats.mana_courante
	_combat.recevoir_degats(50)
	_verifier(_combat.stats.mana_courante > avant, "absorbant : +%d de mana" % (_combat.stats.mana_courante - avant))


func _les_deux_pluies_de_feu() -> void:
	print("-- Pluie de météores : deux façons --")
	await _avec([], "baton")
	_donnees.personnage.gagner_niveaux(maxi(60 - _donnees.personnage.obtenir_niveau(), 0))
	await _prendre(["foudre", "foudre_en_chaine", "teleportation", "pas_de_cote", "bouclier_magique", "pluie_meteores"])
	var simple: Dictionary = _donnees.capacite("pluie_meteores_mage")
	_verifier(_donnees.talents.mettre("astre"), "astre se prend")
	var astre: Dictionary = _donnees.capacite("pluie_meteores_mage")
	_verifier(int(astre["nombre"]) == 1 and int(simple["nombre"]) > 5 and astre["rayon_explosion"] > simple["rayon_explosion"],
		"astre : un seul, énorme (%.0f m autour, contre %.0f)" % [astre["rayon_explosion"], simple["rayon_explosion"]])
	_donnees.talents.vider()
	await _avec(["meteores_suivent"], "baton")
	_plein()
	_verifier(_combat.lancer("pluie_meteores_mage"), "le cercle se prépare")
	await _secondes(1.8)
	var centre: Vector3 = _des_talents.ultimes._centre
	_joueur.global_position += Vector3(6.0, 0.0, 0.0)
	await _secondes(0.8)
	_verifier(_des_talents.ultimes.en_cours() != "" and _a_plat(centre, _des_talents.ultimes._centre) > 4.0, "ciel fidèle : le cercle le suit (%.1f m)" % _a_plat(centre, _des_talents.ultimes._centre))
	_des_talents.ultimes.arreter()


func _la_regle_du_mage() -> void:
	print("-- La règle du mage --")
	await _avec(["dernier_souffle"], "baton")
	var feu := Catalogue.obtenir_capacite("boule_de_feu")
	_plein()
	_verifier(_des_talents.magie.force(feu, 100) == 100, "barre pleine : rien")
	_combat.stats.consommer_mana(roundi(_combat.stats.mana_max * 0.85))
	_verifier(_des_talents.magie.force(feu, 100) == 120 and _des_talents.magie.force(Catalogue.obtenir_capacite("coup_puissant"), 100) == 100,
		"presque vide : ses sorts frappent plus fort, pas ses coups")
	await _avec(["solitude"], "baton")
	var mana := func() -> int:
		_combat.stats.consommer_mana(_combat.stats.mana_courante)
		var regeneration: Node = _joueur.get_node("Regeneration")
		regeneration.process_mode = Node.PROCESS_MODE_DISABLED
		await _secondes(3.0)
		regeneration.process_mode = Node.PROCESS_MODE_INHERIT
		return _combat.stats.mana_courante
	var seul: int = await mana.call()
	_poser(Vector3(0.0, 0.0, 5.0))
	await _images(3)
	var entoure: int = await mana.call()
	_verifier(seul > 0 and entoure == 0, "solitude : %d seul, %d avec un ennemi à 5 m" % [seul, entoure])


# Tout ce qui rend de la mana sort de la même réserve : jamais de quoi lancer sans fin.
func _la_reserve() -> void:
	print("-- La mana rendue a une limite --")
	await _avec([], "baton")
	var regle: Node = _combat.get_node("ManaDesSorts")
	regle._reserve = 0.0
	var rendue := 0
	_combat.stats.consommer_mana(_combat.stats.mana_courante)
	for i in 60 * 60:
		regle._physics_process(1.0 / 60.0)
		if i % 10 == 0:
			rendue += _des_talents.rendre_mana("cinquieme", "")
			_combat.stats.consommer_mana(_combat.stats.mana_courante)
	var part: float = float(rendue) / _combat.stats.mana_max
	_verifier(part > 0.15 and part < 0.25, "une minute à en demander sans cesse : %.0f %% de la barre" % (part * 100.0))


# --- Le Sicaire ------------------------------------------------------------------------------

func _venin_et_sang() -> void:
	print("-- Plaies : venin, éclaboussure, sang vif --")
	await _avec(["venin"])
	var sicaire: Node = _des_talents.sicaire
	var e := _poser(PRES)
	await _viser(e)
	await _tirer("piqure", 0.6)
	var juste_apres := _perdus(e)
	await _secondes(2.2)
	_verifier(juste_apres > 0 and _perdus(e) > juste_apres and sicaire.plaies_de(e) > 0, "le venin ronge : %d puis %d" % [juste_apres, _perdus(e)])
	await _avec(["eclaboussure"])
	e = _poser(PRES)
	var voisin := _poser(PRES + Vector3(2.5, 0.0, 0.5))
	await _viser(e)
	sicaire.ouvrir(e, 4)
	await _tirer("rouvrir_plaies", 0.8)
	_verifier(_perdus(voisin) > 0 and _perdus(voisin) < _perdus(e) and sicaire.plaies_de(e) == 0 and sicaire.plaies_de(voisin) == 1, "le voisin est éclaboussé (%d)" % _perdus(voisin))
	await _avec(["sang_vif"])
	e = _poser(PRES)
	await _viser(e)
	sicaire.ouvrir(e, 5)
	var heros: Personnage = _donnees.personnage
	heros.definir_pv(roundi(heros.obtenir_pv_max() * 0.5))
	var vie := heros.obtenir_pv()
	await _tirer("rouvrir_plaies", 0.4)
	_verifier(heros.obtenir_pv() > vie, "sang vif : +%d de vie" % (heros.obtenir_pv() - vie))


func _les_deux_voltes() -> void:
	print("-- Volte : deux façons --")
	for facon: String in ["", "traversee", "ombre"]:
		await _avec([facon] if facon != "" else [])
		var e := _poser(Vector3(0.0, 0.0, 8.0))
		var chemin := _poser(Vector3(0.8, 0.0, 3.5))
		await _viser(e)
		await _tirer("volte", 0.7)
		_verifier((_perdus(chemin) > 0) == (facon == "traversee"), "%s : sur le chemin, %d" % [facon if facon != "" else "sans choix", _perdus(chemin)])
	_verifier(_scene.find_children("*", "CPUParticles3D", true, false).size() >= 1, "l'ombre se voit")


func _les_deux_gardes() -> void:
	print("-- Détourner : deux façons --")
	for facon: String in ["", "riposte", "disparu"]:
		await _avec([facon] if facon != "" else [])
		var e := _poser(PRES)
		e.donnees = e.donnees.merged({"vitesse": 3.0}, true)
		await _viser(e)
		_verifier(_combat.lancer("detourner"), "la garde se lève")
		await _images(2)
		_combat.recevoir_degats(40)
		await _images(3)
		_verifier((_perdus(e) > 0) == (facon == "riposte"), "%s : celui qui frappait reçoit %d" % [facon if facon != "" else "sans choix", _perdus(e)])
		_verifier((e.get_node_or_null("DosTourne") != null) == (facon == "disparu"), "%s perdu de vue" % ("" if facon == "disparu" else "pas"))
		await _secondes(1.0)


func _mille_coupures() -> void:
	print("-- Mille coupures --")
	for facon: String in ["chasse_ouverte", "frenesie"]:
		await _avec([facon])
		var sicaire: Node = _des_talents.sicaire
		var e := _poser(PRES)
		await _viser(e)
		_plein()
		_verifier(_combat.lancer("mille_coupures"), "%s : elles commencent" % facon)
		await _secondes(0.4)
		for i in 7:
			CoupDonne.porter(e, 10)
		_verifier(sicaire.plaies_de(e) == 7 and e.find_children("Plaie*", "MeshInstance3D", true, false).size() == 7, "sept coups, sept entailles sur son corps (%d)" % sicaire.plaies_de(e))
		var reste: float = sicaire._mille
		if facon == "chasse_ouverte":
			var petit := _poser(PRES + Vector3(1.5, 0.0, 0.0))
			await _images(2)
			reste = sicaire._mille
			petit.personnage.definir_pv(1)
			CoupDonne.porter(petit, 100)
			_verifier(sicaire._mille > reste + 1.0, "un ennemi tué les prolonge (%.1f s)" % sicaire._mille)
		else:
			_combat._recharges["dash"] = 3.0
			await _secondes(1.0)
			_verifier(_combat.recharge_restante("dash") < 1.3, "tout revient deux fois plus vite (%.1f)" % _combat.recharge_restante("dash"))
		sicaire._mille = 0.01
		await _images(3)
		_verifier(not sicaire.dechaine(), "puis elles s'arrêtent")


func _la_regle_du_sicaire() -> void:
	print("-- La règle du sicaire --")
	await _avec(["duel"])
	var sicaire: Node = _des_talents.sicaire
	var e := _poser(PRES)
	await _images(3)
	_verifier(sicaire.force({"id": "coup_puissant"}, e, 100) == 115, "duel : un ennemi seul prend plus mal")
	_poser(PRES + Vector3(4.0, 0.0, 0.0))
	await _images(3)
	_verifier(sicaire.force({"id": "coup_puissant"}, e, 100) == 100, "pas s'il est accompagné")
	await _avec(["feinte"])
	e = _poser(PRES)
	e._regarder(Vector3(0.0, 0.0, -1.0))
	await _viser(e)
	_verifier(not sicaire.dans_le_dos(e), "de face : pas dans le dos")
	_combat.lancer("dash")
	await _images(4)
	_verifier(sicaire.dans_le_dos(e), "feinte : après une esquive, comme dans le dos")
	await _avec(["piste"])
	e = _poser(Vector3(0.0, 0.0, 6.0))
	await _images(3)
	_verifier(is_equal_approx(sicaire.allure(), 1.0), "personne de blessé : son allure")
	sicaire.ouvrir(e, 1)
	_verifier(is_equal_approx(_combat.facteur_vitesse(), 1.25), "la piste : il court plus vite près d'un ennemi blessé")
