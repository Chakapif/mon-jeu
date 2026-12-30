extends "res://scripts/test_sorts_talents.gd"
## =============================================================================
## test_frappes_talents.gd — Les sorts de l'arbre : frapper au bon moment (#239)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_frappes_talents.gd
## Mêmes outils que test_sorts_talents.gd. Après « -- », le nom d'une ou plusieurs
## parties : seulement celles-là.

const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const FlecheExplosive := preload("res://scripts/fleche_explosive.gd")
const FICHE_FRAPPES := "res://scripts/bdd/data/fiches_essais/frappes_talents.json"
const FRAPPES := {"tourbillon": "tourbillon_lames", "coup_brutal": "coup_brutal_chevalier",
	"tir_en_eventail": "tir_en_eventail", "fleche_explosive": "fleche_explosive"}


func _lancer() -> void:
	print("=== Les sorts de l'arbre : frapper au bon moment ===")
	await _derouler(FICHE_FRAPPES, 5, [["jeu", _pas_ailleurs], ["jeanzantest", _pas_ailleurs], ["donnees", _l_arbre_les_donne],
		["armes", _la_bonne_arme], ["fleche", _fleche_explosive], ["appui", _second_appui], ["chute", _fleche_sans_cible],
		["eventail", _eventail], ["brutal", _coup_brutal], ["gestes", _les_gestes], ["tourbillon", _tourbillon], ["pendant", _pendant_le_tourbillon],
		["reste", _rien_ne_traine]])


# --- Outils ---------------------------------------------------------------------------

func _armer(arme: String) -> void:
	await _nouveau()
	if _donnees.personnage.equipement.obtenir("arme") != arme:
		_donnees.inventaire.ajouter(arme)
		_donnees.equiper("arme", arme)
	_joueur.get_node("Ciblage").choisir(null)
	await _images(3)


func _perdus(e: Node3D) -> int:
	return 1000000 - e.personnage.obtenir_pv()


## Les flèches à mèche encore là.
func _fleches() -> Array:
	return get_nodes_in_group("projectiles_joueur").filter(func(n: Node) -> bool:
		return n is FlecheExplosive and not n.is_queued_for_deletion())


func _attendre_la_fleche() -> Node3D:
	for i in 120:
		await physics_frame
		var plantees := _fleches().filter(func(f: Node) -> bool: return f.est_plantee())
		if not plantees.is_empty():
			return plantees[0]
	return null


# --- Les autres cartes, et l'arbre ----------------------------------------------------

func _pas_ailleurs() -> void:
	print("-- %s : rien ne change --" % ("Jeanzantest" if Styles.actif() else "Carte de jeu"))
	await _vider()
	_verifier(_combat.sorts_talents == null, "aucun sort de l'arbre")
	var connus := FRAPPES.values().filter(func(id: String) -> bool:
		return _donnees.personnage.sorts.connait(id) or id in _donnees.personnage.sorts.obtenir_barre())
	_verifier(connus.is_empty(), "le héros n'en connaît aucun %s" % [connus])


func _l_arbre_les_donne() -> void:
	print("-- L'arbre les donne --")
	Catalogue.forcer_systeme("maitre_d_armes", false)
	var talents: RefCounted = _donnees.talents
	_donnees.reinitialiser()
	_donnees.personnage.gagner_niveaux(59)
	for branche: String in ["guerrier", "elfe"]:
		talents.vider()
		_donnees.inventaire.ajouter(TENUES[branche])
		_donnees.equiper("torse", TENUES[branche])
		for tour in 30:
			for t: Dictionary in talents.talents("tous") + talents.talents(branche):
				talents.mettre(t["id"])
		for id: String in FRAPPES:
			if talents.talent(id)["branche"] == branche:
				_verifier(_donnees.personnage.sorts.connait(FRAPPES[id]), "%s : %s se lance" % [branche, talents.talent(id)["nom"]])
	var rang: int = talents.rang("large_eventail")
	_verifier(rang == 4 and int(_donnees.capacite("tir_en_eventail")["degats"]) == 168,
		"Large éventail au rang 4 : 120 devient 168 (%s)" % _donnees.capacite("tir_en_eventail")["degats"])
	_donnees.reinitialiser()
	Catalogue.forcer_systeme("maitre_d_armes", true)
	for id: String in FRAPPES.values():
		var fiche := Catalogue.obtenir_capacite(id)
		_verifier(RegleDegats.dans_la_regle(fiche), "%s : dans la règle des dégâts (%d, attendu %.0f)" % [id, fiche["degats"], RegleDegats.attendu(fiche)])


