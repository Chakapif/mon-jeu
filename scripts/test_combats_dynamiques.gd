extends SceneTree
## =============================================================================
## test_combats_dynamiques.gd — Touche retenue, dash qui coupe, coups serrés, impact
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_combats_dynamiques.gd
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là.
## Les chiffres du rythme : outils/mesurer_combats.gd.

const BancCombat := preload("res://scripts/banc_combat.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SYSTEME := "combats_dynamiques"

var _echecs := 0
var _banc := BancCombat.new()
var _carte := ""
var _journal: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Combats dynamiques ===")
	root.add_child(_banc)
	_ouvrir_le_journal()
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _carte_de_jeu], ["heritiere", _carte_heritiere], ["touche", _touche_retenue],
			["dash", _dash], ["hate", _hate], ["coups", _coups_simples], ["gestes", _gestes], ["ecoute", _ecoute], ["arret", _arret],
			["reaction", _reaction], ["secousse", _secousse], ["boss", _boss], ["traces", _traces]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		if not partie[0] in ["jeu", "heritiere"] and _carte != "essai":
			await _ouvrir("essai")
		await partie[1].call()
	DirAccess.remove_absolute(_journal._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	await _banc.ouvrir(carte)
	_carte = carte


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


# Le vrai journal de partie, éteint pendant les tests, dans son propre fichier.
func _ouvrir_le_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _pv(e: Node3D) -> int:
	return e.personnage.obtenir_pv()


## Un ennemi planté là, choisi, sans attaque automatique.
func _face(distance := 2.0, arme := "epee") -> Node3D:
	await _banc.vider(arme)
	var e := _banc.poser(Vector3(0.0, 0.0, distance))
	await _banc.images(5)
	_banc.choisir(e)
	return e


# --- Les autres cartes --------------------------------------------------------

func _carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	await _rien_ne_change()
	_verifier(not Catalogue.systeme_actif("impact") and _banc.auto == null, "ni impact, ni arme qui frappe seule")


# Jeanzantest reprend tous les réglages de la carte d'essai : ceci doit y rester éteint.
func _carte_heritiere() -> void:
	print("-- Une carte qui hérite de la carte d'essai : rien ne change --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	await _rien_ne_change()
	var e := await _face()
	_banc.choisir(e, true)
	await _banc.secondes(1.0)
	var pv := _pv(e)
	await _banc.secondes(10.0)
	var attendu: int = 10 * _banc.donnees.personnage.degats_portes(int(Catalogue.reglage("auto_attaque_degats")), _banc.combat.bonus_degats)
	_verifier(pv - _pv(e) == attendu, "coup simple : un par seconde, dégâts entiers (%d)" % (pv - _pv(e)))
	CarteHeritiere.ranger()
	_carte = ""


func _rien_ne_change() -> void:
	var combat := _banc.combat
	_verifier(not Catalogue.systeme_actif(SYSTEME) and combat.get_node_or_null("TouchesRetenues") == null
		and get_nodes_in_group(SecousseCamera.GROUPE).is_empty(), "système éteint, rien n'est posé")
	var e := await _face()
	var id: String = combat._barre()[0]
	combat.lancer_case(0)
	if _banc.auto != null:
		_banc.auto.engagee = false  # une attaque physique la lance aussi
	await _banc.images(3)
	_verifier(not combat.lancer("dash") and combat.en_action(), "le dash ne coupe pas une attaque")
	var fiche: Dictionary = _banc.donnees.capacite(id)
	var pv := _pv(e)
	await _banc.secondes(float(fiche["delai_impact"]) + 0.1)
	_verifier(_pv(e) < pv and e.get_node_or_null("ArretSurCoup") == null, "le coup porte, sans arrêt de l'ennemi")
	await _banc.secondes(float(fiche["delai_recharge"]) - 0.3 - float(fiche["delai_impact"]) - 0.1)
	pv = _pv(e)
	_verifier(not combat.lancer_case(0), "touche pressée 0,2 s trop tôt : refusée")
	await _banc.secondes(1.5)
	_verifier(_pv(e) == pv, "et oubliée")


# --- Le héros -------------------------------------------------------------------

func _touche_retenue() -> void:
	print("-- Touche pressée trop tôt --")
	var combat := _banc.combat
	var touches: Node = combat.get_node("TouchesRetenues")
	var parties: Array = []
	touches.partie.connect(func(id: String, attente: float) -> void: parties.append([id, attente]))
	var e := await _face()
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.25)
	_verifier(_banc.appuyer("lancer_poignards") and touches.retenue == "lancer_poignards", "pendant le geste : retenue")
	await _banc.secondes(0.4)
	_verifier(parties.size() == 1 and parties[0][0] == "lancer_poignards" and parties[0][1] < 0.25
		and combat.recharge_restante("lancer_poignards") > 0.0, "et partie toute seule %s" % [parties])
	parties.clear()
	e = await _face()
	combat._recharges["coup_puissant"] = 0.3
	_banc.appuyer("coup_puissant")
	combat._recharges["lancer_poignards"] = 0.2
	_banc.appuyer("lancer_poignards")
	await _banc.secondes(0.8)
	_verifier(parties.size() == 1 and parties[0][0] == "lancer_poignards", "deux touches : la dernière l'emporte %s" % [parties])
	parties.clear()
	e = await _face()
	combat._recharges["coup_puissant"] = 1.0
	_verifier(not _banc.appuyer("coup_puissant") and touches.retenue == "", "bien trop tôt (1 s) : refusée")
	await _banc.secondes(1.5)
	_verifier(parties.is_empty(), "et oubliée")
	e = await _face(6.0)
	_banc.appuyer("boule_de_feu")
	await _banc.secondes(1.3)
	_banc.appuyer("foudre")
	await _banc.secondes(0.6)
	_verifier(combat._incantation.get("id", "") == "foudre", "à la fin d'une incantation : le sort suivant s'enchaîne")
	combat.interrompre()
	parties.clear()
	e = await _face()
	Etourdissement.appliquer(_banc.joueur, 0.3)
	await _banc.images(3)
	_banc.appuyer("dash")
	await _banc.secondes(0.6)
	_verifier(parties.size() == 1 and parties[0][0] == "dash", "sonné : l'esquive part au réveil %s" % [parties])
	parties.clear()
	e = await _face()
	combat._recharges["coup_puissant"] = 0.3
	_banc.appuyer("coup_puissant")
	combat.tuer(true)
	await _banc.images(5)
	_verifier(touches.retenue == "" and parties.is_empty(), "mort : oubliée")
	await _banc.ouvrir("essai")


func _dash() -> void:
	print("-- Le dash coupe toute attaque --")
	var combat := _banc.combat
	for id: String in ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]:
		var e := await _face(2.0 if id == "coup_puissant" else 5.0)
		var pv := _pv(e)
		var mana: int = combat.stats.mana_courante
		_banc.appuyer(id)
		await _banc.images(6)
		var depart: Vector3 = _banc.joueur.global_position
		var parti := _banc.appuyer("dash")
		var rendu: bool = combat.recharge_restante(id) == 0.0
		var cout: int = _banc.donnees.capacite("dash")["cout_mana"]
		var paye: int = mana - combat.stats.mana_courante
		await _banc.secondes(0.35)
		var fait: float = _banc.joueur.global_position.distance_to(depart)
		_verifier(parti and absf(fait - 6.0) < 0.2, "%s, dash 0,1 s après : il part aussitôt (%.1f m)" % [id, fait])
		await _banc.secondes(1.0)
		_verifier(_pv(e) == pv and rendu and paye <= cout, "%s : annulé et rendu (%d mana pour le dash)" % [id, paye])
	var e := await _face()
	var pv := _pv(e)
	_banc.appuyer("coup_puissant")
	await _banc.images(20)
	_verifier(_pv(e) < pv and combat.en_action(), "coup déjà porté, fin du geste")
	_verifier(_banc.appuyer("dash") and combat.recharge_restante("coup_puissant") > 1.0, "le dash part, la recharge reste due")
	await _banc.images(2)
	_verifier(_banc.joueur.get_node("ArbreAnimation").gel <= 0.0, "l'arrêt sur image ne le retient pas")
	e = await _face()
	combat.stats.consommer_mana(combat.stats.mana_courante - 25)
	_banc.appuyer("coup_puissant")
	await _banc.images(6)
	pv = _pv(e)
	_verifier(not _banc.appuyer("dash") and combat.en_action(), "sans mana pour le dash : le coup continue")
	await _banc.secondes(0.5)
	_verifier(_pv(e) < pv, "et porte")
	e = await _face()
	combat._recharges["dash"] = 1.5
	_banc.appuyer("coup_puissant")
	await _banc.images(6)
	_verifier(not _banc.appuyer("dash") and combat.en_action(), "dash pas prêt : le coup continue")


