extends "res://scripts/test_controles.gd"
## =============================================================================
## test_sorts_talents.gd — Les sorts de l'arbre : bouger et survivre (#239)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts_talents.gd
## Sur une plateforme en l'air, comme test_controles.gd, dont viennent les outils.
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là. Les passages
## de l'esprit de la foudre : test_sorts_talents_foudre.gd.

const Styles := preload("res://scripts/styles.gd")
const FICHE := "res://scripts/bdd/data/fiches_essais/sorts_talents.json"
const SORTS := {"soin": "soin", "charge": "charge_chevalier", "roulade": "roulade",
	"teleportation": "teleportation_mage", "bouclier_magique": "bouclier_mage"}
const TENUES := {"guerrier": "cuirasse", "elfe": "cape_elfe", "mage": "robe_magicien"}

var _des_talents: Node
var _faux: FauxJournal
var _trace: RegEx  # celle que la fiche d'essai fait chercher
var _lignes_vues := 0


## Tient la place du module de journal et garde les lignes de combat.
class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "combat":
			lignes.append(message)


func _lancer() -> void:
	print("=== Les sorts de l'arbre de talents ===")
	await _derouler(FICHE, 8, [["jeu", _ailleurs], ["jeanzantest", _ailleurs], ["donnees", _donnees_des_talents], ["charge", _charge],
		["fonceur", _fonceur], ["teleportation", _teleportation], ["pas_de_cote", _pas_de_cote], ["bouclier", _bouclier],
		["final", _combat_final], ["roulade", _roulade], ["souplesse", _souplesse], ["soin", _soin], ["fin", _rien_ne_reste]])


## Joue les [param parties] ([nom, fonction]). [param traces] : combien de lignes, au
## moins, la [param fiche] d'essai doit reconnaître.
func _derouler(fiche: String, traces: int, parties: Array) -> void:
	_trace = RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(fiche))["trace"])
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in parties:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		var carte: String = partie[0] if partie[0] in ["jeu", "jeanzantest"] else "essai"
		if _scene == null or _scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await _ouvrir(carte)
			_des_talents = _combat.sorts_talents
			_ecouter()
		await partie[1].call()
	if demandees.is_empty():
		_verifier(_lignes_vues >= traces, "la fiche d'essai se coche avec ces lignes (%d)" % _lignes_vues)
	root.get_node("Debug")._modules.erase("log")
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ecouter() -> void:
	if _faux == null:
		_faux = FauxJournal.new()
		root.add_child(_faux)
	root.get_node("Debug")._modules["log"] = _faux


func _au_journal(debut: String) -> void:
	var lignes := _faux.lignes.filter(func(l: String) -> bool: return l.begins_with(debut))
	_verifier(not lignes.is_empty(), "au journal : « %s »" % debut)
	if not lignes.is_empty() and _trace.search("[combat] " + lignes[0]) != null:
		_lignes_vues += 1


func _permettre(quoi: Array) -> void:
	_donnees.talents._permis = quoi


func _nouveau() -> void:
	_des_talents.tout_arreter()
	await _vider()
	_permettre([])
	_faux.lignes.clear()


# --- Les autres cartes --------------------------------------------------------

func _ailleurs() -> void:
	var styles := Styles.actif()
	print("-- %s : rien ne change --" % ("Jeanzantest" if styles else "Carte de jeu"))
	_verifier(_combat.sorts_talents == null, "aucun sort de l'arbre")
	_verifier((_combat.pouvoirs != null) == styles, "les pouvoirs des styles : %s" % ("toujours là" if styles else "absents"))
	await _vider()
	var capacites: Array = Catalogue.lister_capacites().map(func(c: Dictionary) -> String: return c["id"])
	var connus := SORTS.values().filter(func(id: String) -> bool:
		return _donnees.personnage.sorts.connait(id) or id in _donnees.personnage.sorts.obtenir_barre())
	_verifier(connus.is_empty() and SORTS.values().all(func(id: String) -> bool: return id in capacites),
		"le héros n'en connaît aucun %s" % [connus])
	_verifier(not _combat.protege() and not _donnees.personnage.protege, "rien ne le protège")