func _la_bonne_arme() -> void:
	print("-- La bonne arme --")
	for cas: Array in [["epee", "fleche_explosive"], ["epee", "tir_en_eventail"], ["arc", "coup_brutal_chevalier"], ["arc", "tourbillon_lames"]]:
		await _armer(cas[0])
		var e := _poser(Vector3(0.0, 0.0, 2.0))
		await _images(3)
		_joueur.get_node("Ciblage").choisir(e)
		var mana: int = _combat.stats.mana_courante
		_verifier(not _combat.lancer(cas[1]) and _combat.stats.mana_courante >= mana and _combat.recharge_restante(cas[1]) == 0.0,
			"%s à la main : %s refusé, sans rien payer" % cas)
	for arme: String in ["arc", "arbalete"]:
		await _armer(arme)
		_verifier(_donnees.capacite("tir_en_eventail")["animation"] == Catalogue.obtenir_objet(arme)["tenue"]["tir"],
			"%s : il tire avec son propre geste" % arme)
	await _armer("baton")
	_verifier(_combat.lancer("tourbillon_lames"), "un bâton est une arme de corps à corps")


# --- Flèche explosive --------------------------------------------------------------------

func _fleche_explosive() -> void:
	print("-- Flèche explosive --")
	await _armer("arc")
	var vise := _poser(Vector3(0.0, 0.0, 12.0))
	var voisin := _poser(Vector3(2.5, 0.0, 12.0))
	var loin := _poser(Vector3(8.0, 0.0, 12.0))
	var cache := _poser(Vector3(-3.0, 0.0, 12.0))
	var mur := _boite(SOL + Vector3(-1.6, 1.5, 12.0), Vector3(0.4, 3.0, 4.0))
	await _images(5)
	var mana: int = _combat.stats.mana_courante
	_verifier(_combat.lancer("fleche_explosive"), "elle part")
	_verifier(mana - _combat.stats.mana_courante == _prix("fleche_explosive") and is_equal_approx(_combat.recharge_restante("fleche_explosive"), 12.0),
		"son prix en mana (%d), 12 s d'attente" % _prix("fleche_explosive"))
	var fleche := await _attendre_la_fleche()
	_verifier(fleche != null and _perdus(vise) == 0, "plantée, elle ne blesse pas encore")
	if fleche == null:
		mur.free()
		return
	_au_journal("flèche explosive : plantée")
	var ecart := fleche.global_position - vise.global_position
	vise.global_position += Vector3(0.0, 0.0, 1.0)
	await _images(2)
	_verifier((fleche.global_position - vise.global_position).distance_to(ecart) < 0.05, "elle suit celui qui la porte")
	vise.global_position -= Vector3(0.0, 0.0, 1.0)
	await _secondes(2.6)
	_verifier(_perdus(vise) == 0, "rien avant 3 s")
	var place := voisin.global_position
	await _secondes(0.6)
	_verifier(_perdus(vise) > 0 and _perdus(voisin) > 0 and _fleches().is_empty(), "à 3 s, elle saute : lui et son voisin (%d, %d)" % [_perdus(vise), _perdus(voisin)])
	_verifier(_perdus(loin) == 0 and _perdus(cache) == 0, "ni à 8 m, ni derrière le mur")
	await _secondes(0.5)
	_verifier(_a_plat(place, voisin.global_position) > 1.5, "le voisin est repoussé (%.1f m)" % _a_plat(place, voisin.global_position))
	mur.free()


