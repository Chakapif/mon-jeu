extends SceneTree
## =============================================================================
## test_loup_compagnon.gd — On sauve un loup, il suit, il mord, il tombe, on le soigne
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_loup_compagnon.gd
## Les autres cartes, le sauvetage, la suite du héros, la morsure, les boss, la chute,
## la sauvegarde, la mort du héros et le journal. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Loup := preload("res://scripts/loup.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Calques := preload("res://scripts/calques.gd")
const FICHIER := "user://test_loup.json"

var _echecs := 0
var _auto: Node
var _moi: Node
var _corps: CharacterBody3D
var _carte: Node3D       # loup_de_la_carte.gd
var _debug: Node
var _journal: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_moi = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_loup.cfg"
	_nettoyer()
	_ouvrir_le_journal()
	_tester_la_partie()
	await _tester_les_autres_cartes()
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	await _tester_le_sauvetage()
	await _tester_la_suite()
	await _tester_la_morsure()
	await _tester_l_attente()
	await _tester_la_chute()
	await _tester_la_mort_du_heros()
	_tester_le_journal()
	_fermer_le_journal()
	_nettoyer()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- La partie enregistrée ----------------------------------------------------

func _tester_la_partie() -> void:
	print("-- La partie --")
	_moi.reinitialiser()
	_verifier(not _moi.vers_dictionnaire().has("compagnon"), "sans loup, la partie s'écrit comme avant")
	_moi.compagnon = {"sorte": "loup", "vie": 0.5, "couche": true, "lieu": [1.0, 2.0, 3.0]}
	var ecrit = JSON.parse_string(JSON.stringify(_moi.vers_dictionnaire()))
	_moi.compagnon = {}
	_moi.charger_dictionnaire(ecrit)
	_verifier(_moi.compagnon == {"sorte": "loup", "vie": 0.5, "couche": true, "lieu": [1.0, 2.0, 3.0]}, "relu : %s" % [_moi.compagnon])
	var bizarres := [null, 3, {}, {"sorte": "chat"}, {"sorte": "loup", "vie": "x", "lieu": [1]}]
	var lus := bizarres.map(func(lu) -> Dictionary: return Joueur._compagnon_lu(lu))
	_verifier(lus == [{}, {}, {}, {}, {"sorte": "loup", "vie": 1.0, "couche": false}], "un champ abîmé ne gêne pas : %s" % [lus])
	_moi.reinitialiser()
	_verifier(_moi.compagnon.is_empty(), "un héros neuf n'a pas de loup")


func _tester_les_autres_cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		await _pas(40)
		_verifier(not Catalogue.systeme_actif("loup_compagnon") and get_nodes_in_group("loup").is_empty()
			and get_nodes_in_group("loup_de_la_carte").is_empty(), "carte « %s » : aucun loup" % carte)


# --- La carte d'essai ---------------------------------------------------------

# Juste après la mort, l'écran noir n'est pas encore là : la vieille carte ne compte pas.
func _il_revient() -> bool:
	var retour := current_scene.get_node_or_null("Player/RetourAuSpawn")
	return get_first_node_in_group("ecran_mort") != null or retour == null or retour.en_cours()


func _attendre_la_carte() -> void:
	for i in 2000:
		await physics_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10 \
				and not get_nodes_in_group("loup").is_empty() and not _il_revient():
			break
	_carte = get_first_node_in_group("loup_de_la_carte")
	_corps = current_scene.get_node("Player")
	_corps.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		if not ennemi in _carte.gardiens:
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _pas(5)


func _aller(ou: Vector3) -> void:
	_corps.global_position = _carte._navigation.point_praticable(ou) + Vector3.UP * 0.2
	_corps.velocity = Vector3.ZERO
	await _pas(5)