# --- L'arbre ---------------------------------------------------------------------

# Les deux règles : la tenue réveille sa branche, puis toutes les branches agissent.
func _donnees_des_talents() -> void:
	Catalogue.forcer_systeme("maitre_d_armes", false)  # les arbres enregistrés ont leur test
	var voulue: bool = Catalogue.arbre_talents()["toutes_les_branches"]
	for melange: bool in [false, true]:
		Catalogue.arbre_talents()["toutes_les_branches"] = melange
		_l_arbre_les_donne_selon(melange)
	Catalogue.arbre_talents()["toutes_les_branches"] = voulue
	Catalogue.forcer_systeme("maitre_d_armes", true)


func _l_arbre_les_donne_selon(melange: bool) -> void:
	print("-- L'arbre les donne, %s --" % ("toutes les branches" if melange else "selon la tenue"))
	var talents: RefCounted = _donnees.talents
	_donnees.reinitialiser()
	_donnees.personnage.gagner_niveaux(59)
	for branche: String in TENUES:
		talents.vider()
		_donnees.inventaire.ajouter(TENUES[branche])
		_donnees.equiper("torse", TENUES[branche])
		for tour in 30:  # chaque rangée ouvre la suivante
			for t: Dictionary in talents.talents("tous") + talents.talents(branche):
				talents.mettre(t["id"])
		for id: String in SORTS:
			if talents.talent(id)["branche"] in ["tous", branche]:
				_verifier(_donnees.personnage.sorts.connait(SORTS[id]), "%s : %s se lance" % [branche, talents.talent(id)["nom"]])
		var bonus: String = {"guerrier": "charge_enchainee", "elfe": "roulade_enchainee", "mage": "retour"}[branche]
		_verifier(talents.permet(bonus), "%s : le talent « %s » agit" % [branche, bonus])
	_donnees.equiper("torse", "cuirasse")
	_verifier(talents.permet("retour") == melange and _donnees.personnage.sorts.connait("teleportation_mage") == melange
		and _donnees.personnage.sorts.connait("soin"), "sans la robe : téléportation et retour %s, le soin reste" % ("restent" if melange else "dorment"))
	talents.vider()
	_verifier(not _donnees.personnage.sorts.connait("soin"), "sans point, rien")
	_donnees.reinitialiser()


# --- Charge --------------------------------------------------------------------

