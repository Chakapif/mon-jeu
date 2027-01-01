extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_dragons_a_leur_quete.gd — Cethiel et Vorndrak ne viennent pas avant leur quête
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragons_a_leur_quete.gd
## Tant que l'histoire dure, l'horloge du monde ne les amène pas : ni avant la quête 13, ni entre la
## 14 et la fin. À la 13 et à la 14, l'histoire les appelle au lac. L'histoire finie, ils viennent à
## leur heure. Une partie où ils étaient déjà là trop tôt : ils s'en vont, sans rien donner ni casser.
## Le temps du monde est poussé à la main ; les quêtes d'avant sont passées par /histoire.
## Mêmes outils que test_horloge_du_monde.gd. Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const LAC := Vector3(67.0, 1.5, -104.0)
const TROIS_HEURES := 10800.0
const FIN := "fait:fin_eteinte"
const FAITES := 26  # moins : le test s'est arrêté en route

var _venues := []   # ["dragons", "signes" ou "la"]


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _avant_leur_quete()
	await _a_leur_quete(13, "cethiel")
	await _a_leur_quete(14, "vorndrak")
	await _mort_pendant_la_quete()
	await _entre_la_14_et_la_fin()
	await _apres_la_fin()
	await _parties_d_avant()
	_verifier(_nb >= FAITES, "tout a été vérifié : %d sur %d au moins" % [_nb, FAITES])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _evenement() -> Node:
	return get_first_node_in_group("evenement_manche")


func _histoire():
	return Histoire.ici(current_scene).deroulement


func _neuve(quete: int, etape := "") -> void:
	Horloge.imposee = -1
	if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
		await _quitter()
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(CHEMIN + ".precedent")
	root.get_node("Joueur").reinitialiser()
	await _rouvrir()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_histoire().preparer(quete)
	for i in 12:
		if etape == "" or _histoire().etape_en_cours().get("id", "") == etape:
			break
		_histoire().finir_etape(str(_histoire().etape_en_cours().get("id", "")))
	_venues.clear()
	_horloge.signes_commencent.connect(func(id: String, _rang: int) -> void: _venues.append([id, "signes"]))
	_horloge.est_la.connect(func(id: String, _rang: int) -> void: _venues.append([id, "la"]))
	await _secondes(1.0)


func _venues_de(id: String) -> int:
	return _venues.filter(func(v: Array) -> bool: return v[0] == id).size()


# Trois heures de jeu, le héros au loin : ce que l'horloge amène.
func _trois_heures(quand: String) -> void:
	_placer(LOIN)
	var passe := 0.0
	while passe < TROIS_HEURES:
		_horloge.avancer(0.5)
		passe += 0.5
		if int(passe * 2.0) % 1200 == 0:
			await _secondes(0.1)
	await _secondes(1.0)
	_verifier(_venues_de("dragons") == 0, "%s, trois heures d'horloge : ni dragon, ni signe (%d)" % [quand, _venues_de("dragons")])
	_verifier(_venues_de("vagues") >= 8, "%s : les vagues viennent toujours (%d signes et venues)" % [quand, _venues_de("vagues")])
	_verifier(not _evenement().est_la_manche() and _evenement()._ciel._part < 0.1, "%s : le ciel reste clair" % quand)


func _avant_leur_quete() -> void:
	print("\n-- Avant la quête 13 --")
	await _neuve(1)
	await _trois_heures("à la quête 1")
	_verifier(not _evenement()._acteur("iles").is_visible_in_tree(), "les îles ne montent pas")
	await _neuve(10)
	await _trois_heures("à la quête 10")


func _au_lac(secondes := 30.0) -> bool:
	_placer(LAC)
	Horloge.imposee = 1
	for i in int(secondes * 2.0):
		if _horloge.etat("dragons") != Horloge.ATTENTE:
			break
		await _secondes(0.5)
	Horloge.imposee = -1
	return _horloge.etat("dragons") != Horloge.ATTENTE


func _a_leur_quete(numero: int, etape: String) -> void:
	print("\n-- Quête %d --" % numero)
	await _neuve(numero, etape)
	_verifier(_histoire().etape_en_cours().get("id", "") == etape, "l'étape « %s »" % etape)
	_verifier(await _au_lac(), "le héros au lac : l'histoire les appelle")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	await _secondes(1.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA and _evenement().est_la_manche(), "ils sont là")


# Suite de la quête 14 : ils sont là, le héros meurt, puis revient au lac.
func _mort_pendant_la_quete() -> void:
	print("\n-- Le héros meurt pendant la quête 14 --")
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(0)
	_verifier(not _joueur.personnage.est_vivant(), "le héros est bien mort")
	for i in 60 * 20:
		await physics_frame
	_joueur.personnage.immortel = true
	_joueur.personnage.restaurer_tout()
	_verifier(await _au_lac(40.0), "revenu au lac, ils y sont encore, ou l'histoire les rappelle")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	await _secondes(1.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA and _evenement().est_la_manche(), "ils sont là de nouveau")


func _entre_la_14_et_la_fin() -> void:
	print("\n-- Entre la quête 14 et la fin --")
	await _neuve(15)
	await _trois_heures("à la quête 15")


func _apres_la_fin() -> void:
	print("\n-- L'histoire finie --")
	_joueur.histoire.noter(FIN)
	_venues.clear()
	var passe := 0.0
	while passe < 8000.0 and _horloge.etat("dragons") != Horloge.LA:
		_horloge.avancer(0.5)
		passe += 0.5
		# L'étoile d'après la fin tombe et s'éteint en temps réel : poussée d'un coup, l'horloge l'attendrait.
		if _horloge.etat("etoiles") == Horloge.LA and _horloge.depuis("etoiles") > float(_horloge.reglages["evenements"]["etoiles"]["reste_s"]):
			_horloge.finir("etoiles")
	await _secondes(1.0)
	_verifier(_venues.has(["dragons", "signes"]) and _horloge.etat("dragons") == Horloge.LA, "ils reviennent à leur heure, avec leurs signes (%.0f s après ; venues : %s)" % [
		passe, _venues.map(func(v: Array) -> String: return v[0]).slice(-6)])
	_verifier(_evenement().est_la_manche(), "Cethiel et Vorndrak sont au rendez-vous")
	_verifier(passe > 600.0, "pas dans la minute qui suit la fin")


# Écrite avant cette règle : les dragons venus à leur heure, trop tôt.
func _parties_d_avant() -> void:
	print("\n-- Parties où ils étaient là trop tôt --")
	for etat: String in [Horloge.SIGNES, Horloge.LA]:
		await _neuve(5)
		var temps := float(_horloge.memoire["temps_s"])
		_horloge.memoire["evenements"]["dragons"] = {"etat": etat, "rang": 1, "depuis_s": temps, "quand_s": temps + (100.0 if etat == Horloge.SIGNES else 0.0),
			"garde": {"manche": 10, "etat": {"etape": 1}, "acquis": {}} if etat == Horloge.LA else {}}
		var pieces: int = _joueur.inventaire.pieces
		var chateau := ChateauFrappe.bilan(self)
		await _quitter()
		await _rouvrir()
		await _secondes(3.0)
		_verifier(_horloge.etat("dragons") == Horloge.ATTENTE and not _evenement().est_la_manche(), "« %s » à la quête 5, rouverte : ils s'en vont" % etat)
		_verifier(_joueur.inventaire.pieces == pieces and ChateauFrappe.bilan(self) == chateau and _evenement()._ciel._part < 0.6,
			"rien de donné, rien de cassé, le ciel se rend")
