extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_quatre_coups.gd — Quatre coups de la touche 1 allument les touches 2 et 4
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups.gd
## La règle commune à toutes les armes : compter, allumer, lancer, éteindre, garder les
## attentes, et ce qu'on voit. La base vient de test_six_sorts.gd.

const Calques := preload("res://scripts/calques.gd")
## Sorts du corps à corps sur les touches 2 et 4, avec la cuirasse.
const ALLUMEES := ["coup_brutal", "lancer_hache"]

var _quatre: Node:
	get:
		return _pouvoirs.quatre_coups


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_verifier(Catalogue.a_un_systeme("quatre_coups") and Catalogue.systeme_actif("quatre_coups"), "le système est allumé sur Jeanzantest")
	if not "quatre_coups" in _pouvoirs or _quatre == null:
		_verifier(false, "personne ne compte les coups")
		_conclure()
		return
	await _compter_les_coups()
	await _le_recul_suit_la_couleur()
	await _six_secondes()
	await _un_coup_ou_deux()
	await _les_coups_en_vol()
	await _ce_qui_remet_a_zero()
	await _deux_fois_plus_fort()
	await _les_attentes()
	await _refuse_sans_rien_depenser()
	await _pendant_un_coup_simple()
	await _la_charge_prend_la_place()
	await _ce_qu_on_voit()
	await _la_carte_trois_coups()
	await _avec_un_bouclier()
	await _sans_le_systeme()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Cette arme et cette tenue, personne autour, aucun point, tout est prêt.
func _se_preparer(arme := "epee", tenue := "cuirasse", gauche := "") -> void:
	_s_equiper({"arme": arme, "torse": tenue, "bouclier": gauche, "casque": ""})
	await _preparer()


func _reste(id: String) -> float:
	return _combat.recharge_restante(id)


# Donne [param fois] coups de la touche 1 à ceux qui sont là, remis à leur première place
# avant chacun : un coup les repousse.
func _donner_des_coups(fois := 1, apres_s := 0.7) -> void:
	for i in fois:
		for ennemi in _ennemis:
			if not ennemi.has_meta("place"):
				ennemi.set_meta("place", ennemi.global_position)
			ennemi.global_position = ennemi.get_meta("place")
		_combat._recharges[_barre()[0]] = 0.0
		_combat.lancer_case(0)
		await _temps(apres_s)


func _compter_les_coups() -> void:
	print("\n-- Quatre coups qui touchent allument les touches 2 et 4 --")
	await _se_preparer()
	await _donner_des_coups(2)
	_verifier(_quatre.faits == 0, "un coup dans le vide ne compte pas")
	for i in 10:
		await _poser(Vector3(-1.0 + 0.2 * i, 0.0, 1.6), 900000)
	await _donner_des_coups(3)
	_verifier(_quatre.faits == 3 and _quatre.allumees() == [], "trois coups simples dans dix ennemis : trois points (%d)" % _quatre.faits)
	await _temps(30.0)
	_verifier(_quatre.faits == 3, "trente secondes plus tard, les trois points sont là")
	await _donner_des_coups()
	_verifier(_quatre.allumees() == ALLUMEES and _quatre.faits == 0, "le quatrième allume les touches 2 et 4 %s" % [_quatre.allumees()])
	_quatre.compter(Catalogue.obtenir_capacite("pluie_fleches"), _quatre.serie())
	_quatre.eteindre()
	_quatre.compter(Catalogue.obtenir_capacite("pluie_fleches"), _quatre.serie())
	_verifier(_quatre.faits == 0, "seule la touche 1 compte")
	await _se_preparer("epee", "")
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	await _donner_des_coups(4)
	_verifier(_quatre.allumees() == ["coup_brutal"], "sans tenue : la touche 2 seule %s" % [_quatre.allumees()])