func _hate() -> void:
	print("-- Avec la Hâte --")
	var fiche := {"id": "lancer_poignards", "delai_impact": 0.5, "duree_action": 0.7}
	var seul := CombatsDynamiques.presser(fiche, self)
	var avec := CombatsDynamiques.presser({"id": "lancer_poignards", "delai_impact": 0.4, "duree_action": 0.56, "allure": 1.25}, self)
	_verifier(["delai_impact", "duree_action"].all(func(cle: String) -> bool: return is_equal_approx(avec[cle], seul[cle] / 1.25))
		and is_equal_approx(avec["cadence_geste"], seul["cadence_geste"] * 1.25), "25 %% de Hâte pressent encore le geste %s" % [avec])


func _coups_simples() -> void:
	print("-- Le coup simple : plus serré, aux mêmes dégâts par seconde --")
	for arme: String in ["epee", "arc"]:
		var e := await _face(2.0 if arme == "epee" else 8.0, arme)
		var suffixe := "" if arme == "epee" else "_distance"
		var fiche: Dictionary = Catalogue.reglages_combats()["coup_simple"]
		var part: float = fiche["part_epee" if arme == "epee" else "part_distance"]
		var base: int = _banc.donnees.personnage.degats_portes(int(Catalogue.reglage("auto_attaque_degats" + suffixe)), _banc.combat.bonus_degats)
		var intervalle: float = Catalogue.reglage("auto_attaque_intervalle%s_s" % suffixe)
		_banc.choisir(e, true)
		await _banc.secondes(3.0)
		var pv := _pv(e)
		var coups := [0]
		var compter := func(_cible: Node, _degats: int) -> void: coups[0] += 1
		_banc.combat.coup_porte.connect(compter)
		await _banc.secondes(30.0)
		_banc.combat.coup_porte.disconnect(compter)
		var avant := base * 30.0 / intervalle
		_verifier(absf(coups[0] - 30.0 / intervalle / part) <= 1.5 and absf(pv - _pv(e) - avant) <= avant * 0.05,
			"%s : %d coups en 30 s, %d dégâts (avant : %d coups, %d)" % [arme, coups[0], pv - _pv(e), roundi(30.0 / intervalle), roundi(avant)])
	var e := await _face()
	_banc.choisir(e, true)
	_banc.combat.sans_recharge = true
	await _banc.secondes(0.5)
	var pv := _pv(e)
	await _banc.secondes(3.0)
	_banc.combat.sans_recharge = false
	_verifier((pv - _pv(e)) % _banc.donnees.personnage.degats_portes(int(Catalogue.reglage("auto_attaque_degats")), _banc.combat.bonus_degats) == 0,
		"panneau « sans attente » : les coups restent entiers")


