extends "res://scripts/test_frappes_talents.gd"
## =============================================================================
## test_ultimes_talents.gd — Les sorts de l'arbre : les coups ultimes (#239)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ultimes_talents.gd
## Mêmes outils que test_frappes_talents.gd. Après « -- », le nom d'une ou plusieurs
## parties : seulement celles-là.

const MeteoreDuHeros := preload("res://scripts/meteore_du_heros.gd")
const FICHE_ULTIMES := "res://scripts/bdd/data/fiches_essais/ultimes_talents.json"
const ULTIMES := {"geant": "geant_chevalier", "pluie_fleches": "pluie_fleches_elfe", "pluie_meteores": "pluie_meteores_mage"}
const Explosion := preload("res://scripts/explosion.gd")
const REGLE := "res://scripts/regle_ultimes.gd"
## Arme, coup ultime, distance de la cible, secondes jusqu'à son dernier coup, sorts de base.
const PUISSANCES := [["arc", "pluie_fleches_elfe", 9.0, 9.0, ["coup_puissant"]], ["baton", "pluie_meteores_mage", 12.0, 7.5, ["boule_de_feu", "foudre"]],
	["epee", "geant_chevalier", 2.0, 10.0, ["coup_puissant"]]]
const BRANCHES := {"guerrier": "geant", "elfe": "pluie_fleches", "mage": "pluie_meteores"}
## Ce que chaque ultime a gagné au niveau 60, sans point de plus.
const ACQUIS := {"geant_chevalier": ["duree", 14.0], "pluie_meteores_mage": ["nombre", 10.0]}

var _coups := {}  # ennemi -> sort -> nombre de coups


func _lancer() -> void:
	print("=== Les sorts de l'arbre : les coups ultimes ===")
	root.get_node("Joueur").coup_donne.connect(_compter)
	await _derouler(FICHE_ULTIMES, 4, [["jeu", _nulle_part_ailleurs], ["jeanzantest", _nulle_part_ailleurs],
		["donnees", _les_talents], ["geant", _geant], ["fleches", _pluie_de_fleches], ["pendant", _pendant_les_fleches],
		["meteores", _pluie_de_meteores], ["cercle", _le_cercle], ["mort", _mort_en_plein_ultime], ["puissance", _puissance],
		["groupe", _contre_un_groupe], ["coupee", _la_rafale_coupee], ["quittee", _la_carte_quittee], ["reste", _plus_rien]])


func _compter(cible: Node3D, sort: String, _voulu: int, _pris: int, _evite: String, _critique: bool) -> void:
	var siens: Dictionary = _coups.get_or_add(cible.get_instance_id(), {})
	siens[sort] = siens.get(sort, 0) + 1


func _recus(e: Node3D, sort: String) -> int:
	return _coups.get(e.get_instance_id(), {}).get(sort, 0)


## À [param metres] de lui, là où regarde la caméra, écarté de [param degres].
func _face_a_lui(metres: float, degres := 0.0) -> Vector3:
	return _des_talents.direction_de_coup().rotated(Vector3.UP, deg_to_rad(degres)) * metres


func _ultime() -> String:
	return _des_talents.ultimes.en_cours()


# --- Les autres cartes, et l'arbre ----------------------------------------------------

func _nulle_part_ailleurs() -> void:
	print("-- %s : rien ne change --" % ("Jeanzantest" if Styles.actif() else "Carte de jeu"))
	await _vider()
	_verifier(_combat.sorts_talents == null, "aucun sort de l'arbre")
	var connus := ULTIMES.values().filter(func(id: String) -> bool:
		return _donnees.personnage.sorts.connait(id) or id in _donnees.personnage.sorts.obtenir_barre())
	_verifier(connus.is_empty(), "le héros n'en connaît aucun %s" % [connus])
	_verifier(_donnees.personnage.force_du_moment == 1.0, "ses coups ont leur force d'avant")


