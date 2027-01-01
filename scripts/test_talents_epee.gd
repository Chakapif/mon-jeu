extends "res://scripts/test_talents_arc.gd"
## =============================================================================
## test_talents_epee.gd — Les choix de l'épée, et ceux de la branche commune
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talents_epee.gd
## Mêmes outils que test_talents_arc.gd. Après « -- », le nom d'une ou plusieurs parties.

const CoupEvite := preload("res://scripts/coup_evite.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Projectile := preload("res://scripts/projectile.gd")
const PRES := Vector3(0.0, 0.0, 2.0)


func _lancer() -> void:
	print("=== Les choix de l'épée et de tous ===")
	await _derouler(FICHE_ARBRE, 0, [["puissant", _coup_puissant], ["estoc", _estoc], ["brise_garde", _brise_garde], ["belier", _belier],
		["tourbillon", _les_deux_tourbillons], ["brutal", _les_deux_brutaux], ["geant", _les_deux_geants], ["renvoi", _renvoi],
		["sang", _soif_de_sang], ["inebranlable", _inebranlable], ["soin", _les_deux_soins], ["poignards", _les_deux_poignards],
		["survie", _la_survie]])


func _avec(permis: Array, arme := "epee") -> void:
	await _armer(arme)
	_permettre(permis)


# Prend vraiment [param ids] dans l'arbre : pour ceux qui ne sont que des nombres.
func _prendre(ids: Array) -> void:
	_combat.get_parent().get_node("Regeneration").avancer_temps(30.0)  # au calme : on peut changer
	_donnees.talents.vider()
	for id: String in ids:
		_verifier(_donnees.talents.mettre(id), "%s se prend" % id)


func _coup_puissant() -> void:
	print("-- Coup puissant : fauchage --")
	for avec: bool in [false, true]:
		await _avec(["fauchage"] if avec else [])
		var trois := [_poser(PRES), _poser(Vector3(1.6, 0.0, 1.6)), _poser(Vector3(-1.6, 0.0, 1.6))]
		var dos := _poser(Vector3(0.0, 0.0, -2.0))
		await _viser(trois[0])
		await _tirer("coup_puissant")
		var recus := trois.map(_perdus)
		_verifier(recus[0] > 0 and (recus[1] > recus[0] * 0.3 and recus[2] > recus[0] * 0.3) == avec, "%s : %s" % ["avec" if avec else "sans", recus])
		_verifier(_perdus(dos) == 0, "rien derrière lui")


func _estoc() -> void:
	print("-- Coup puissant : estoc --")
	await _avec([])
	var e := _poser(Vector3(0.0, 0.0, 6.0))
	await _viser(e)
	_verifier(not _combat.lancer("coup_puissant"), "sans, à 6 m : trop loin")
	await _avec([])
	_donnees.personnage.gagner_niveaux(maxi(60 - _donnees.personnage.obtenir_niveau(), 0))
	await _prendre(["coup_puissant", "estoc"])  # l'estoc demande d'abord le coup puissant
	e = _poser(Vector3(0.0, 0.0, 6.0))
	await _viser(e)
	var ici := _joueur.global_position
	await _tirer("coup_puissant")
	_verifier(_perdus(e) > 0 and _a_plat(ici, _joueur.global_position) > 2.0, "il se fend de %.1f m et touche (%d)" % [
		_a_plat(ici, _joueur.global_position), _perdus(e)])
	_donnees.talents.vider()


func _brise_garde() -> void:
	print("-- Coup puissant : brise-garde --")
	await _avec(["brise_garde"])
	var e := _poser(PRES)
	await _viser(e)
	var epee: Node = _des_talents.epee
	_verifier(epee.force("coup_puissant", e, 100) == 100, "un ennemi tranquille : rien")
	await _images(2)
	_verifier(epee.force("auto_attaque", e, 100) == 100, "ni après")
	e._impact_dans = 0.5
	epee.force("coup_puissant", e, 100)
	await process_frame
	e._impact_dans = -1.0
	_verifier(epee.force("auto_attaque", e, 100) == 160 and epee.force("auto_attaque", e, 100) == 100, "pris en plein élan : le coup suivant, et lui seul")


func _belier() -> void:
	print("-- Charge : bélier --")
	await _avec(["belier"])
	var e := _poser(Vector3(0.0, 0.0, 4.0))
	await _viser(e)
	var place := e.global_position
	_verifier(_combat.lancer("charge_chevalier"), "il charge")
	await _secondes(1.0)
	_verifier(_a_plat(place, e.global_position) > 5.0, "il l'emporte sur %.1f m" % _a_plat(place, e.global_position))
	await _avec(["belier"])
	var mur := _boite(SOL + Vector3(0.0, 1.5, 9.0), Vector3(8.0, 3.0, 0.5))
	e = _poser(Vector3(0.0, 0.0, 4.0))
	await _viser(e)
	_combat.lancer("charge_chevalier")
	await _secondes(0.7)
	var controles := ControlesEnnemi.de(e)
	_verifier(controles != null and controles.etourdi() and e.global_position.z < SOL.z + 9.0, "un mur l'écrase, sans le traverser (%d)" % _perdus(e))
	mur.free()


func _les_deux_tourbillons() -> void:
	print("-- Tourbillon : deux façons --")
	for facon: String in ["", "aspirant", "tornade"]:
		await _avec([facon] if facon != "" else [])
		var e := _poser(Vector3(0.0, 0.0, 6.5))
		await _images(4)
		_verifier(_combat.lancer("tourbillon_lames"), "%s : il tourne" % (facon if facon != "" else "sans choix"))
		await _secondes(0.3)
		_verifier(is_equal_approx(_combat.facteur_vitesse(), 1.0 if facon == "tornade" else 0.5), "allure %.1f" % _combat.facteur_vitesse())
		await _secondes(2.2)
		_verifier((_perdus(e) > 0) == (facon == "aspirant"), "celui à 6,5 m : %d" % _perdus(e))


func _les_deux_brutaux() -> void:
	print("-- Coup brutal : deux façons --")
	var recus := {}
	for facon: String in ["", "seisme", "bourreau"]:
		await _avec([facon] if facon != "" else [])
		var e := _poser(PRES)
		var loin := _poser(Vector3(0.0, 0.0, 7.0))
		var a_cote := _poser(Vector3(6.0, 0.0, 5.0))
		await _viser(e)
		ControlesEnnemi.de(e)._sonner(3.0)
		await _tirer("coup_brutal_chevalier", 1.4)
		recus[facon] = _perdus(e)
		_verifier((_perdus(loin) > 0) == (facon == "seisme") and _perdus(a_cote) == 0, "%s : à 7 m %d, à côté %d" % [facon, _perdus(loin), _perdus(a_cote)])
	_verifier(recus["bourreau"] > recus[""] * 1.3 and recus["seisme"] < recus[""] * 1.3, "bourreau sur un étourdi : %s" % recus)


func _les_deux_geants() -> void:
	print("-- Géant : deux façons --")
	for facon: String in ["colosse", "onde_de_choc"]:
		await _avec([facon])
		var e := _poser(PRES)
		var voisin := _poser(PRES + Vector3(2.4, 0.0, 1.0))
		await _viser(e)
		_combat.stats.restaurer_mana(9999)
		_verifier(_combat.lancer("geant_chevalier"), "%s : géant" % facon)
		await _secondes(0.8)
		_combat.stats.restaurer_mana(9999)
		_verifier(_des_talents.ultimes.retient(Catalogue.obtenir_capacite("dash")) == "" and _des_talents.ultimes.retient(Catalogue.obtenir_capacite("charge_chevalier")) == "",
			"il garde le dash et la charge")
		if facon == "colosse":
			_joueur.velocity = Vector3(0.0, 0.0, 5.0)
			_des_talents.epee._ecraser_sous_ses_pas(0.016)
			_verifier(ControlesEnnemi.de(e) != null and ControlesEnnemi.de(e).a_terre() and _perdus(e) == 0, "ses pas renversent, sans blesser")
			_joueur.velocity = Vector3.ZERO
		else:
			await _tirer("coup_puissant")
			_verifier(_perdus(e) > _perdus(voisin) and _perdus(voisin) > 0, "le voisin en prend une part : %d et %d" % [_perdus(e), _perdus(voisin)])
		_des_talents.ultimes.arreter()


func _renvoi() -> void:
	print("-- Règle : renvoi --")
	for avec: bool in [false, true]:
		await _avec(["renvoi"] if avec else [])
		var tireur := _poser(Vector3(0.0, 0.0, 10.0))
		await _images(4)
		_combat.lancer("blocage")
		var fleche := Projectile.new()
		fleche.direction = Vector3(0.0, 0.0, -1.0)
		fleche.vitesse = 25.0
		fleche.portee = 30.0
		fleche.degats = 10
		fleche.masque = Projectile.MASQUE_ENNEMI
		fleche.tireur = tireur.get_rid()
		fleche.position = SOL + Vector3(0.0, 1.2, 8.5)
		_scene.add_child(fleche)
		await _secondes(1.2)
		_verifier((_perdus(tireur) > 0) == avec, "%s : le tireur reçoit %d" % ["avec" if avec else "sans", _perdus(tireur)])


func _soif_de_sang() -> void:
	print("-- Règle : soif de sang --")
	await _avec(["soif_de_sang"])
	var heros: Personnage = _donnees.personnage
	heros.definir_pv(roundi(heros.obtenir_pv_max() * 0.5))
	var gains := []
	for i in 2:
		var e := _poser(PRES)
		await _images(2)
		var avant := heros.obtenir_pv()
		e.personnage.definir_pv(1)
		CoupDonne.porter(e, 100)
		gains.append(heros.obtenir_pv() - avant)
	_verifier(gains[0] == roundi(heros.obtenir_pv_max() * 0.04) and gains[1] == 0, "un peu de vie, pas deux fois de suite : %s" % [gains])
	var boss := Node3D.new()
	boss.set_script(load("res://scripts/test_talents_epee.gd").faux_boss())
	_scene.add_child(boss)
	boss.add_to_group("boss")
	boss.global_position = SOL
	_des_talents.epee._avant_le_sang = 0.0
	var petit := _poser(PRES)
	await _images(2)
	var ici := heros.obtenir_pv()
	petit.personnage.definir_pv(1)
	CoupDonne.porter(petit, 100)
	_verifier(heros.obtenir_pv() - ici == roundi(heros.obtenir_pv_max() * 0.01), "près d'un boss, presque rien : %d" % (heros.obtenir_pv() - ici))
	boss.free()


static func faux_boss() -> GDScript:
	var script := GDScript.new()
	script.source_code = "extends Node3D\nfunc est_vivant() -> bool:\n\treturn true\n"
	script.reload()
	return script


func _inebranlable() -> void:
	print("-- Règle : inébranlable --")
	for avec: bool in [false, true]:
		await _avec(["inebranlable"] if avec else [])
		var e := _poser(PRES)
		await _viser(e)
		_combat.lancer("coup_puissant")
		await _images(3)
		_verifier(_combat.en_action(), "en plein geste")
		_verifier(Bousculade.bousculer(_joueur, Vector3.BACK, 2.0) != avec, "%s : %s" % ["avec" if avec else "sans", "rien ne le pousse" if avec else "poussé"])
		Etourdissement.appliquer(_joueur, 1.0)
		_verifier(Etourdissement.est_etourdi(_joueur) != avec, "%s étourdi" % ("pas" if avec else "et"))
	await _avec(["inebranlable"])
	Etourdissement.appliquer(_joueur, 0.5)
	_verifier(Etourdissement.est_etourdi(_joueur), "hors d'un coup, il s'étourdit comme les autres")
	await _secondes(0.8)


func _les_deux_soins() -> void:
	print("-- Soin : deux façons --")
	var heros: Personnage = _donnees.personnage
	await _avec([])
	heros.gagner_niveaux(maxi(60 - heros.obtenir_niveau(), 0))
	var rendu := {}
	for facon: String in ["", "soin_en_marche", "grand_soin"]:
		await _prendre(["soin"] + ([facon] if facon != "" else []))
		var fiche: Dictionary = _donnees.capacite("soin")
		rendu[facon] = [snappedf(fiche["rend_part"], 0.01), snappedf(fiche["incantation_s"], 0.01), fiche["annulee_en_bougeant"]]
	_verifier(rendu["soin_en_marche"][0] == 0.15 and rendu["soin_en_marche"][2] == false and rendu[""][2] == true, "en marchant : la moitié, sans s'arrêter %s" % rendu)
	_verifier(rendu["grand_soin"][0] == 0.6 and rendu["grand_soin"][1] > rendu[""][1] * 1.5, "grand soin : le double, deux fois plus long")
	_donnees.talents.vider()


func _les_deux_poignards() -> void:
	print("-- Poignards : deux façons --")
	var heros: Personnage = _donnees.personnage
	await _avec([])
	heros.gagner_niveaux(maxi(60 - heros.obtenir_niveau(), 0))
	var recus := {}
	for facon: String in ["", "poignard_fidele", "cinq_poignards"]:
		await _avec([])
		await _prendre(["lancer_poignards"] + ([facon] if facon != "" else []))
		var e := _poser(Vector3(0.0, 0.0, 9.0))
		var entre := _poser(Vector3(-0.9, 0.0, 5.0))
		var a_cote := _poser(Vector3(1.45, 0.0, 9.0))
		entre.global_position.x = _joueur.global_position.x - 0.9
		await _viser(e)
		await _tirer("lancer_poignards", 2.4)
		recus[facon] = [_perdus(e), _perdus(a_cote)]
	_verifier(recus["poignard_fidele"][0] > recus[""][0] * 1.1, "fidèle : il frappe au retour %s" % recus)
	_verifier(recus["cinq_poignards"][1] > 0 and recus[""][1] == 0, "cinq : le voisin en prend un")
	_donnees.talents.vider()


func _la_survie() -> void:
	print("-- Survie : deux façons --")
	await _avec(["elan"])
	CoupEvite.de(_joueur).evite.emit(_joueur, "essai", "dash")
	_verifier(_combat.facteur_vitesse() > 1.3, "une belle esquive : allure %.2f" % _combat.facteur_vitesse())
	await _secondes(3.2)
	_verifier(is_equal_approx(_combat.facteur_vitesse(), 1.0), "puis il reprend son allure")
	await _avec(["garde_vive"])
	_combat.stats.consommer_mana(_combat.stats.mana_courante)
	_combat.stats.restaurer_mana(20)
	_combat.lancer("blocage")
	await _images(3)
	var avant: int = _combat.stats.mana_courante
	_combat.recevoir_degats(50)
	var rendue: int = _combat.stats.mana_courante - avant
	_combat.recevoir_degats(50)
	_verifier(rendue > 0 and _combat.stats.mana_courante - avant <= rendue + 2, "un coup paré rend %d de mana, une fois par seconde" % rendue)