func _tester_le_sauvetage() -> void:
	print("-- Le sauver --")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	var loup: CharacterBody3D = _carte.loup
	_verifier(loup.etat == Loup.Etat.BLESSE and _carte.gardiens.size() == 3, "un loup couché, trois squelettes autour")
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	_verifier(_carte._navigation.mene_a(depart, loup.global_position), "un chemin y mène : %s, à %.0f m du départ" % [
		loup.global_position.snappedf(0.1), loup.global_position.distance_to(depart)])
	var autres := get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return not e in _carte.gardiens and e.global_position.distance_to(loup.global_position) < 18.0)
	_verifier(autres.is_empty(), "aucun autre ennemi à moins de 18 m : %d" % autres.size())
	_moi.personnage.definir_niveau(20)
	_moi.personnage.restaurer_tout()
	_moi.personnage.invulnerable = true
	await _aller(loup.global_position + Vector3(0, 0, 2))
	_verifier(loup.a_portee() and loup._invite.visible and "Clic droit" in loup._invite.text, "« %s »" % loup._invite.text)
	_moi.inventaire.ajouter("potion_vie", 2)
	loup.clic_droit()
	_verifier(loup.etat == Loup.Etat.BLESSE and _moi.inventaire.compter("potion_vie") == 2, "gardé, on ne peut pas le soigner")
	for gardien in _carte.gardiens:
		Explosion.blesser(gardien, 100000000)
	await _pas(5)
	var potions: int = _moi.inventaire.compter("potion_vie")
	_moi.inventaire.retirer("potion_vie", potions)
	loup.clic_droit()
	_verifier(loup.etat == Loup.Etat.BLESSE, "sans potion, il reste couché")
	_moi.inventaire.ajouter("potion_vie", 2)
	loup.clic_droit()
	await _pas(3)
	_verifier(loup.debout() and _moi.inventaire.compter("potion_vie") == 1 and _moi.compagnon["sorte"] == "loup",
		"une potion, une seule, et il se relève")
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	_verifier(ecrit["partie"]["joueur"].get("compagnon", {}).get("sorte") == "loup", "il est dans la partie enregistrée")


func _tester_la_suite() -> void:
	print("-- Il suit --")
	var loup: CharacterBody3D = _carte.loup
	_verifier(loup.collision_layer == 0, "rien ne bute sur lui : ni héros, ni ennemi, ni caméra")
	var debut := _corps.global_position
	for pas in 5:
		await _aller(debut + Vector3(0, 0, -6.0 * (pas + 1)))
		await _pas(45)
	await _pas(120)
	var loin := loup.global_position.distance_to(_corps.global_position)
	_verifier(loin < 5.0, "30 m plus loin, il est à %.1f m" % loin)
	_verifier(not loup._gene_la_vue(), "il n'est pas entre la caméra et le héros")
	await _aller(Vector3(80, 0, 40))  # au sud du château : du plat, sans rocher ni mur à côté
	# Lui, de l'autre côté du départ : trop loin pour courir, il réapparaît derrière le héros.
	loup.global_position = _carte._navigation.point_praticable(Vector3(-20, 0, -20))
	await _pas(420)
	loin = loup.global_position.distance_to(_corps.global_position)
	_verifier(loin < 14.0, "héros parti d'un coup au loin : il le rejoint, à %.1f m" % loin)


func _appeler(id: String, ou: Vector3) -> CharacterBody3D:
	var ennemi := Apparition.creer(id)
	ennemi.position = _carte._navigation.point_praticable(ou) + Vector3.UP * 0.05
	current_scene.add_child(ennemi)
	return ennemi


func _tester_la_morsure() -> void:
	print("-- Il mord --")
	var loup: CharacterBody3D = _carte.loup
	var ciblage := _corps.get_node("Ciblage")
	var ennemi := _appeler("squelette_guerrier", _corps.global_position + Vector3(0, 0, 5))
	await _pas(3)
	ennemi.personnage.definir_pv_max(1000000)
	ennemi.personnage.definir_pv(1000000)
	ciblage.choisir(null)
	await _pas(90)
	var menace: bool = ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE, ennemi.Etat.TOUCHE]
	_verifier(loup.cible == (ennemi if menace else null),
		"sans cible choisie : %s" % ("il mord celui qui menace le héros" if menace else "il laisse l'ennemi tranquille"))
	ciblage.choisir(ennemi)
	await _pas(2)
	_verifier(loup.cible == ennemi, "la cible du héros, dès qu'elle est désignée")
	var morsures := []
	loup.a_mordu.connect(func(_c: Node3D, degats: int) -> void: morsures.append(degats))
	var ralenti := [false]
	for i in 60 * 12:
		await physics_frame
		loup.vie = 1.0
		ralenti[0] = ralenti[0] or loup._retient_dans > 0.0
	var regle: Dictionary = Loup.reglages()["morsure"]
	var attendues := 12.0 / float(regle["recharge_s"])
	_verifier(morsures.size() >= roundi(attendues * 0.6) and morsures.size() <= ceili(attendues) + 1,
		"%d morsures en 12 s, une toutes les %.1f s (la proie finit à l'état %d)" % [morsures.size(), regle["recharge_s"], ennemi.etat])
	_verifier(ralenti[0], "il retient sa proie")
	var part: float = (morsures[0] if not morsures.is_empty() else 0.0) / float(_moi.attaque_automatique())
	var voulue := float(regle["part_de_l_attaque"])
	_verifier(absf(part - voulue) < 0.05 + 1.0 / _moi.attaque_automatique(),
		"une morsure vaut %.0f %% de l'attaque du héros (%d), %.0f %% voulus" % [part * 100.0, _moi.attaque_automatique(), voulue * 100.0])
	ennemi.queue_free()
	await _pas(5)
	_verifier(loup.cible == null and loup.etat != Loup.Etat.MORD, "l'ennemi disparu, il revient au héros")