func _le_recul_suit_la_couleur() -> void:
	print("\n-- La touche 1 repousse selon la couleur de l'arme --")
	for arme in ["epee", "hache", "dague"]:
		var reculs := []
		for couleur in ["", ":peu_commun", ":rare", ":epique", ":legendaire"]:
			await _se_preparer(arme + couleur)
			var cible := await _poser(Vector3(0.0, 0.0, 2.0), 900000)
			await _temps(0.2)
			var avant := cible.global_position
			_combat.lancer_case(0)
			await _temps(0.8)
			reculs.append(snappedf(cible.global_position.z - avant.z, 0.01) if _perdu(cible) > 0 else -1.0)
		# Toute poussée va un peu plus loin que son chiffre : treize images au lieu de douze (ennemi.gd).
		_verifier(range(5).all(func(i: int) -> bool: return absf(reculs[i] - [0.0, 0.4, 0.8, 1.1, 1.5][i] * 13.0 / 12.0) < 0.02), "%s, du blanc à l'orange : %s m" % [arme, reculs])
	var autres := func() -> Array: return ["coup_brutal", "charge"].map(func(id: String) -> float: return _pouvoirs.adapter(Catalogue.obtenir_capacite(id))["recul"])
	await _se_preparer("epee")
	_verifier(autres.call() == [3.5, 4.0], "le Coup brutal et la Charge repoussent autant qu'avant, même en blanc %s" % [autres.call()])
	for arme in ["dague_rouillee", ""]:
		await _se_preparer(arme)
		var recul: float = _pouvoirs.adapter(Catalogue.obtenir_capacite("coup_simple"))["recul"]
		_verifier(recul == 0.0, "%s : %.1f m" % [arme if arme != "" else "à mains nues", recul])


func _six_secondes() -> void:
	print("\n-- Six secondes, puis tout s'éteint --")
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	_quatre.allumer()
	_verifier(_quatre.temps() == Vector2(6.0, 6.0) and _quatre.est_allumee("coup_brutal") and not _quatre.est_allumee("charge"), "allumées pour 6 s")
	await _donner_des_coups(2)
	_verifier(_quatre.faits == 0 and _perdu(_ennemis[0]) > 0, "les coups donnés pendant que c'est allumé ne comptent pas")
	await _temps(4.5)
	_verifier(_quatre.allumees() == ALLUMEES, "à 5,9 s, encore allumées")
	await _temps(0.2)
	_verifier(_quatre.allumees() == [], "à 6,1 s, tout est éteint")
	await _donner_des_coups()
	_verifier(_quatre.faits == 1, "et on recommence à compter")


func _tirer(attente := 1.6) -> void:
	_combat._recharges[_barre()[0]] = 0.0
	_combat.lancer_case(0)
	await _temps(attente)