func _les_talents() -> void:
	print("-- L'arbre les donne --")
	Catalogue.forcer_systeme("maitre_d_armes", false)
	var talents: RefCounted = _donnees.talents
	_donnees.reinitialiser()
	_donnees.personnage.gagner_niveaux(59)
	for branche: String in BRANCHES:
		_tout_prendre(talents, branche)
		var id: String = ULTIMES[BRANCHES[branche]]
		_verifier(_donnees.personnage.sorts.connait(id), "%s : %s se lance" % [branche, Catalogue.obtenir_capacite(id)["nom"]])
		if ACQUIS.has(id):
			talents.reprendre("astre")  # il n'en laisse qu'un, énorme
			var lu: float = _donnees.capacite(id)[ACQUIS[id][0]]
			_verifier(is_equal_approx(lu, ACQUIS[id][1]), "%s : %s vaut %.0f" % [id, ACQUIS[id][0], lu])
	_donnees.reinitialiser()
	Catalogue.forcer_systeme("maitre_d_armes", true)
	for id: String in ["pluie_fleches_elfe", "pluie_meteores_mage"]:
		var fiche := Catalogue.obtenir_capacite(id)
		_verifier(RegleDegats.dans_la_regle(fiche), "%s : dans la règle des dégâts (%d, attendu %.0f)" % [id, fiche["degats"], RegleDegats.attendu(fiche)])


# --- Géant ------------------------------------------------------------------------------

func _force() -> int:
	return _donnees.personnage.degats_portes(1000, 0)


func _vie_perdue(coup: Callable) -> int:
	var avant: int = _combat.stats.pv_courants
	coup.call()
	return avant - _combat.stats.pv_courants


func _geant() -> void:
	print("-- Géant --")
	await _armer("epee")
	var chevalier: Node3D = _joueur.get_node("Knight")
	var bras: SpringArm3D = _joueur.get_node("CameraPivot").spring_arm
	var recul := bras.spring_length
	var force := _force()
	var recus := _vie_perdue(func() -> void: _combat.recevoir_degats(200, true))
	var part := _vie_perdue(func() -> void: _combat.recevoir_part_de_vie(0.2))
	var mana: int = _combat.stats.mana_courante
	_verifier(_combat.lancer("geant_chevalier") and _ultime() == "geant", "il part")
	_verifier(mana - _combat.stats.mana_courante == _prix("geant_chevalier") and is_equal_approx(_combat.recharge_restante("geant_chevalier"), 90.0),
		"son prix en mana (%d), 90 s d'attente" % _prix("geant_chevalier"))
	_au_journal("géant : 10 s")
	await _secondes(0.6)
	_verifier(chevalier.scale.x > 1.3 and bras.spring_length > recul, "il grandit, la caméra recule (%.2f)" % chevalier.scale.x)
	_verifier(absi(_force() - roundi(force * 2.2)) <= 1, "dégâts × 2,2 (%d au lieu de %d)" % [_force(), force])
	var moins := _vie_perdue(func() -> void: _combat.recevoir_degats(200, true))
	_verifier(absi(moins * 2 - recus) <= 2, "dégâts reçus divisés par 2 (%d au lieu de %d)" % [moins, recus])
	moins = _vie_perdue(func() -> void: _combat.recevoir_part_de_vie(0.2))
	_verifier(absi(moins * 2 - part) <= 2, "une part de vie aussi (%d au lieu de %d)" % [moins, part])
	_verifier(_des_talents.ultimes.retient(Catalogue.obtenir_capacite("dash")) == "" and _des_talents.ultimes.retient(Catalogue.obtenir_capacite("charge_chevalier")) == "",
		"il garde le dash et la charge")
	_verifier(_combat.lancer("blocage"), "il lève encore son bouclier")
	await _secondes(9.6)
	_verifier(_ultime() == "" and _force() == force, "10 s, puis il reprend sa force")
	await _secondes(0.5)
	_verifier(is_equal_approx(chevalier.scale.x, 1.0) and absf(bras.spring_length - recul) < 0.01, "et sa taille")
	_verifier(_combat.lancer("dash"), "le dash repart")
	_verifier(not _combat.lancer("geant_chevalier"), "pas deux fois de suite")
	await _secondes(0.5)


# --- Pluie de flèches ---------------------------------------------------------------------