func _tester_l_attente() -> void:
	print("-- Il attend --")
	var loup: CharacterBody3D = _carte.loup
	var barre := CanvasLayer.new()
	barre.add_to_group("barres_boss")
	current_scene.add_child(barre)
	var ici := loup.global_position
	var ennemi := _appeler("squelette_guerrier", _corps.global_position + Vector3(0, 0, 4))
	_corps.get_node("Ciblage").choisir(ennemi)
	await _pas(120)
	_verifier(loup.etat == Loup.Etat.ATTEND and loup.global_position.distance_to(ici) < 1.0, "un boss se bat : il s'assied et n'aide pas")
	barre.free()
	ennemi.queue_free()
	await _pas(5)
	_verifier(loup.etat != Loup.Etat.ATTEND, "le boss parti, il se relève")
	for boss in get_nodes_in_group("boss"):
		_verifier(not loup._peut_mordre(boss), "il ne mord pas %s" % boss.name)


func _tester_la_chute() -> void:
	print("-- Il tombe --")
	var loup: CharacterBody3D = _carte.loup
	var ennemi := _appeler("squelette_guerrier", _corps.global_position + Vector3(0, 0, 4))
	await _pas(3)
	ennemi.personnage.definir_pv_max(1000000)
	ennemi.personnage.definir_pv(1000000)
	_corps.get_node("Ciblage").choisir(ennemi)
	loup.vie = 0.05
	for i in 60 * 20:
		await physics_frame
		if loup.cible == ennemi and loup.global_position.distance_to(ennemi.global_position) < 2.2:
			ennemi.modele_racine.look_at(2.0 * ennemi.modele_racine.global_position - loup.global_position * Vector3(1, 0, 1)
				- Vector3(0, ennemi.modele_racine.global_position.y, 0))
			ennemi.coup_donne.emit()
		if not loup.debout():
			break
	_verifier(loup.etat == Loup.Etat.TOMBE and _moi.compagnon["couche"], "touché une fois de trop, il reste couché")
	ennemi.queue_free()
	await _pas(5)
	var ou := loup.global_position
	_moi.personnage.invulnerable = false
	_auto.demander_sauvegarde()
	await _pas(5)
	change_scene_to_file(Cartes.ACCUEIL)
	await _pas(20)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	loup = _carte.loup
	_verifier(loup.etat == Loup.Etat.TOMBE and loup.global_position.distance_to(ou) < 2.0 and _carte.gardiens.is_empty(),
		"jeu rouvert : il est couché au même endroit, sans gardiens")
	await _aller(ou + Vector3(0, 0, 1.5))
	_moi.inventaire.ajouter("potion_vie", 1)
	loup.clic_droit()
	await _pas(3)
	_verifier(loup.debout() and loup.vie == 1.0, "une potion le relève")


func _tester_la_mort_du_heros() -> void:
	print("-- Le héros meurt --")
	_moi.personnage.definir_pv(0)
	await _pas(5)
	await _attendre_la_carte()
	_verifier(_moi.compagnon.is_empty() and _carte.loup.etat == Loup.Etat.BLESSE and _carte.gardiens.size() == 3,
		"le loup est perdu avec le reste ; un autre attend d'être sauvé")
	var dit: String = load("res://scripts/commandes_terminal.gd").executer("/loup")
	await _pas(3)
	_verifier("suit" in dit and _carte.loup.debout() and get_nodes_in_group("loup").size() == 1, "« /loup » : %s" % dit)


# --- Le journal ---------------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_le_journal() -> void:
	print("-- Le journal --")
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for attendu: String in ["blessé en", "soin refusé", "sauvé avec potion_vie", "rejoint le héros", "mord et retient", "morsure : ",
			"tombé en", "retrouvé en", "soigné avec potion_vie"]:
		_verifier("[loup] " + attendu in texte, "écrit : « %s »" % attendu)
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/fiches_essais/loup_compagnon.json"))
	_verifier(RegEx.create_from_string(fiche["trace"]).search(texte) != null, "la trace de la fiche d'essai est là")


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)


func _nettoyer() -> void:
	for fichier: String in [FICHIER, FICHIER + ".precedent", FICHIER + ".tmp", _auto.chemin_carnet]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