func _un_coup_ou_deux() -> void:
	print("\n-- Ce que vaut un coup, arme par arme --")
	await _se_preparer("arc", "cape_elfe")
	for ecart: float in [5.0, 7.0, 9.0]:
		await _poser(Vector3(0.0, 0.0, ecart), 900000)
	await _temps(0.1)
	await _tirer()
	_verifier(_quatre.faits == 1 and _ennemis.map(_perdu).min() > 0, "à l'arc, une flèche qui en traverse trois : un point (%d)" % _quatre.faits)
	await _se_preparer("arbalete", "cape_elfe")
	await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	await _temps(0.1)
	await _tirer()
	_verifier(_quatre.faits == 2, "à l'arbalète, un tir : deux points (%d)" % _quatre.faits)
	_quatre.faits = 3
	await _tirer()
	_verifier(_quatre.allumees() == ["fleche_explosive", "pique"] and _quatre.faits == 1, "le coup en trop sert pour la fois suivante (%d)" % _quatre.faits)

	await _se_preparer("baton", "robe_magicien")
	await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	_pouvoirs._instantanee_dans = 0.0
	await _temps(0.1)
	await _tirer()
	_verifier(_quatre.faits == 2, "la boule de feu instantanée : deux points (%d)" % _quatre.faits)
	await _tirer(3.0)
	_verifier(_quatre.faits == 3, "la boule préparée : un point (%d)" % _quatre.faits)

	# Contre un mur : personne n'est touché de plein fouet, l'explosion blesse à côté.
	await _se_preparer("baton", "cape_elfe")
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(1.0, 8.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(0.0, 2.0, 7.0)
	var a_cote := await _poser(Vector3(1.9, 0.0, 6.5), 900000)
	_joueur.get_node("Ciblage").choisir(null)
	await _temps(0.1)
	_combat.lancer_case(0)
	var de_plein_fouet := [false]
	for i in 240:
		for tir in get_nodes_in_group("projectiles_joueur"):
			if not tir.touche_ennemi.is_connected(_noter_plein_fouet):
				tir.cible = null
				tir.touche_ennemi.connect(_noter_plein_fouet.bind(de_plein_fouet))
				tir.direction = Vector3(0.0, 0.0, 1.0)
		await physics_frame
	_verifier(_perdu(a_cote) > 0 and not de_plein_fouet[0] and _quatre.faits == 1, "la boule éclate contre un mur, l'explosion blesse : un point (%d, blessé de %d)" % [_quatre.faits, _perdu(a_cote)])
	mur.free()


func _noter_plein_fouet(note: Array) -> void:
	note[0] = true


func _les_coups_en_vol() -> void:
	print("\n-- Les flèches encore en vol --")
	for cas in ["allumé puis éteint en route", "arme changée en route", "allumé en route"]:
		await _se_preparer("arc", "cape_elfe")
		var loin := await _poser(Vector3(0.0, 0.0, 30.0), 900000)
		_joueur.get_node("Ciblage").choisir(loin)
		await _temps(0.1)
		await _tirer(0.4)
		var en_vol: bool = not get_nodes_in_group("projectiles_joueur").is_empty() and _perdu(loin) == 0
		match cas:
			"allumé puis éteint en route":
				_quatre.allumer()
				_quatre.eteindre()
			"allumé en route":
				_quatre.allumer()
			_:
				_s_equiper({"arme": "epee"})
		await _temps(1.5)
		_verifier(en_vol and _perdu(loin) > 0 and _quatre.faits == 0, "%s : elle touche, sans compter (%d, %d)" % [cas, _perdu(loin), _quatre.faits])


func _ce_qui_remet_a_zero() -> void:
	print("\n-- Mourir, changer d'arme ou de tenue : zéro --")
	for cas in [["arme", "hache"], ["arme", "epee:rare"], ["torse", "cape_elfe"], ["torse", "cuirasse:rare"]]:
		await _se_preparer()
		_quatre.faits = 2
		_s_equiper({cas[0]: cas[1]})
		_verifier(_quatre.faits == 0, "après %s : zéro" % cas[1])
		_quatre.allumer()
		_s_equiper({"arme": "epee", "torse": "cuirasse"})
		_verifier(_quatre.allumees() == [], "%s ôté pendant que c'est allumé : éteint" % cas[1])
	for cas in [["casque", "casque"], ["bouclier", "ecu"], ["bouclier", "anneau_elfique"]]:
		await _se_preparer()
		_quatre.faits = 2
		_s_equiper({cas[0]: cas[1]})
		_verifier(_quatre.faits == 2, "après %s : gardés" % cas[1])
	await _se_preparer()
	_quatre.faits = 2
	_combat.tuer(true, "essai")
	_verifier(_quatre.faits == 0, "après une mort : zéro")
	await _revenir()


# --- Lancer une touche allumée --------------------------------------------------------

# Lance [param id] sur un ennemi posé devant : ce qu'il y perd, et les secondes où il reste sonné.
func _mesurer(id: String, allumee: bool, ecart := 2.2, attente := 0.8) -> Dictionary:
	await _preparer()
	var cible := await _poser(Vector3(0.0, 0.0, ecart), 900000)
	_joueur.get_node("Ciblage").choisir(cible)
	await _temps(0.1)
	if allumee:
		_quatre.allumer()
	var parti: bool = _combat.lancer(id)
	var sonne := 0.0
	for i in roundi(attente * 60.0):
		await physics_frame
		if cible.etat == cible.Etat.TOUCHE:
			sonne = maxf(sonne, cible._reaction)
	return {"parti": parti, "perdu": _perdu(cible), "sonne": sonne}


func _deux_fois_plus_fort() -> void:
	print("\n-- Allumée : deux fois plus de dégâts, étourdi deux fois moins longtemps --")
	for cas: Array in [["epee", "cuirasse", "coup_brutal", 2.2, 0.8], ["epee", "cuirasse", "lancer_hache", 5.0, 2.5], ["arc", "cape_elfe", "fleche_explosive", 8.0, 4.5],
			["baton", "robe_magicien", "baiser_dragon", 5.0, 0.4]]:
		await _se_preparer(cas[0], cas[1])
		var eteinte := await _mesurer(cas[2], false, cas[3], cas[4])
		var allumee := await _mesurer(cas[2], true, cas[3], cas[4])
		_verifier(eteinte["perdu"] > 0 and absi(allumee["perdu"] - 2 * eteinte["perdu"]) <= 2, "%s : %d, puis %d allumée" % [cas[2], eteinte["perdu"], allumee["perdu"]])
		if cas[2] in ["coup_brutal", "baiser_dragon"]:
			var voulu := float(Catalogue.obtenir_capacite(cas[2])["etourdit_s"])
			_verifier(absf(eteinte["sonne"] - voulu) < 0.05 and absf(allumee["sonne"] - voulu / 2.0) < 0.05, "%s : sonné %.2f s, puis %.2f s" % [cas[2], eteinte["sonne"], allumee["sonne"]])
	await _se_preparer()
	var normal := await _mesurer("coup_brutal", false)
	await _preparer()
	var cible := await _poser(Vector3(0.0, 0.0, 2.2), 900000)
	_pouvoirs.remplir_la_jauge()
	_combat.lancer("geant")
	await _temps(1.5)
	cible.global_position = _joueur.global_position + Vector3(0.0, 0.0, 2.2)
	var avant := _perdu(cible)
	_quatre.allumer()
	_combat.lancer("coup_brutal")
	await _temps(0.8)
	_verifier(int(normal["perdu"]) > 0 and absi(_perdu(cible) - avant - 6 * int(normal["perdu"])) <= 3, "en Géant et allumé : six fois (%d contre %d)" % [_perdu(cible) - avant, normal["perdu"]])


func _les_attentes() -> void:
	print("\n-- Prêtes tout de suite, puis chacune son attente --")
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 2.2), 900000)
	_combat.lancer("coup_brutal")
	_verifier(is_equal_approx(_reste("coup_brutal"), 6.0), "éteint, le coup brutal revient toutes les 6 s à l'épée (%.1f)" % _reste("coup_brutal"))
	await _temps(1.0)
	_combat._recharges["coup_brutal"] = 4.0
	_combat._recharges["lancer_hache"] = 3.0
	_quatre.allumer()
	_verifier(_reste("coup_brutal") == 0.0 and _reste("lancer_hache") == 0.0, "allumées, elles n'attendent plus")
	await _temps(1.0)
	_verifier(_combat.lancer("coup_brutal"), "allumé, il part alors qu'il attendait encore 4 s")
	_verifier(is_equal_approx(_reste("coup_brutal"), 6.0) and is_equal_approx(_reste("lancer_hache"), 3.0),
		"lancé : il repart pour 6 s, l'autre reprend ses 3 s (%.2f et %.2f)" % [_reste("coup_brutal"), _reste("lancer_hache")])
	_verifier(_quatre.allumees() == [], "lancer l'une éteint l'autre")
	await _temps(1.0)

	_combat._recharges["coup_brutal"] = 4.0
	_combat._recharges["lancer_hache"] = 0.0
	_quatre.allumer(0.5)
	await _temps(0.55)
	_verifier(_quatre.allumees() == [] and absf(_reste("coup_brutal") - 4.0) < 0.1 and _reste("lancer_hache") == 0.0,
		"éteintes sans servir : chacune reprend l'attente qu'il lui restait (%.2f)" % _reste("coup_brutal"))
	_quatre.allumer(0.5)
	_combat.geler("coup_brutal", 9.0)
	_verifier(not _combat.lancer("coup_brutal") and _quatre.est_allumee("coup_brutal"), "scellé par un boss, il ne part pas, même allumé")
	await _temps(0.55)
	_verifier(_reste("coup_brutal") > 8.0, "et le sceau reste après (%.1f s)" % _reste("coup_brutal"))

	# Un sort long à préparer (le Rocher de feu) peut partir éteint pendant que tout s'allume.
	await _preparer()
	var eteint: Dictionary = _pouvoirs.adapter(Catalogue.obtenir_capacite("coup_brutal"))
	_quatre.allumer()
	_combat._partir(eteint, "coup_brutal")
	_verifier(_quatre.allumees() == ALLUMEES and _reste("coup_brutal") == 0.0, "parti éteint pendant que tout s'allumait : rien n'est dépensé")
	_quatre.eteindre()
	_verifier(is_equal_approx(_reste("coup_brutal"), 6.0), "et son attente vient après (%.1f s)" % _reste("coup_brutal"))
	await _temps(1.0)