func _charge() -> void:
	print("-- Charge --")
	await _nouveau()
	var fiche := Catalogue.obtenir_capacite("charge_chevalier")
	var mana: int = _combat.stats.mana_courante
	var depart := _joueur.global_position
	_verifier(_combat.lancer("charge_chevalier"), "elle part")
	_verifier(mana - _combat.stats.mana_courante == _prix("charge_chevalier") and is_equal_approx(_combat.recharge_restante("charge_chevalier"), 12.0),
		"son prix en mana (%d), 12 s d'attente" % _prix("charge_chevalier"))
	await _images(12)
	_verifier(_des_talents.en_charge() and _joueur.get_node("Knight").rotation.x > 0.1, "il court penché en avant")
	await _secondes(0.5)
	var fait := _a_plat(depart, _joueur.global_position)
	_verifier(absf(fait - 14.0) < 0.5 and not _des_talents.en_charge(), "14 m en une demi-seconde (%.1f)" % fait)
	await _secondes(0.4)
	_verifier(absf(_joueur.get_node("Knight").rotation.x) < 0.01, "il se redresse")

	await _nouveau()
	var devant := _poser(Vector3(0.0, 0.0, 5.0))
	var a_cote := _poser(Vector3(1.2, 0.0, 9.0))
	var loin := _poser(Vector3(6.0, 0.0, 9.0))
	await _images(5)
	var place := devant.global_position
	_combat.lancer("charge_chevalier")
	await _secondes(1.0)
	_verifier(devant.personnage.obtenir_pv() < 1000000 and a_cote.personnage.obtenir_pv() < 1000000, "elle blesse tous ceux qu'il heurte")
	_verifier(loin.personnage.obtenir_pv() == 1000000, "pas celui d'à côté, à 6 m")
	var recul := _a_plat(place, devant.global_position)
	_verifier(absf(recul - float(fiche["recul"])) < 0.4, "et les repousse de 4 m (%.1f)" % recul)
	_verifier(ControlesEnnemi.de(devant).a_terre(), "il est à terre")
	_au_journal("charge : 2 touchés")

	print("-- La charge et ce qui l'arrête --")
	await _nouveau()
	var mur := _boite(SOL + Vector3(0.0, 1.5, 6.0), Vector3(8.0, 3.0, 1.0))
	await _images(3)
	_combat.lancer("charge_chevalier")
	await _secondes(0.6)
	_verifier(_joueur.global_position.z < 5.6 and not _des_talents.en_charge(), "un mur l'arrête (%.1f m)" % _joueur.global_position.z)
	mur.free()

	var bord := _boite(SOL + Vector3(300.0, 39.5, 0.0), Vector3(8.0, 1.0, 16.0))
	await _nouveau()
	_joueur.global_position = SOL + Vector3(300.0, 40.05, 0.0)
	await _images(5)
	_combat.lancer("charge_chevalier")
	await _secondes(0.8)
	_verifier(_joueur.global_position.y > SOL.y + 39.8 and _joueur.global_position.z > 6.0,
		"un vide aussi : il s'arrête au bord, à %.1f m de lui" % (8.0 - _joueur.global_position.z))
	_combat._recharges.clear()
	_joueur.global_position.z = 7.6
	await _images(3)
	mana = _combat.stats.mana_courante
	_verifier(not _combat.lancer("charge_chevalier") and _combat.stats.mana_courante >= mana, "déjà au bord : refusée, sans rien payer")
	_joueur.global_position = SOL + Vector3(300.0, 42.0, 0.0)
	await _images(1)
	_verifier(not _combat.lancer("charge_chevalier"), "en l'air : refusée")
	bord.free()

	await _nouveau()
	_joueur.set_physics_process(false)
	_verifier(not _combat.lancer("charge_chevalier") and not _combat.lancer("teleportation_mage"),
		"porté par un rail ou un courant : ni charge ni téléportation")
	_joueur.set_physics_process(true)

	await _nouveau()
	_combat.lancer("charge_chevalier")
	await _images(8)
	Etourdissement.appliquer(_joueur, 1.0)
	_combat.interrompre()
	await _images(2)
	_verifier(not _des_talents.en_charge() and _combat._dash_restant == 0.0, "étourdi en pleine course : elle s'arrête")


func _fonceur() -> void:
	print("-- Fonceur --")
	for cas: Array in [[true, true, true], [false, true, false], [true, false, false]]:
		await _nouveau()
		_permettre(["charge_enchainee"] if cas[0] else [])
		var mur: StaticBody3D = _boite(SOL + Vector3(0.0, 1.5, 10.0), Vector3(8.0, 3.0, 1.0)) if cas[1] else null
		var e := _poser(Vector3(0.0, 0.0, 7.0))
		await _images(5)
		_combat.lancer("charge_chevalier")
		await _secondes(0.9)
		_verifier(ControlesEnnemi.de(e).a_terre(), "ennemi à terre, %s mur" % ("contre un" if cas[1] else "sans"))
		_verifier((_combat.recharge_restante("charge_chevalier") == 0.0) == cas[2], "%s : charge %s" % [
			"avec Fonceur" if cas[0] else "sans Fonceur", "prête tout de suite" if cas[2] else "à attendre"])
		if cas[2]:
			_au_journal("Fonceur : charge prête")
		if mur != null:
			mur.free()