func _pluie_de_fleches() -> void:
	print("-- Pluie de flèches --")
	await _armer("epee")
	_verifier(not _combat.lancer("pluie_fleches_elfe") and _combat.recharge_restante("pluie_fleches_elfe") == 0.0,
		"à l'épée : refusée, sans rien payer")
	for cas: Array in [["un ennemi seul", [0.0]], ["trois ennemis", [-20.0, 0.0, 20.0]]]:
		await _armer("arc")
		var devant: Array = cas[1].map(func(degres: float) -> Node3D: return _poser(_face_a_lui(9.0, degres)))
		var derriere := _poser(_face_a_lui(9.0, 180.0))
		var loin := _poser(_face_a_lui(26.0))
		await _images(5)
		var mana: int = _combat.stats.mana_courante
		_verifier(_combat.lancer("pluie_fleches_elfe"), "%s : elle part" % cas[0])
		_verifier(mana - _combat.stats.mana_courante == _prix("pluie_fleches_elfe") and is_equal_approx(_combat.recharge_restante("pluie_fleches_elfe"), 90.0),
			"son prix en mana (%d), 90 s d'attente" % _prix("pluie_fleches_elfe"))
		await _secondes(0.5)
		_verifier(_des_talents.ultimes._zone.is_empty() and _des_talents.ultimes._effets_reels() != null, "rien n'est peint au sol : l'éventail se lit aux flèches")
		var flots := _joueur.get_parent().find_children("FlotDeFleches*", "", false, false).filter(func(f: Node) -> bool: return f._fin == INF)
		_verifier(flots.size() == 1 and flots[0]._rang >= 6, "le flot part de son arc (%d flèches en 0,5 s)" % (flots[0]._rang + 1 if not flots.is_empty() else 0))
		_verifier(_une_seule_ligne(flots), "aucune ne vient du ciel : toutes partent de lui, à hauteur d'homme")
		_verifier(_en_rafale(), "son bras tire en boucle")
		await _secondes(3.6)
		var nombres := devant.map(func(e: Node3D) -> int: return _recus(e, "pluie_fleches_elfe"))
		_verifier(nombres.all(func(n: int) -> bool: return n == 10), "dix flèches chacun, pas plus %s" % [nombres])
		_verifier(_perdus(derriere) == 0 and _perdus(loin) == 0, "rien derrière lui, ni à 26 m")
		_verifier(not _en_rafale(), "son geste s'arrête avec elle")
		_verifier(_ultime() == "" and _des_talents.ultimes._zone.is_empty() and _combat.regard_tenu == Vector3.ZERO, "3 s, puis tout s'arrête")
	_au_journal("pluie de flèches : 3 s")


# Chaque flèche dessinée part à moins de deux mètres de lui, entre la hanche et la tête.
func _une_seule_ligne(flots: Array) -> bool:
	if flots.is_empty():
		return false
	for i: int in flots[0]._rang + 1:
		var ecart: Vector3 = flots[0]._departs[i] - _joueur.global_position
		if ecart.y < 0.4 or ecart.y > 2.4 or Vector2(ecart.x, ecart.z).length() > 2.0:
			return false
	return true


func _en_rafale() -> bool:
	var arbre: Node = _joueur.get_node("ArbreAnimation")
	return arbre.active and arbre._fin_geste > 0.0 and String(arbre._geste.animation).ends_with("Rafale_Arc")