func _refuse_sans_rien_depenser() -> void:
	print("\n-- Refusée, elle reste allumée --")
	await _se_preparer()
	_quatre.allumer()
	_donnees.personnage.modifier_mana(-100000)
	_verifier(not _combat.lancer("lancer_hache") and _quatre.est_allumee("lancer_hache"), "sans mana : refusée, encore allumée")
	await _preparer()
	_quatre.allumer()
	Etourdissement.appliquer(_joueur, 0.5)
	_verifier(not _combat.lancer("coup_brutal") and _quatre.est_allumee("coup_brutal"), "étourdi : refusée, encore allumée")
	await _temps(1.5)


# Touches 1 puis 2 : ce qui est parti, et si c'était allumé.
func _pendant_un_coup_simple() -> void:
	print("\n-- Appuyer pendant que la touche 1 finit --")
	var partis := []
	var noter := func(capacite: Dictionary) -> void: partis.append([capacite["id"], capacite.has("fois")])
	_combat.capacite_lancee.connect(noter)
	for cas: Array in [["en plein coup simple", 6.0], ["à la dernière image des 6 s", 0.04]]:
		await _se_preparer()
		var cible := await _poser(Vector3(0.0, 0.0, 2.0), 900000)
		partis.clear()
		_combat.lancer_case(0)
		await _temps(0.05)
		_quatre.allumer(cas[1])
		var pris: bool = _combat.lancer_case(1)
		await _temps(1.2)
		var simple := Catalogue.obtenir_capacite("coup_simple")
		var brutal := Catalogue.obtenir_capacite("coup_brutal")
		var voulu: int = _pouvoirs.degats(int(simple["degats"]), simple) + 2 * _pouvoirs.degats(int(brutal["degats"]), brutal)
		_verifier(pris and partis == [["coup_simple", false], ["coup_brutal", true]] and absi(_perdu(cible) - voulu) <= 2,
			"%s : le coup simple porte, puis il part, allumé %s (%d)" % [cas[0], partis, _perdu(cible)])
	await _se_preparer("baton", "robe_magicien")
	await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	_pouvoirs._instantanee_dans = 5.0
	partis.clear()
	_combat.lancer_case(0)
	await _temps(0.3)
	var prepare: bool = _combat.incante()
	_quatre.allumer()
	_combat.lancer_case(1)
	_verifier(prepare and partis == [["baiser_dragon", true]] and not _combat.incante(), "pendant la boule de feu : il coupe la préparation et part %s" % [partis])
	_combat.capacite_lancee.disconnect(noter)
	await _temps(1.0)