# --- Téléportation -------------------------------------------------------------

func _teleportation() -> void:
	print("-- Téléportation --")
	await _nouveau()
	var depart := _joueur.global_position
	var mana: int = _combat.stats.mana_courante
	_combat.lancer("teleportation_mage")
	_verifier(absf(_a_plat(depart, _joueur.global_position) - 15.0) < 0.1, "15 m, dans l'image (%.1f)" % _a_plat(depart, _joueur.global_position))
	_verifier(mana - _combat.stats.mana_courante == _prix("teleportation_mage") and is_equal_approx(_combat.recharge_restante("teleportation_mage"), 6.0),
		"son prix en mana (%d), 6 s d'attente" % _prix("teleportation_mage"))
	_verifier(not _des_talents.peut_revenir("teleportation_mage"), "sans Pas de côté, pas de retour")
	_au_journal("téléportation de 15.0 m")

	await _nouveau()
	Input.action_press("pas_gauche")
	await _images(2)
	depart = _joueur.global_position
	_combat.lancer("teleportation_mage")
	var vers := (_joueur.global_position - depart).normalized()
	Input.action_release("pas_gauche")
	_verifier(absf(vers.dot(_joueur.devant())) < 0.1, "il part là où il court")

	await _nouveau()
	var mur := _boite(SOL + Vector3(0.0, 1.5, 6.0), Vector3(8.0, 3.0, 1.0))
	await _images(3)
	_combat.lancer("teleportation_mage")
	_verifier(_joueur.global_position.z < 5.5 and _joueur.global_position.z > 3.0, "un mur l'arrête (%.1f m)" % _joueur.global_position.z)
	_combat._recharges.clear()
	await _secondes(0.3)
	mana = _combat.stats.mana_courante
	_verifier(not _combat.lancer("teleportation_mage") and _combat.stats.mana_courante >= mana, "collé au mur : refusée, sans rien payer")
	mur.free()

	var ici := _boite(SOL + Vector3(300.0, 39.5, 0.0), Vector3(8.0, 1.0, 8.0))
	var en_face := _boite(SOL + Vector3(300.0, 39.5, 10.0), Vector3(8.0, 1.0, 6.0))
	await _nouveau()
	_joueur.global_position = SOL + Vector3(300.0, 40.05, -3.0)
	await _images(5)
	_combat.lancer("teleportation_mage")
	_verifier(_joueur.global_position.z < 4.1 and _joueur.global_position.z > 2.0,
		"un vide de 3 m l'arrête, même avec un sol en face (%.1f)" % _joueur.global_position.z)
	ici.free()
	en_face.free()