func _pendant_les_fleches() -> void:
	print("-- Pendant la pluie de flèches --")
	await _armer("arc")
	var vise := _poser(_face_a_lui(9.0))
	await _images(5)
	_joueur.get_node("Ciblage").choisir(vise)
	_combat.get_node("CoupAutomatique").engagee = true
	_combat.lancer("pluie_fleches_elfe")
	_des_talents.ultimes._restant = 9.0  # de quoi tout essayer pendant qu'elle dure
	await _secondes(1.0)
	var seuls := _recus(vise, "auto_attaque")
	_verifier(not _combat.lancer("tir_en_eventail") and not _combat.lancer("fleche_explosive"), "aucun autre tir")
	_verifier(_combat.lancer("dash"), "il esquive")
	await _secondes(0.6)
	# L'esquive l'a éloigné et la caméra a tourné : l'ennemi n'est plus dans le cône.
	vise.global_position = _joueur.global_position + _face_a_lui(9.0)
	var avant := _recus(vise, "pluie_fleches_elfe")
	_verifier(_combat.lancer("blocage"), "il pare")
	await _secondes(1.0)
	_verifier(_recus(vise, "pluie_fleches_elfe") > avant, "les flèches continuent")
	_verifier(_recus(vise, "auto_attaque") == seuls, "l'arc ne tire pas en plus tout seul")
	for i in 40:  # le bouclier levé arrête aussi l'étourdissement
		if not _combat.bouclier_leve():
			break
		await _secondes(0.1)
	Etourdissement.appliquer(_joueur, 1.0)
	_verifier(Etourdissement.est_etourdi(_joueur) and _ultime() != "", "étourdi en pleine pluie")
	await _secondes(0.5)
	avant = _recus(vise, "pluie_fleches_elfe")
	await _secondes(0.4)
	_verifier(_recus(vise, "pluie_fleches_elfe") == avant, "étourdi, plus aucune flèche")
	await _secondes(0.5)
	_donnees.equiper("arme", "epee")
	await _secondes(1.0)
	_verifier(_ultime() == "", "l'arc rangé, elle s'arrête")


# Le coup le touche comme pendant un autre sort ; sa mort ou un autre monde arrête la rafale net.
func _la_rafale_coupee() -> void:
	print("-- La rafale coupée --")
	await _armer("arc")
	var vise := _poser(_face_a_lui(9.0))
	await _images(5)
	_combat.lancer("pluie_fleches_elfe")
	await _secondes(0.4)
	var vie: int = _combat.stats.pv_courants
	Explosion.blesser(_joueur, 5)
	await _images(2)
	_verifier(_combat.stats.pv_courants < vie, "en pleine rafale, un coup le blesse (%d, puis %d)" % [vie, _combat.stats.pv_courants])
	_verifier(_ultime() == "pluie_fleches", "et elle continue, comme ses autres coups ultimes")
	Etourdissement.appliquer(_joueur, 0.6)
	await _secondes(0.4)
	_verifier(not _en_rafale(), "étourdi, son bras s'arrête")
	await _secondes(0.6)
	_verifier(_en_rafale(), "puis il reprend")

	await _armer("arc")
	vise = _poser(_face_a_lui(9.0))
	await _images(5)
	_combat.lancer("pluie_fleches_elfe")
	await _secondes(0.6)
	var monde := _joueur.get_parent()
	_donnees.personnage.definir_pv(0)
	await _images(3)
	var recus := _recus(vise, "pluie_fleches_elfe")
	var flots := monde.find_children("FlotDeFleches*", "", false, false)
	var rangs := {}  # le flot de l'essai d'avant s'efface encore
	for flot: Node in flots:
		rangs[flot.get_instance_id()] = flot._rang
	_verifier(_ultime() == "" and _combat.regard_tenu == Vector3.ZERO, "mort : la rafale s'arrête")
	await _secondes(0.7)
	if not is_instance_valid(monde):  # la mort a déjà rouvert la carte : rien ne reste
		_scene = null
		return
	flots = monde.find_children("FlotDeFleches*", "", false, false)
	_verifier(_recus(vise, "pluie_fleches_elfe") == recus and flots.all(func(f: Node) -> bool: return rangs.get(f.get_instance_id(), -1) == f._rang), "plus une flèche ne part après sa mort")
	_verifier(not _en_rafale(), "ni son geste")
	await _secondes(3.0)
	_verifier(not is_instance_valid(monde) or monde.find_children("FlotDeFleches*", "", false, false).is_empty(), "et les flèches plantées s'effacent")
	_scene = null  # sa mort peut rouvrir la carte : la partie suivante la reprend à neuf


func _la_carte_quittee() -> void:
	print("-- La carte quittée en pleine rafale --")
	await _armer("arc")
	_combat.lancer("pluie_fleches_elfe")
	await _secondes(0.4)
	_scene.free()  # carte quittée en pleine rafale : aucune erreur de script ne doit suivre
	_scene = null  # la partie suivante rouvre la carte
	await _images(10)
	_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "la carte quittée : plus aucune flèche")


# --- Pluie de météores ------------------------------------------------------------------------

func _meteores() -> Array:
	return get_nodes_in_group("projectiles_joueur").filter(func(n: Node) -> bool: return n is MeteoreDuHeros)