## Pendant une série de coups, le geste ne s'interrompt jamais et le bras frappe quand
## le coup touche.
func _gestes() -> void:
	print("-- Les gestes se suivent --")
	var arbre: AnimationTree = _banc.joueur.get_node("ArbreAnimation")
	var squelette: Skeleton3D = _banc.joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	for quoi: String in ["premier", "second"]:
		await _face()
		var boite := AABB(HerosVisible.pose(squelette, "handslot.r").origin, Vector3.ZERO)
		_banc.combat.lancer("coup_puissant")
		for i in 30:
			await process_frame
			boite = boite.expand(HerosVisible.pose(squelette, "handslot.r").origin)
		_verifier(boite.size.length() > 0.5, "%s coup : le bras frappe vraiment (%.2f m)" % [quoi, boite.size.length()])
	for arme: String in ["epee", "arc"]:
		var e := await _face(2.0 if arme == "epee" else 8.0, arme)
		_banc.choisir(e, true)
		await _banc.secondes(1.5)
		var trous := 0
		var clips := {}
		for i in 60 * 6:
			await _banc.images(1)
			trous += int(not arbre.get("parameters/action/internal_active"))
			clips[String(arbre._geste.animation).get_file()] = true
		_verifier(trous == 0, "%s : 6 s de coups, %d image sans geste ; %s" % [arme, trous, clips.keys()])
		_verifier(arme == "arc" or clips.size() == 3, "%s : le geste change d'un coup à l'autre" % arme)
		_banc.choisir(e, false)
		await _banc.secondes(1.5)
		_verifier(not arbre.get("parameters/action/active"), "%s : l'attaque finie, il revient au repos" % arme)