func _pas_de_cote() -> void:
	print("-- Pas de côté --")
	await _nouveau()
	_permettre(["retour"])
	var depart := _joueur.global_position
	_combat.lancer("teleportation_mage")
	var mana: int = _combat.stats.mana_courante
	_verifier(_des_talents.peut_revenir("teleportation_mage") and _marque_du_depart(), "le départ reste marqué au sol")
	await _secondes(1.0)
	_verifier(_combat.lancer("teleportation_mage") and _a_plat(depart, _joueur.global_position) < 0.1, "rappuyer le ramène")
	_verifier(_combat.stats.mana_courante >= mana and _combat.recharge_restante("teleportation_mage") > 4.0, "sans rien payer, et l'attente continue")
	_au_journal("pas de côté : retour au départ, 15.0 m")
	await _secondes(0.5)
	_verifier(not _combat.lancer("teleportation_mage") and not _marque_du_depart(), "une seule fois")

	await _nouveau()
	_permettre(["retour"])
	_combat.lancer("teleportation_mage")
	await _secondes(0.3)
	_combat.lancer("foudre")
	_verifier(_combat.incante() or _combat.en_action(), "il prépare la foudre")
	_combat.lancer("teleportation_mage")
	_verifier(_joueur.global_position.z < 1.0 and not _combat.incante(), "le retour passe avant, et la coupe")

	await _nouveau()
	_permettre(["retour"])
	_combat.lancer("teleportation_mage")
	await _secondes(3.1)
	var arrivee := _joueur.global_position
	_verifier(not _combat.lancer("teleportation_mage") and _a_plat(arrivee, _joueur.global_position) < 0.1, "trop tard après 3 s")

	await _nouveau()
	_permettre(["retour"])
	_combat.lancer("teleportation_mage")
	var bloc := _boite(SOL + Vector3(0.0, 1.0, 0.0), Vector3(3.0, 2.0, 3.0))
	await _images(5)
	_verifier(not _combat.lancer("teleportation_mage") and _joueur.global_position.z > 14.0, "place prise : il ne revient pas dans le bloc")
	bloc.free()

	await _nouveau()
	_permettre(["retour"])
	_combat.lancer("teleportation_mage")
	await _images(3)
	_joueur.global_position += Vector3(40.0, 0.0, 0.0)
	await _images(3)
	_verifier(not _des_talents.peut_revenir("teleportation_mage"), "emmené ailleurs, il ne revient plus")


func _marque_du_depart() -> bool:
	return _scene.get_children().any(func(n: Node) -> bool:
		return n.name.begins_with("DepartDeTeleportation") and not n.is_queued_for_deletion() and n.scale.y > 0.005)


# --- Bouclier magique --------------------------------------------------------------

func _bouclier() -> void:
	print("-- Bouclier magique --")
	await _nouveau()
	var pv: int = _combat.stats.pv_courants
	_combat.lancer("bouclier_mage")
	_verifier(_combat.protege() and _coque() != null, "levé : une coque de glace autour de lui")
	await _secondes(0.5)
	_combat.recevoir_degats(200)
	_combat.recevoir_degats(200, true)
	_combat.tuer(false, "mort en un coup")
	_verifier(_combat.stats.pv_courants >= pv, "ni coup, ni coup imparable, ni mort en un coup")
	Etourdissement.appliquer(_joueur, 2.0)
	_verifier(not Etourdissement.est_etourdi(_joueur), "pas étourdi non plus")
	_verifier(_combat.lancer("foudre"), "il peut attaquer dessous")
	_au_journal("bouclier magique : coup arrêté")
	await _secondes(2.3)
	_verifier(_combat.protege(), "toujours là à 2,8 s, malgré les coups")
	await _secondes(0.4)
	_verifier(not _combat.protege() and not _donnees.personnage.protege, "parti à 3 s")
	_au_journal("bouclier magique fini")
	_combat.recevoir_degats(200)
	_verifier(_combat.stats.pv_courants < pv, "ensuite, un coup blesse de nouveau")
	_verifier(_combat.recharge_restante("bouclier_mage") > 26.0, "30 s d'attente")
	await _secondes(0.9)
	_verifier(_coque() == null, "plus aucun morceau")

	await _nouveau()
	_combat.lancer("foudre")
	await _images(5)
	_verifier(_combat.incante() and _combat.lancer("bouclier_mage") and _combat.protege() and not _combat.incante(),
		"il passe avant un sort en préparation")


func _coque() -> Node:
	return _scene.find_child("BouclierMagique*", true, false)