func _pluie_de_meteores() -> void:
	print("-- Pluie de météores --")
	await _armer("baton")
	var dedans := _poser(_face_a_lui(12.0))
	var loin := _poser(_face_a_lui(30.0))
	await _images(5)
	var vie: int = _combat.stats.pv_courants
	var mana: int = _combat.stats.mana_courante
	_verifier(_combat.lancer("pluie_meteores_mage") and _combat.incante(), "elle se prépare")
	await _secondes(1.0)
	var cercle: Array = _des_talents.ultimes._zone
	_verifier(cercle.size() == 1 and _ultime() == "" and is_equal_approx(cercle[0].rayon, 7.0)
		and cercle[0].get_node_or_null("Flammes") != null, "le cercle se voit déjà : des flammes, à sa taille exacte")
	_verifier(_combat.stats.mana_courante >= mana, "rien n'est encore payé")
	await _secondes(0.7)
	_verifier(_ultime() == "pluie_meteores" and _combat.recharge_restante("pluie_meteores_mage") > 89.0 \
		and mana - _combat.stats.mana_courante > _prix("pluie_meteores_mage") * 0.9, "1,5 s, puis elle part : son prix en mana, 90 s d'attente")
	_verifier(_meteores().size() >= 1 and _recus(dedans, "pluie_meteores_mage") == 0, "le premier est annoncé, pas encore tombé")
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "sa marque n'est pas un danger pour le héros")
	var vus := {}
	var sonne := false
	for i in 300:
		await physics_frame
		for m: Node in _meteores():
			vus[m.get_instance_id()] = true
		sonne = sonne or ControlesEnnemi.de(dedans).etourdi()
	_verifier(vus.size() == 6, "six météores (%d)" % vus.size())
	var recus := _recus(dedans, "pluie_meteores_mage")
	_verifier(recus >= 2 and recus <= 3, "celui qui reste au milieu en prend deux ou trois, pas plus (%d)" % recus)
	_verifier(sonne, "et il est étourdi")
	_verifier(_perdus(loin) == 0 and _combat.stats.pv_courants >= vie, "rien à 30 m, et rien pour le héros")
	_au_journal("pluie de météores : 3 s")
	_au_journal("sort pluie_meteores_mage")
	await _secondes(5.0)
	_verifier(_meteores().is_empty(), "les cratères s'effacent")


func _le_cercle() -> void:
	print("-- Le cercle --")
	await _armer("baton")
	var parfaite: Node = _combat.get_node("EsquiveParfaite")
	parfaite.reste = 4.0
	var pluie: Dictionary = _donnees.capacite("pluie_meteores_mage")
	_verifier(parfaite.offrir(pluie) == pluie, "une esquive parfaite ne la rend pas immédiate : le cercle se place d'abord")
	parfaite.reste = 0.0
	var pivot: Node3D = _joueur.get_node("CameraPivot")
	_combat.lancer("pluie_meteores_mage")
	await _secondes(0.3)
	var avant: Vector3 = _des_talents.ultimes._centre
	pivot.rotation.y += 0.5
	await _secondes(0.3)
	var tourne: Vector3 = _des_talents.ultimes._centre
	_verifier(_a_plat(avant, tourne) > 3.0 and absf(_a_plat(tourne, _joueur.global_position) - 12.0) < 0.5,
		"pendant l'incantation, il suit la caméra (%.1f m)" % _a_plat(avant, tourne))
	await _secondes(1.2)
	pivot.rotation.y -= 0.5
	await _secondes(0.3)
	_verifier(_ultime() == "pluie_meteores" and _a_plat(tourne, _des_talents.ultimes._centre) < 0.5, "ensuite, il ne bouge plus")

	await _armer("baton")
	var mana: int = _combat.stats.mana_courante
	_combat.lancer("pluie_meteores_mage")
	await _secondes(0.5)
	Input.action_press("avancer")
	await _secondes(0.2)
	Input.action_release("avancer")
	await _images(3)
	_verifier(not _combat.incante() and _ultime() == "" and _des_talents.ultimes._zone.is_empty() and _combat.stats.mana_courante >= mana,
		"il bouge : tout s'annule, sans rien payer")