func _second_appui() -> void:
	print("-- Rappuyer la fait sauter --")
	await _armer("arc")
	var vise := _poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	_combat.lancer("fleche_explosive")
	await _images(14)
	_verifier(_fleches().size() == 1 and not _combat.lancer("fleche_explosive") and _fleches().size() == 1,
		"en vol, rappuyer ne fait rien")
	await _attendre_la_fleche()
	var mana: int = _combat.stats.mana_courante
	_combat._recharges.erase("tir_en_eventail")
	await _secondes(0.6)
	_combat.lancer("tir_en_eventail")
	_verifier(_combat.en_action(), "il fait un autre geste")
	_verifier(_combat.lancer("fleche_explosive") and _perdus(vise) > 0, "elle saute quand même, tout de suite")
	_verifier(_combat.stats.mana_courante >= mana - _prix("tir_en_eventail") and _combat.recharge_restante("fleche_explosive") > 3.0, "sans rien payer de plus, et l'attente continue")
	_au_journal("flèche explosive : sautée à la demande")
	_verifier(not _combat.lancer("fleche_explosive"), "une seule fois")

	await _armer("arc")
	vise = _poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	_combat.lancer("fleche_explosive")
	await _attendre_la_fleche()
	vise.free()
	_poses.clear()
	await _images(5)
	_verifier(_fleches().size() == 1, "celui qui la porte disparaît : elle reste là")
	await _secondes(3.2)
	_verifier(_fleches().is_empty(), "et saute à l'heure dite")


func _fleche_sans_cible() -> void:
	print("-- Sans rien toucher --")
	await _armer("arc")
	_combat.lancer("fleche_explosive")
	var fleche := await _attendre_la_fleche()
	_verifier(fleche != null and absf(fleche.global_position.y - SOL.y) < 0.6, "en bout de course, elle retombe et se plante au sol")

	var bord := _boite(SOL + Vector3(300.0, 39.5, 0.0), Vector3(6.0, 1.0, 6.0))
	await _armer("arc")
	_joueur.global_position = SOL + Vector3(300.0, 40.05, 0.0)
	await _images(5)
	_combat.lancer("fleche_explosive")
	await _secondes(5.0)
	_verifier(_fleches().is_empty(), "au-dessus d'un vide, elle disparaît")
	bord.free()


# --- Tir en éventail ------------------------------------------------------------------------

func _eventail() -> void:
	print("-- Tir en éventail --")
	await _armer("arc")
	var pres := _poser(Vector3(0.0, 0.0, 1.8))
	await _images(5)
	var mana: int = _combat.stats.mana_courante
	_combat.lancer("tir_en_eventail")
	_verifier(mana - _combat.stats.mana_courante == _prix("tir_en_eventail") and is_equal_approx(_combat.recharge_restante("tir_en_eventail"), 8.0),
		"son prix en mana (%d), 8 s d'attente" % _prix("tir_en_eventail"))
	await _images(14)
	await _secondes(0.6)
	var trois := _perdus(pres)
	_au_journal("sort tir_en_eventail")

	await _armer("arc")
	var loin := _poser(Vector3(0.0, 0.0, 15.0))
	var a_droite := _poser(Vector3(15.0 * sin(deg_to_rad(5.0)), 0.0, 15.0 * cos(deg_to_rad(5.0))))
	await _images(5)
	_joueur.get_node("Ciblage").choisir(loin)
	_combat.lancer("tir_en_eventail")
	await _secondes(1.2)
	var une := _perdus(loin)
	_verifier(une > 0 and _perdus(a_droite) > 0, "de loin, une flèche chacun (%d, %d)" % [une, _perdus(a_droite)])
	_verifier(trois >= mini(une, _perdus(a_droite)) * 2, "de près, plusieurs flèches pour le même (%d contre %d)" % [trois, mini(une, _perdus(a_droite))])


# Un gros coup fige sa victime un instant : son étourdissement ne s'écoule qu'après. Les coups
# automatiques aussi, d'où la cible lâchée avant de compter.
func _arret_sur_image() -> float:
	return float(CombatsDynamiques.reglages()["arret"]["fort_s"])


# --- Coup brutal ------------------------------------------------------------------------------