# Touches 1, 2 puis 3 : la Charge coupe le coup simple, et le Coup brutal qui attendait sa fin.
func _la_charge_prend_la_place() -> void:
	print("\n-- Touches 1, 2, puis 3 avant que le coup porte --")
	var partis := []
	var noter := func(capacite: Dictionary) -> void: partis.append(capacite["id"])
	_combat.capacite_lancee.connect(noter)
	for arme in ["dague", "epee", "hache"]:
		await _se_preparer(arme)
		_quatre.allumer()
		partis.clear()
		for case in [0, 1, 2]:
			_combat.lancer_case(case)
			await _temps(0.05)
		await _temps(2.0)
		var reste: float = _quatre.temps().x
		await _temps(4.2)
		var eteintes: bool = _quatre.allumees() == []
		_combat.lancer_case(0)
		await _temps(1.0)
		_verifier(absf(reste - 3.9) < 0.1 and eteintes, "%s : les 6 s continuent (%.2f s encore), puis tout s'éteint" % [arme, reste])
		_verifier(partis == ["coup_simple", "charge", "coup_simple"], "%s : rien ne part sans avoir été demandé %s" % [arme, partis])
	_combat.capacite_lancee.disconnect(noter)


# --- Ce qu'on voit --------------------------------------------------------------------

func _images(nombre := 3) -> void:
	for i in nombre:
		await process_frame