# --- Ce qu'ils valent (regle_ultimes.gd) ----------------------------------------------------------

# Douze secondes d'attaques normales, puis le coup ultime, sur la même cible qui ne meurt pas.
# Une pluie : chaque coup, son pourcentage de l'attaque ; le Géant : ses coups multipliés.
func _puissance() -> void:
	print("-- Ce que vaut un coup ultime : son pourcentage de l'attaque --")
	for cas: Array in PUISSANCES:
		await _armer(cas[0])
		var vise := _poser(_face_a_lui(cas[2]))
		await _images(5)
		# Les attaques normales : l'automatique et les sorts de base de l'arme, appris ici sans point.
		for id: String in cas[4]:
			if not _donnees.personnage.sorts.connait(id):
				_donnees.personnage.sorts.apprendre_sort(Sort.depuis_dictionnaire(Catalogue.obtenir_capacite(id)))
		var sorts: Array = cas[4].filter(func(id: String) -> bool: return _donnees.personnage.sorts.connait(id))
		var normal: float = await _en_attaquant(vise, 12.0, sorts) / 12.0
		_combat.get_node("CoupAutomatique").engagee = false
		await _secondes(1.5)
		_combat._recharges.clear()
		_donnees.personnage.restaurer_tout()
		var avant := _perdus(vise)
		_combat.lancer(cas[1])
		var gagne := 0.0
		if cas[1] == "geant_chevalier":
			gagne = await _en_attaquant(vise, 10.0, sorts) - normal * 10.0
		else:
			await _tenir_en_place(vise, cas[3])
			gagne = _perdus(vise) - avant
		var fiche := Catalogue.obtenir_capacite(cas[1])
		print("MESURE %s : attaques normales %.0f par seconde ; coup ultime %.0f en %.1f s, soit %.0f par seconde ; il vaut %.1f s d'attaques normales" % [
			fiche["nom"], normal, gagne, fiche["duree"], gagne / float(fiche["duree"]), gagne / maxf(normal, 1.0)])
		if cas[1] == "geant_chevalier":  # il multiplie ses coups ; les critiques se tirent des deux côtés
			var de_plus := float(fiche["facteur_degats"]) - 1.0
			_verifier(gagne / (normal * 10.0) > de_plus * 0.6 and gagne / (normal * 10.0) < de_plus * 1.5,
				"%s : ses coups valent %.1f fois plus (%.2f)" % [fiche["nom"], de_plus, gagne / (normal * 10.0)])
		else:  # un coup vaut son pourcentage de l'attaque (force_des_sorts.json)
			var capacite: Dictionary = _donnees.capacite(cas[1])
			var un_coup: int = _donnees.degats_du_sort(int(capacite["degats"]), capacite, _combat.bonus_degats)
			var voulu := float(load(REGLE).coups(capacite) * un_coup)
			var haut := 1.6 if cas[1] == "pluie_fleches_elfe" else float(capacite["max_par_ennemi"]) / int(capacite["par_ennemi"]) * 1.6
			_verifier(gagne > voulu * 0.8 and gagne < voulu * haut,
				"%s : %d coups de %d (%.0f %% de l'attaque), %.0f voulu, %.0f reçu" % [fiche["nom"], load(REGLE).coups(capacite), un_coup,
				100.0 * un_coup / _donnees.attaque_automatique(), voulu, gagne])


# Ce que perd [param vise] en tant de secondes, tout lancé dès que c'est prêt.
func _en_attaquant(vise: Node3D, secondes: float, sorts: Array) -> float:
	_joueur.get_node("Ciblage").choisir(vise)
	_combat.get_node("CoupAutomatique").engagee = true
	var avant := _perdus(vise)
	var place := vise.global_position
	for i in roundi(secondes * 60.0):
		if i % 60 == 0:
			_combat.stats.restaurer_mana(1000)
		if not _combat.en_action() and not _combat.incante():
			for id: String in sorts:
				if _combat.recharge_restante(id) <= 0.0 and _combat.lancer(id):
					break
		await physics_frame
		vise.global_position = place
	return float(_perdus(vise) - avant)