# --- L'impact ---------------------------------------------------------------------

# Un argument de plus dans un signal, et ses écouteurs se taisent : Godot écrit une erreur
# dans le journal, sans rien arrêter.
func _ecoute() -> void:
	print("-- Tout ce qui écoute les coups du héros les entend --")
	var joueur := root.get_node("Joueur")
	for signaux: Array in [[joueur, "coup_donne"], [_banc.combat, "geste_joue"],
			[_banc.combat, "capacite_lancee"], [_banc.combat, "capacite_appliquee"]]:
		var envoyes := -1
		for s: Dictionary in signaux[0].get_signal_list():
			if s["name"] == signaux[1]:
				envoyes = s["args"].size()
		var liens: Array = signaux[0].get_signal_connection_list(signaux[1])
		var sourds := liens.filter(func(l: Dictionary) -> bool: return l["callable"].get_argument_count() != envoyes)
		_verifier(envoyes > 0 and not liens.is_empty() and sourds.is_empty(),
			"%s : %d écouteurs, tous à %d arguments %s" % [signaux[1], liens.size(), envoyes,
				sourds.map(func(l: Dictionary) -> String: return str(l["callable"]))])


func _arret() -> void:
	print("-- L'arrêt sur image --")
	var arbre: AnimationTree = _banc.joueur.get_node("ArbreAnimation")
	for cas: Array in [["auto_attaque", "leger_s"], ["coup_puissant", "fort_s"]]:
		var e := await _face()
		var pv := _pv(e)
		if cas[0] == "auto_attaque":
			_banc.choisir(e, true)
		else:
			_banc.appuyer(cas[0])
		while _pv(e) == pv:
			await _banc.images(1)
		_banc.choisir(e, false)
		var fige := 0
		var heros := 0
		var ici := e.global_position
		var bouge := 0.0
		for i in 12:
			await _banc.images(1)
			var arret: Node = e.get_node_or_null("ArretSurCoup")
			if arret != null and arret.fige():
				fige += 1
				bouge = maxf(bouge, e.global_position.distance_to(ici))
			heros += int(arbre.gel > 0.0)
		var voulu: float = Catalogue.reglages_combats()["arret"][cas[1]]
		_verifier(absf(fige / 60.0 - voulu) < 0.025 and heros > 0 and bouge < 0.02,
			"%s : l'ennemi figé %d images, le héros %d" % [cas[0], fige, heros])
		await _banc.secondes(0.6)
		_verifier(e.lecteur.speed_scale > 0.0, "%s : puis il repart" % cas[0])
		if cas[0] == "coup_puissant":
			_verifier(absf(e.global_position.distance_to(ici) - 5.0) < 0.2, "toujours projeté de 5 m (%.2f)" % e.global_position.distance_to(ici))
	# Un coup parti, ou annoncé, n'est jamais retardé.
	var e := await _face()
	e._impact_dans = 0.5
	e.subir_degats(1)
	_banc.combat.coup_porte.emit(e, 1)
	var Arret := load("res://scripts/arret_sur_coup.gd")
	_verifier(not Arret.figer(e, 0.1), "un coup déjà parti n'est pas retardé")
	await _banc.vider()
	var hache := _banc.poser(Vector3(0.0, 0.0, 1.5), "squelette_hache", true)
	var geste: Node = hache.get_node("CoupAnnonce")
	_banc.choisir(hache, true)
	for i in 600:
		await _banc.images(1)
		_banc.donnees.personnage.restaurer_tout()
		if geste.annonce > 0.0:
			break
	var debut := _banc.temps
	while geste.annonce > 0.0:
		await _banc.images(1)
	_verifier(absf(_banc.temps - debut - 0.9) < 0.05, "gros coup annoncé, sous les coups simples : toujours %.2f s" % (_banc.temps - debut))