## Les vraies punitions du combat final (punitions.gd), sans le combat.
func _combat_final() -> void:
	print("-- Pendant le combat final : un seul coup --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste après la mort
	await _nouveau()
	var punitions := Punitions.pour(_scene)
	var punis: Array = []
	punitions.commencee.connect(func(_j: Node3D, _e: String, erreur: String, _m: bool) -> void: punis.append(erreur))
	var pv: int = _combat.stats.pv_courants
	_combat.lancer("bouclier_mage")
	_au_journal("bouclier magique levé : un seul coup")
	await _images(3)
	_combat.recevoir_degats(200)
	Etourdissement.appliquer(_joueur, 2.0)
	_verifier(_combat.stats.pv_courants >= pv and not Etourdissement.est_etourdi(_joueur), "le premier coup, et ce qui va avec, est arrêté")
	await _images(3)
	_verifier(not _combat.protege(), "et le bouclier éclate")
	_au_journal("bouclier magique éclaté")
	_combat.recevoir_degats(200)
	_verifier(_combat.stats.pv_courants < pv, "le deuxième blesse")

	await _nouveau()
	pv = _combat.stats.pv_courants
	_combat.lancer("bouclier_mage")
	_verifier(not punitions.appliquer(_joueur, "air", "tentacule") and punis.is_empty() and _combat.stats.pv_courants >= pv,
		"une punition est arrêtée")
	await _images(3)
	_verifier(not _combat.protege() and punitions.protege(_joueur) and not punitions.en_cours(_joueur),
		"le bouclier éclate, et le répit habituel suit")
	punitions.tout_lever()
	_verifier(punitions.appliquer(_joueur, "air", "tentacule") and punis == ["tentacule"], "la suivante compte")

	for erreur: String in Punitions.CHUTES:
		await _nouveau()
		punitions.tout_lever()
		punis.clear()
		_combat.lancer("bouclier_mage")
		pv = _combat.stats.pv_courants
		_verifier(punitions.appliquer(_joueur, "terre", erreur) and _combat.stats.pv_courants < pv and not _combat.protege(),
			"tomber (%s) coûte quand même" % erreur)

	await _nouveau()
	punitions.tout_lever()
	_combat.lancer("bouclier_mage")
	_combat.tuer(true, "chrono fini")
	_verifier(_donnees.personnage.obtenir_pv() == 0, "la fin du temps tue quand même")
	punitions.free()
	for i in 600:  # la vie revient au noir, les sorts seulement quand l'image est revenue
		await physics_frame
		if not _combat._en_mort():
			break
	await _nouveau()
	_verifier(_combat.lancer("bouclier_mage"), "revenu au départ : le sort part")
	_combat.recevoir_degats(200)
	await _secondes(1.0)
	_verifier(_combat.protege(), "combat fini : il tient de nouveau 3 s")


# --- Roulade -----------------------------------------------------------------------

func _roulade() -> void:
	print("-- Roulade arrière --")
	await _nouveau()
	var contre_lui := _poser(Vector3(0.0, 0.0, 2.0))
	var plus_loin := _poser(Vector3(0.0, 0.0, 6.0))
	for e in [contre_lui, plus_loin]:
		e.vitesse = 3.0
	await _images(2)
	var depart := _joueur.global_position
	var regard: Vector3 = _joueur.devant()
	_combat.lancer("roulade")
	await _images(3)
	_verifier(contre_lui.vitesse < 2.0 and plus_loin.vitesse == 3.0, "ralentit celui qui était contre lui, pas l'autre")
	await _secondes(0.5)
	var fait := (_joueur.global_position - depart).dot(-regard)
	_verifier(absf(fait - 6.0) < 0.3, "6 m en arrière (%.1f)" % fait)
	_verifier(_joueur.devant().dot(regard) > 0.99, "sans tourner le dos")
	_au_journal("roulade : 1 ralenti")
	_verifier(_combat.recharge_restante("roulade") > 5.0, "6 s d'attente")
	_verifier(_combat.recharge_restante("dash") == 0.0, "le dash reste prêt")


## Le vrai gros coup du porteur de hache, évité au dernier moment.
func _souplesse() -> void:
	print("-- Souplesse --")
	for cas: Array in [["de justesse", 0.15, true, true], ["trop tôt", 0.55, true, false], ["sans le talent", 0.15, false, false]]:
		await _nouveau()
		_permettre(["roulade_enchainee"] if cas[2] else [])
		var hache := _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
		var coup := await _attendre_l_annonce(hache)
		if coup == null:
			_verifier(false, "le porteur de hache annonce un gros coup")
			return
		while coup.annonce > float(cas[1]):
			await physics_frame
		var pv: int = _combat.stats.pv_courants
		_combat.lancer("roulade")
		await _secondes(float(cas[1]) + 0.1)
		_verifier(_combat.stats.pv_courants >= pv, "%s : le coup ne touche pas" % cas[0])
		_verifier((_combat.recharge_restante("roulade") == 0.0) == cas[3], "%s : roulade %s (%.1f s)" % [cas[0],
			"prête tout de suite" if cas[3] else "à attendre", _combat.recharge_restante("roulade")])
		if cas[3]:
			_au_journal("Souplesse : roulade arrière prête")


# --- Soin ---------------------------------------------------------------------------

func _soin() -> void:
	print("-- Soin --")
	await _nouveau()
	_verifier(not _combat.lancer("soin"), "vie pleine : refusé")
	_donnees.personnage.definir_pv(400)
	var mana: int = _combat.stats.mana_courante
	_verifier(_combat.lancer("soin") and _combat.incante(), "il se prépare")
	await _secondes(0.8)
	_verifier(_donnees.personnage.obtenir_pv() < 420, "rien avant 1 s")
	await _secondes(0.3)
	var rendu: int = _donnees.personnage.obtenir_pv() - 400
	_verifier(rendu >= 300 and rendu < 315, "30 %% de la vie rendus (%d sur 1000)" % rendu)
	var paye: int = mana - _combat.stats.mana_courante  # il en regagne un peu pendant la seconde
	_verifier(paye > 40 and paye <= 60 and _combat.recharge_restante("soin") > 44.0, "60 de mana (%d), 45 s d'attente" % paye)
	_au_journal("soin : 300 de vie")

	await _nouveau()
	_donnees.personnage.definir_pv(400)
	mana = _combat.stats.mana_courante
	_combat.lancer("soin")
	await _secondes(0.4)
	Input.action_press("avancer")
	await _images(3)
	Input.action_release("avancer")
	await _secondes(1.0)
	_verifier(_donnees.personnage.obtenir_pv() < 420 and _combat.stats.mana_courante >= mana and _combat.recharge_restante("soin") == 0.0,
		"bouger l'annule, sans rien payer")

	await _nouveau()
	_donnees.personnage.definir_pv(900)
	_combat.lancer("soin")
	await _secondes(1.1)
	_verifier(_donnees.personnage.obtenir_pv() == 1000, "jamais plus que la vie entière")


# --- Rien ne reste ---------------------------------------------------------------------

func _rien_ne_reste() -> void:
	print("-- Rien ne reste --")
	await _nouveau()
	await _secondes(3.0)
	var avant := get_node_count()
	_permettre(["retour"])
	_donnees.personnage.definir_pv(500)
	for id: String in SORTS.values():
		_combat._recharges.clear()
		_donnees.personnage.restaurer_tout()
		_donnees.personnage.definir_pv(500)
		_combat.lancer(id)
		await _secondes(1.3)
	_combat.recevoir_degats(10)
	await _secondes(5.0)
	_verifier(get_node_count() <= avant, "tous les effets se sont retirés (%d nœuds, puis %d)" % [avant, get_node_count()])

	_combat._recharges.clear()
	_combat.lancer("bouclier_mage")
	_verifier(_donnees.personnage.protege, "bouclier levé")
	_scene.free()
	_verifier(not _donnees.personnage.protege, "carte quittée : la protection ne suit pas le héros")


## Ce que coûte ce sort au héros, ici et maintenant (mana_des_sorts.gd).
func _prix(id: String) -> int:
	var joueur := root.get_node("Joueur")
	return joueur.personnage.presser(joueur.capacite(id))["cout_mana"]