# Un coup lourd la pousse : sans cela, elle sortirait de portée en trois coups.
func _tenir_en_place(vise: Node3D, secondes: float) -> void:
	var place := vise.global_position
	for i in roundi(secondes * 60.0):
		await physics_frame
		vise.global_position = place


# La cible choisie prend tout ; les autres, une part, et tous ensemble pas plus que la limite.
func _contre_un_groupe() -> void:
	print("-- Contre un groupe --")
	var regle: GDScript = load(REGLE)
	for degres: Array in [[0.0, 15.0, -15.0], [0.0, 8.0, -8.0, 16.0, -16.0, 24.0, -24.0, 31.0]]:
		await _armer("arc")
		var tous: Array = degres.map(func(d: float) -> Node3D: return _poser(_face_a_lui(9.0, d)))
		await _images(5)
		_joueur.get_node("Ciblage").choisir(tous[1])
		_combat.lancer("pluie_fleches_elfe")
		await _secondes(4.2)
		var part: float = regle.part_d_un_autre(tous.size() - 1)
		var plein := float(_perdus(tous[1]))
		var autres := 0.0
		for e: Node3D in tous:
			autres += 0.0 if e == tous[1] else _perdus(e) / maxf(plein, 1.0)
		_verifier(plein > 0.0 and absf(autres - part * (tous.size() - 1)) < 0.35 * part * (tous.size() - 1),
			"%d ennemis : les autres prennent %.0f %% chacun (%.2f fois la cible en tout, %.2f voulu)" % [tous.size(), part * 100.0, autres, part * (tous.size() - 1)])


# --- La mort, la carte quittée --------------------------------------------------------------------

func _mort_en_plein_ultime() -> void:
	print("-- La mort --")
	for cas: Array in [["epee", "geant_chevalier"], ["arc", "pluie_fleches_elfe"]]:
		await _armer(cas[0])
		_combat.lancer(cas[1])
		await _secondes(0.5)
		_verifier(_ultime() != "", "%s : en cours" % cas[1])
		_des_talents.tout_arreter()
		_verifier(_ultime() == "" and _donnees.personnage.force_du_moment == 1.0 and _combat.regard_tenu == Vector3.ZERO, "tout s'arrête")
		await _secondes(0.5)
		_verifier(is_equal_approx(_joueur.get_node("Knight").scale.x, 1.0), "il a sa taille")


# Le nombre de nœuds, une fois la carte garnie : son décor arrive encore un moment après
# l'ouverture, et compter trop tôt le prendrait pour un effet qui reste.
func _une_fois_garnie() -> int:
	var nombre := -1
	for essai in 15:
		if get_node_count() == nombre:
			break
		nombre = get_node_count()
		var fin := Time.get_ticks_msec() + 2000  # du vrai temps : le décor se prépare dans un fil
		while Time.get_ticks_msec() < fin:
			await physics_frame
	return nombre


func _plus_rien() -> void:
	print("-- Rien ne traîne --")
	await _armer("arc")
	var avant := await _une_fois_garnie()
	_combat.lancer("pluie_fleches_elfe")
	await _secondes(9.0)
	_donnees.inventaire.ajouter("baton")
	_donnees.equiper("arme", "baton")
	await _images(3)
	_combat.lancer("pluie_meteores_mage")
	await _secondes(14.0)
	_combat.lancer("geant_chevalier")
	await _secondes(13.0)
	_donnees.equiper("arme", "arc")  # la pierre du bâton luit : elle part avec lui (pierre_du_baton.gd)
	await _images(3)
	_verifier(get_node_count() <= avant, "tous les effets se sont retirés (%d nœuds, puis %d)" % [avant, get_node_count()])
	_combat._recharges.clear()
	_combat.lancer("geant_chevalier")
	await _secondes(0.3)
	_scene.free()  # carte quittée en plein Géant : aucune erreur de script ne doit suivre
	await _images(5)
	_verifier(_donnees.personnage.force_du_moment == 1.0, "la carte quittée en plein Géant : sa force ne le suit pas")


## Ce que coûte ce sort au héros, ici et maintenant (mana_des_sorts.gd).
func _prix(id: String) -> int:
	var joueur := root.get_node("Joueur")
	return joueur.personnage.presser(joueur.capacite(id))["cout_mana"]