func _reaction() -> void:
	print("-- L'ennemi bascule dans le sens du coup --")
	for cote: float in [0.0, PI / 2.0]:
		var e := await _face()
		e.modele_racine.global_rotation.y = PI + cote  # il regarde le héros, ou de côté
		var pv := _pv(e)
		_banc.choisir(e, true)
		while _pv(e) == pv:
			await _banc.images(1)
		_banc.choisir(e, false)
		await _banc.images(4)
		var tete: Vector3 = e.modele_racine.global_basis.y
		_verifier(tete.z > 0.1 and absf(tete.x) < 0.05, "tourné de %d° : sa tête part à l'opposé du héros (%.2f)" % [roundi(rad_to_deg(cote)), tete.z])
		await _banc.secondes(0.5)
		_verifier(e.modele_racine.global_basis.y.y > 0.999, "puis il se redresse")


func _secousse() -> void:
	print("-- La secousse --")
	var fiche: Dictionary = Catalogue.reglages_combats()["secousse"]
	var legere := await _plus_forte("auto")
	var forte := await _plus_forte("coup_puissant")
	_verifier(legere > 0.0 and legere <= fiche["leger_m"] * 1.5 and forte > legere and forte <= fiche["fort_m"] * 1.5,
		"coup simple %.3f m, gros coup %.3f m" % [legere, forte])
	var camera := root.get_camera_3d()
	_verifier(camera.h_offset == 0.0 and camera.v_offset == 0.0, "la caméra revient à sa place")
	var panneau: Node = load("res://scripts/panneau_f1.gd").new()
	root.add_child(panneau)
	panneau.force_de_secousse(0.0)
	_verifier(await _plus_forte("coup_puissant") == 0.0, "F1, aucune : l'écran ne bouge plus")
	panneau.force_de_secousse(1.0)
	panneau.queue_free()
	var zone := EffetsDanger.disque(_banc.joueur, 3.0, Color(1, 0, 0, 0.4))
	_verifier(await _plus_forte("coup_puissant") == 0.0, "une zone annoncée au sol : l'écran ne bouge pas")
	zone.free()
	await _banc.vider()
	_banc.combat.recevoir_degats(20)
	_verifier(await _suivre_la_camera(20) > 0.0, "touché : l'écran bouge un peu")


func _plus_forte(quoi: String) -> float:
	var e := await _face()
	if quoi == "auto":
		_banc.choisir(e, true)
	else:
		_banc.appuyer(quoi)
	var vu := await _suivre_la_camera(50)
	_banc.choisir(e, false)
	await _banc.secondes(0.6)
	return vu