func _coup_brutal() -> void:
	print("-- Coup brutal --")
	await _armer("epee")
	var e := _poser(Vector3(0.0, 0.0, 2.0))
	await _images(5)
	_verifier(not _combat.lancer("coup_brutal_chevalier"), "sans cible, il ne part pas")
	_joueur.get_node("Ciblage").choisir(e)
	var mana: int = _combat.stats.mana_courante
	_verifier(_combat.lancer("coup_brutal_chevalier"), "il part")
	_verifier(mana - _combat.stats.mana_courante == _prix("coup_brutal_chevalier") and is_equal_approx(_combat.recharge_restante("coup_brutal_chevalier"), 15.0),
		"son prix en mana (%d), 15 s d'attente" % _prix("coup_brutal_chevalier"))
	await _secondes(0.6)
	_verifier(_perdus(e) == 0, "long à lever : rien à 0,6 s")
	await _secondes(0.3)
	_verifier(_perdus(e) >= 200 and ControlesEnnemi.de(e).etourdi(), "puis un très gros coup (%d), et il est étourdi" % _perdus(e))
	_au_journal("sort coup_brutal_chevalier")
	_joueur.get_node("Ciblage").choisir(null)
	await _secondes(1.0 + _arret_sur_image())
	_verifier(not ControlesEnnemi.de(e).etourdi(), "1 s, pas plus")

	await _armer("epee")
	var hache := _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
	var coup := await _attendre_l_annonce(hache)
	if coup == null or coup.annonce <= 0.0:
		_verifier(false, "le porteur de hache lève son arme")
		return
	coup.annonce = 5.0  # le temps que le coup arrive, quel que soit son réglage
	_joueur.get_node("Ciblage").choisir(hache)
	_verifier(_combat.lancer("coup_brutal_chevalier"), "contre celui qui prépare un gros coup")
	await _secondes(0.9)
	_verifier(coup.annonce <= 0.0 and ControlesEnnemi.de(hache).etourdi(), "il l'arrête")
	_joueur.get_node("Ciblage").choisir(null)
	await _secondes(1.5)
	_verifier(ControlesEnnemi.de(hache).etourdi(), "et l'étourdit plus d'une seconde")
	await _secondes(0.6 + _arret_sur_image())
	_verifier(not ControlesEnnemi.de(hache).etourdi(), "deux secondes en tout")


# --- Les gestes, au rythme vif de la carte d'essai ----------------------------------------------

func _les_gestes() -> void:
	print("-- Les gestes --")
	var arbre: Node = _joueur.get_node("ArbreAnimation")
	await _armer("epee")
	var vise := _poser(Vector3(0.0, 0.0, 2.0))
	await _images(5)
	_joueur.get_node("Ciblage").choisir(vise)
	_combat.get_node("CoupAutomatique").engagee = true
	_combat.get_node("CoupAutomatique")._attente = 0.0
	var joues: Array = []
	var noter := func(clip: String, _duree: float) -> void: joues.append(clip)
	_combat.lancer("coup_brutal_chevalier")
	_combat.geste_joue.connect(noter)
	await _secondes(1.15)
	_verifier(_perdus(vise) > 0 and joues.is_empty(), "le coup brutal finit de tomber : l'arme ne repart pas en plein élan %s" % [joues])
	await _secondes(0.6)
	_verifier(not joues.is_empty(), "puis elle repart seule")
	_combat.geste_joue.disconnect(noter)
	await _armer("epee")
	_combat.lancer("tourbillon_lames")
	var corps: Skeleton3D = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	var main := corps.find_bone("handslot.r")
	var debout := 0
	var avant := INF
	var tours := 0.0
	for i in 114:  # 1,9 s
		await process_frame
		debout += int(i > 2 and not arbre.get("parameters/action/active"))
		var ou := corps.get_bone_global_pose(main).origin
		var angle := atan2(ou.x, ou.z)
		tours += angle_difference(avant, angle) / TAU if avant != INF else 0.0
		avant = angle
	_verifier(debout == 0, "il tourne tant que le tourbillon dure (%d images sans geste)" % debout)
	_verifier(tours < -3.2 and tours > -4.2, "un tour par passe, dans le sens d'une montre (%.1f tours en 1,9 s)" % tours)
	await _secondes(0.8)
	_verifier(not arbre.get("parameters/action/active"), "et il s'arrête avec lui")