func _ce_qu_on_voit() -> void:
	print("\n-- Quatre points et un cercle --")
	var cases: Array = current_scene.get_node("Hud").emplacements_sorts
	var points: Label = current_scene.get_node("Hud/Racine/JaugeUltime")._points
	var brillent := func() -> Array: return range(cases.size()).filter(func(i: int) -> bool: return "quatre_coups" in cases[i]._motifs and cases[i].get_node("Lisere").visible)
	var cercles := func() -> Array: return [1, 3].map(func(i: int) -> float: return cases[i].cercle.part if cases[i].cercle != null and cases[i].cercle.is_visible_in_tree() else 0.0)
	for cas in [["epee", "cuirasse"], ["arc", "cape_elfe"], ["baton", "robe_magicien"], ["epee", ""]]:
		await _se_preparer(cas[0], cas[1])
		var vus := []
		for faits in [0, 3]:
			_quatre.faits = faits
			await _images()
			vus.append(points.text)
		var avant: Array = brillent.call()
		_quatre.allumer()
		await _images()
		vus.append(points.text)
		_verifier(points.is_visible_in_tree() and vus == ["○○○○", "●●●○", "●●●●"] and points.modulate != Color.WHITE and avant == [] and brillent.call() == ([1, 3] if cas[1] != "" else [1]),
			"%s : %s, et les touches %s brillent" % [cas, vus, brillent.call().map(func(i: int) -> int: return i + 1)])

	await _se_preparer()
	_quatre.allumer()
	await _temps(3.0)
	await _images()
	var moitie: Array = cercles.call()
	_combat.lancer_case(1)
	await _images()
	_verifier(moitie.all(func(part: float) -> bool: return absf(part - 0.5) < 0.03) and cercles.call() == [0.0, 0.0] and brillent.call() == [],
		"le cercle est à moitié vide à 3 s %s, et parti avec le sort %s" % [moitie, cercles.call()])
	await _temps(1.0)
	_quatre.allumer(0.3)
	await _temps(0.1)
	_s_equiper({"arme": "arc"})
	await _images()
	_verifier(cercles.call() == [0.0, 0.0] and brillent.call() == [], "arme changée : plus de cercle non plus")

	await _se_preparer()
	var brutal: PackedStringArray = cases[1]._get_tooltip(Vector2.ZERO).split("\n")
	_verifier("Recharge : 6 s" in brutal and brutal[-1] == "Allumée (4 coups de la touche 1 qui touchent) : frappe tout autour de toi, à 5,5 m, deux fois plus fort.", "au survol : %s" % [brutal])
	_verifier(not "Allumée" in cases[2]._get_tooltip(Vector2.ZERO), "rien de tel sur la touche 3")


# --- La carte « Trois coups » ---------------------------------------------------------

func _la_carte_trois_coups() -> void:
	print("\n-- La carte : trois coups au lieu de quatre --")
	var cartes: Ameliorations = _donnees.ameliorations
	var proposee := func() -> bool: return cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "trois_coups")
	await _se_preparer()
	var avant: bool = proposee.call()
	Catalogue.forcer_systeme("quatre_coups", false)
	var sans: bool = proposee.call()
	Catalogue.forcer_systeme("quatre_coups", true)
	_verifier(avant and not sans, "proposée à tous, jamais sur une carte sans les quatre coups")
	_quatre.faits = 3
	_verifier(cartes.donner("trois_coups") and not proposee.call() and _quatre.requis() == 3, "prise une fois, elle ne sort plus, et il faut trois coups")
	await _images()
	var points: Label = current_scene.get_node("Hud/Racine/JaugeUltime")._points
	_verifier(_quatre.allumees() == [] and points.text == "●●●", "prise avec trois points : rien ne s'allume tout seul (%s)" % points.text)
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	await _donner_des_coups()
	_verifier(_quatre.allumees() == ALLUMEES and _quatre.faits <= 1, "le coup suivant allume (%d)" % _quatre.faits)
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	await _donner_des_coups(3)
	_verifier(_quatre.allumees() == ALLUMEES and _quatre.faits == 0, "à l'épée, le troisième coup allume")
	await _se_preparer("arbalete", "cape_elfe")
	await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	await _temps(0.1)
	await _tirer()
	await _tirer()
	_verifier(_quatre.allumees() == ["fleche_explosive", "pique"] and _quatre.faits == 1, "à l'arbalète, deux tirs allument, et un point reste d'avance (%d)" % _quatre.faits)
	cartes.reinitialiser()