func _suivre_la_camera(images: int) -> float:
	var plus := 0.0
	for i in images:
		await _banc.images(1)
		await process_frame
		var camera := root.get_camera_3d()
		plus = maxf(plus, Vector2(camera.h_offset, camera.v_offset).length())
	return plus


func _boss() -> void:
	print("-- Pendant un combat de boss --")
	var barre: CanvasLayer = load("res://scripts/barre_boss.gd").new()
	root.add_child(barre)
	barre.visible = true
	var e := await _face()
	var pv := _pv(e)
	_banc.choisir(e, true)
	while _pv(e) == pv:
		await _banc.images(1)
	await _banc.images(2)
	_verifier(e.get_node_or_null("ArretSurCoup") == null, "coup simple : ni arrêt")
	_verifier(await _suivre_la_camera(20) == 0.0, "ni secousse")
	var ecart := await _entre_deux_coups(e)
	_verifier(absf(ecart - 1.0) < 0.05, "un coup simple toutes les %.2f s, comme avant" % ecart)
	await _dash_contre_un_boss()
	barre.d_un_boss = false
	e = await _face()
	_banc.choisir(e, true)
	ecart = await _entre_deux_coups(e)
	_verifier(absf(ecart - 0.6) < 0.05, "la barre du château n'est pas un boss : %.2f s" % ecart)
	barre.free()


## Il ne coupe pas une attaque : pressé trop tôt, il est refusé ; à la fin du geste, retenu.
## Une incantation, elle, se coupe comme avant.
func _dash_contre_un_boss() -> void:
	var combat := _banc.combat
	var e := await _face()
	var pv := _pv(e)
	_banc.appuyer("coup_puissant")
	await _banc.images(3)
	_verifier(not _banc.appuyer("dash") and combat._en_cours.get("id", "") == "coup_puissant", "le dash ne coupe pas l'attaque")
	await _banc.secondes(0.2)
	_verifier(_banc.appuyer("dash") and combat.recharge_restante("dash") == 0.0, "pressé à la fin du geste : retenu")
	await _banc.secondes(0.4)
	_verifier(_pv(e) < pv and combat.recharge_restante("dash") > 0.0, "le coup porte, puis le dash part")
	e = await _face(6.0)
	_banc.appuyer("boule_de_feu")
	await _banc.secondes(1.3)
	_verifier(combat.incante() and _banc.appuyer("dash") and not combat.incante() and combat.recharge_restante("dash") > 0.0,
		"mais il coupe une incantation, même presque finie")


# Le temps entre deux coups simples, une fois celui en route porté.
func _entre_deux_coups(e: Node3D) -> float:
	var quand := []
	var pv := _pv(e)
	while quand.size() < 3:
		await _banc.images(1)
		if _pv(e) != pv:
			pv = _pv(e)
			quand.append(_banc.temps)
	return quand[2] - quand[1]


func _traces() -> void:
	print("-- Le journal de partie --")
	var panneau: Node = load("res://scripts/panneau_f1.gd").new()
	root.add_child(panneau)
	panneau.force_de_secousse(0.5)
	panneau.force_de_secousse(1.0)
	panneau.queue_free()
	await _face()
	_banc.appuyer("coup_puissant")
	await _banc.images(6)
	_banc.appuyer("dash")
	await _banc.secondes(3.0)
	await _face()
	_banc.combat._recharges["coup_puissant"] = 0.2
	_banc.appuyer("coup_puissant")
	await _banc.secondes(1.0)
	await process_frame
	var lignes := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for voulue in ["dash : coupe coup_puissant, rendu", "touche retenue : coup_puissant, partie 0\\.\\d+ s après",
			"impact : \\w+ (leger|fort), arrêt 0\\.\\d+ s, secousse x1\\.0", "secousse de l'écran : x0\\.5, panneau F1"]:
		_verifier(RegEx.create_from_string("\\[combat\\] .*" + voulue).search(lignes) != null, "au journal : « %s »" % voulue)