# --- Tourbillon ---------------------------------------------------------------------------------

func _tourbillon() -> void:
	print("-- Tourbillon --")
	await _armer("epee")
	var autour: Array = [Vector3(0.0, 0.0, 2.0), Vector3(2.0, 0.0, 0.0), Vector3(0.0, 0.0, -2.0)].map(
		func(ou: Vector3) -> Node3D: return _poser(ou))
	var loin := _poser(Vector3(0.0, 0.0, 6.0))
	await _images(5)
	var mana: int = _combat.stats.mana_courante
	_verifier(_combat.lancer("tourbillon_lames"), "il part")
	_verifier(mana - _combat.stats.mana_courante == _prix("tourbillon_lames") and is_equal_approx(_combat.recharge_restante("tourbillon_lames"), 12.0),
		"son prix en mana (%d), 12 s d'attente" % _prix("tourbillon_lames"))
	await _secondes(0.4)
	var un: int = _perdus(autour[0])
	_verifier(un > 0 and autour.all(func(e: Node3D) -> bool: return _perdus(e) > 0), "tout autour, dès le premier tour")
	_verifier(ControlesEnnemi.de(autour[0])._ralenti > 0.0, "et ralentis")
	await _secondes(1.8)
	_verifier(not _des_talents.frappes.tourne() and not _combat.en_action(), "2 s, puis il s'arrête")
	_verifier(absi(_perdus(autour[0]) - un * 4) <= 4, "quatre passes (%d, pour %d chacune)" % [_perdus(autour[0]), un])
	_verifier(_perdus(loin) == 0, "rien à 6 m (il est à %.1f m)" % _a_plat(_joueur.global_position, loin.global_position))
	_au_journal("tourbillon : 12 coups")


func _pendant_le_tourbillon() -> void:
	print("-- Pendant le tourbillon --")
	await _armer("epee")
	Input.action_press("avancer")
	await _secondes(1.0)
	var depart := _joueur.global_position
	await _secondes(0.5)
	var course := _a_plat(depart, _joueur.global_position)
	_combat.lancer("tourbillon_lames")
	await _secondes(0.3)
	depart = _joueur.global_position
	await _secondes(0.5)
	var lent := _a_plat(depart, _joueur.global_position)
	Input.action_release("avancer")
	_verifier(absf(lent - course / 2.0) < 0.4, "il avance, deux fois moins vite (%.1f m au lieu de %.1f)" % [lent, course])
	_verifier(not _combat.lancer("blocage") and not _combat.bouclier_leve(), "pas de bouclier")
	_verifier(not _combat.lancer("dash") and _combat._dash_restant <= 0.0, "pas de dash")
	Etourdissement.appliquer(_joueur, 1.0)
	_combat.interrompre()
	await _images(2)
	_verifier(not _des_talents.frappes.tourne() and _combat.facteur_vitesse() == 1.0, "étourdi, il s'arrête et reprend sa vitesse")


# --- Rien ne traîne --------------------------------------------------------------------------------

func _rien_ne_traine() -> void:
	print("-- Rien ne traîne --")
	await _armer("arc")
	await _secondes(3.0)
	var avant := get_node_count()
	_combat.lancer("fleche_explosive")
	await _secondes(1.5)
	_combat.lancer("tir_en_eventail")
	await _secondes(4.0)
	_donnees.equiper("arme", "epee")
	_combat._recharges.clear()
	_combat.lancer("tourbillon_lames")
	await _secondes(9.0)  # la terre brûlée par la flèche explosive reste huit secondes
	_verifier(get_node_count() <= avant, "tous les effets se sont retirés (%d nœuds, puis %d)" % [avant, get_node_count()])
	_combat._recharges.clear()
	_combat.lancer("tourbillon_lames")
	await _secondes(0.3)
	_scene.free()  # carte quittée en plein tourbillon : aucune erreur de script ne doit suivre
	await _images(5)


## Ce que coûte ce sort au héros, ici et maintenant (mana_des_sorts.gd).
func _prix(id: String) -> int:
	var joueur := root.get_node("Joueur")
	return joueur.personnage.presser(joueur.capacite(id))["cout_mana"]