# --- Le bouclier ----------------------------------------------------------------------

func _avec_un_bouclier() -> void:
	print("\n-- Avec un bouclier, l'autre touche peut rester allumée --")
	var fautes := []
	for cas: Array in [["ecu", 0.24, true], ["ecu", 0.26, false], ["ecu:legendaire", 0.39, true], ["ecu:legendaire", 0.41, false],
			["bouclier_rond", 0.24, true], ["bouclier_rond", 0.26, false], ["bouclier_rond:legendaire", 0.39, true], ["", 0.0, false], ["anneau_elfique", 0.0, false]]:
		await _se_preparer("epee", "cuirasse", cas[0])
		_quatre.hasard = func() -> float: return cas[1]
		_combat._recharges["lancer_hache"] = 3.0
		_quatre.allumer()
		await _temps(2.0)
		_combat.lancer("coup_brutal")
		var reste: Array = _quatre.allumees()
		if reste != (["lancer_hache"] if cas[2] else []) or cas[2] and absf(_quatre.temps().x - 4.0) > 0.1 or _reste("coup_brutal") < 1.0 or (_reste("lancer_hache") == 0.0) != cas[2]:
			fautes.append([cas, reste, _quatre.temps(), _reste("coup_brutal"), _reste("lancer_hache")])
	_verifier(fautes.is_empty(), "blanc 25 %%, orange 40 %%, écu comme rond, et le temps continue %s" % [fautes])
	await _se_preparer("epee", "cuirasse", "ecu")
	_quatre.hasard = func() -> float: return 0.0
	_quatre.allumer()
	_combat.lancer("coup_brutal")
	await _temps(1.0)
	_combat.lancer("lancer_hache")
	_verifier(_quatre.allumees() == [] and _reste("coup_brutal") > 0.0, "l'autre lancée à son tour ne rallume pas la première")
	await _temps(2.0)
	_quatre.hasard = randf
	_s_equiper({"bouclier": ""})


# --- Le système éteint ----------------------------------------------------------------

# Une carte qui prend les fiches de Jeanzantest sans l'allumer (les mines) garde les siennes.
func _sans_le_systeme() -> void:
	print("\n-- Système éteint : tout est comme avant --")
	Catalogue.forcer_systeme("quatre_coups", false)
	OS.remove_logger(_oreille)
	await _ouvrir()
	await _au_niveau(10)
	await _se_preparer("epee", "cuirasse", "ecu")
	var hud: Node = current_scene.get_node("Hud")
	var points: Label = hud.get_node("Racine/JaugeUltime")._points
	_combat._charges = 3
	await _images()
	_verifier(_pouvoirs.quatre_coups == null and points.is_visible_in_tree() and points.text == "Coup brutal  ●●●○", "personne ne compte pour les touches 2 et 4, et les points du coup brutal sont là : « %s »" % points.text)
	_combat._charges = 0
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	var refuse: bool = not _combat.lancer("coup_brutal")
	await _donner_des_coups(4)
	_verifier(refuse and _combat.lancer("coup_brutal") and is_equal_approx(_reste("coup_brutal"), 1.0), "le coup brutal se charge en quatre coups simples, puis 1 s (%.1f s)" % _reste("coup_brutal"))
	var bulle: String = hud.emplacements_sorts[1]._get_tooltip(Vector2.ZERO)
	_verifier(is_equal_approx(Styles.armure_de("ecu"), 0.09) and "Prêt après 4 coups simples qui touchent" in bulle and not "Allumée" in bulle and not "allumée" in Styles.precision(Catalogue.obtenir_objet("ecu"))
			and not "allumée" in Ameliorations.texte_effet(Catalogue.obtenir_amelioration("soif_de_sang")),
		"l'écu arrête 9 %% des coups, et les textes ne parlent de rien d'allumé « %s »" % bulle)
	_verifier(_pouvoirs.adapter(Catalogue.obtenir_capacite("coup_simple"))["recul"] == 1.5, "et une épée blanche repousse de 1,5 m, comme avant")
	await _temps(1.0)
