extends SceneTree
## =============================================================================
## test_oeuf_dragon.gd — L'œuf laissé par le dragon, un peu de feu, puis la monture
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_oeuf_dragon.gd
## Les autres cartes, la partie, l'œuf, le feu, la croissance, le vol, le souffle, les
## îles fermées, les boss, la mort du héros et le journal. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Allie := preload("res://scripts/dragon_allie.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Calques := preload("res://scripts/calques.gd")
const FICHIER := "user://test_oeuf.json"

var _echecs := 0
var _auto: Node
var _moi: Node
var _corps: CharacterBody3D
var _vol: Node3D
var _carte: Node3D       # oeuf_de_la_carte.gd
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
	_auto.chemin_carnet = "user://test_oeuf.cfg"
	_nettoyer()
	_ouvrir_le_journal()
	_tester_la_partie()
	await _tester_les_autres_cartes()
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	await _tester_l_oeuf_trouve()
	await _tester_le_feu()
	await _tester_la_croissance()
	await _tester_le_vol()
	await _tester_le_souffle()
	await _tester_les_iles()
	await _tester_les_boss()
	await _tester_le_combat_final()
	await _tester_f_et_parler()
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
	_verifier(not _moi.vers_dictionnaire().has("dragon"), "sans œuf, la partie s'écrit comme avant")
	_moi.dragon = {"etape": "couve", "reste_s": 12.5, "feu": 1.0}
	var ecrit = JSON.parse_string(JSON.stringify(_moi.vers_dictionnaire()))
	_moi.dragon = {}
	_moi.charger_dictionnaire(ecrit)
	_verifier(_moi.dragon == {"etape": "couve", "reste_s": 12.5, "feu": 1.0}, "relu : %s" % [_moi.dragon])
	var bizarres := [null, 3, {}, {"etape": "œuf dur"}, {"etape": "petit", "reste_s": "x"}, {"etape": "couve", "reste_s": -4.0}]
	var lus := bizarres.map(func(lu) -> Dictionary: return Joueur._dragon_lu(lu))
	_verifier(lus == [{}, {}, {}, {}, {"etape": "petit"}, {"etape": "couve"}], "un champ abîmé ne gêne pas : %s" % [lus])
	_moi.reinitialiser()
	_verifier(_moi.dragon.is_empty(), "un héros neuf n'a pas de dragon")


func _tester_les_autres_cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		await _pas(40)
		_verifier(not Catalogue.systeme_actif("oeuf_dragon") and get_nodes_in_group("oeuf_de_la_carte").is_empty()
			and get_nodes_in_group("feux").is_empty() and get_nodes_in_group("dragon_allie").is_empty(),
			"carte « %s » : ni œuf, ni feu, ni dragon allié" % carte)


# --- La carte d'essai ---------------------------------------------------------

# Juste après la mort, l'écran noir n'est pas encore là : la vieille carte ne compte pas.
func _il_revient() -> bool:
	var retour := current_scene.get_node_or_null("Player/RetourAuSpawn")
	return get_first_node_in_group("ecran_mort") != null or retour == null or retour.en_cours()


func _attendre_la_carte() -> void:
	for i in 2000:
		await physics_frame
		_carte = get_first_node_in_group("oeuf_de_la_carte")
		if i > 10 and current_scene != null and current_scene.is_node_ready() and _carte != null and _carte._pret \
				and not _il_revient():
			break
	_corps = current_scene.get_node("Player")
	_vol = _corps.get_node("VolPlane")
	_corps.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _pas(5)


func _aller(ou: Vector3) -> void:
	_corps.global_position = _carte._au_sol(ou) + Vector3.UP * 0.2
	_corps.velocity = Vector3.ZERO
	await _pas(10)


func _cliquer() -> bool:
	return _carte._prise.clic_droit()


func _tester_l_oeuf_trouve() -> void:
	print("-- L'œuf --")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	_moi.personnage.definir_niveau(20)
	_moi.personnage.restaurer_tout()
	_moi.personnage.invulnerable = true
	_verifier(_carte.oeuf == null and _carte.dragon == null, "au début, ni œuf ni dragon")
	_verifier(_carte.feux.size() == 2, "deux feux de camp")
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	for feu: Node3D in _carte.feux:
		_verifier(_carte._navigation.mene_a(depart, _carte._devant_le_feu(feu)), "un chemin mène au feu %s" % feu.global_position.snappedf(0.1))
		var vu := PhysicsRayQueryParameters3D.create(feu.global_position + Vector3.UP, feu.global_position + Vector3.DOWN * 5.0, Calques.DECOR)
		var sol := feu.get_world_3d().direct_space_state.intersect_ray(vu)
		var ecart: float = feu.global_position.y - sol["position"].y if not sol.is_empty() else INF
		_verifier(absf(ecart) < 0.15, "ce feu est posé sur le sol (%.2f m au-dessus)" % ecart)
	var combats := get_nodes_in_group("dragon_combat")
	_verifier(combats.size() == 1 and combats[0].dragon_tue.get_connections().any(func(c: Dictionary) -> bool:
		return c["callable"].get_object() == _carte), "l'œuf attend la mort du dragon volant")
	combats[0]._sol_chute = _carte._au_sol(depart + Vector3(12, 0, 0))
	_carte._sur_dragon_tue(combats[0])
	await _pas(int(float(combats[0].reglages["chute_s"]) * 60.0) + 40)
	# Il a son nid au sommet des îles (test_nid_de_l_oeuf.gd) : celui-ci est posé pour la suite de l'essai.
	_verifier(not is_instance_valid(_carte.oeuf), "le dragon vaincu ne laisse pas d'œuf où il tombe : il a son nid")
	_carte.laisser(combats[0]._sol_chute)
	_verifier(_carte._navigation.mene_a(depart, _carte.oeuf.global_position), "on peut l'atteindre à pied")
	await _aller(_carte.oeuf.global_position + Vector3(0, 0, 20))
	_verifier(not _cliquer() and _moi.dragon.is_empty(), "de loin, on ne le prend pas")
	await _aller(_carte.oeuf.global_position + Vector3(0, 0, 2))
	_verifier(_carte._prise._invite.visible and "Clic droit" in _carte._prise._invite.text, "« %s »" % _carte._prise._invite.text)
	_verifier(_cliquer(), "de près, on le prend")
	await _pas(3)
	_verifier(_moi.dragon.get("etape") == "porte" and not is_instance_valid(_carte.oeuf), "il est avec le héros")
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	_verifier(ecrit["partie"]["joueur"].get("dragon", {}).get("etape") == "porte", "il est dans la partie enregistrée")


func _tester_le_feu() -> void:
	print("-- Le feu --")
	await _aller(_carte.feux[0].global_position + Vector3(0, 0, 12))
	_verifier(not _cliquer(), "loin du feu, on ne le pose pas")
	await _aller(_carte.feux[0].global_position + Vector3(0, 0, 2.4))
	_verifier(_cliquer() and _moi.dragon["etape"] == "couve", "clic droit devant le feu : il y est posé")
	_verifier(float(_moi.dragon["reste_s"]) == 15.0, "quinze secondes")
	await _pas(5)
	var ou: Vector3 = _carte.oeuf.global_position
	var au_feu := ou.distance_to(_carte.feux[0].global_position)
	_verifier(au_feu > 0.8 and au_feu < 2.5, "à %.1f m des flammes" % au_feu)
	await _pas(60 * 6)
	_verifier(absf(float(_moi.dragon["reste_s"]) - 9.0) < 1.0 and _carte.oeuf.chaleur > 0.3, "6 s plus tard : encore %.0f s, il rougeoie" % _moi.dragon["reste_s"])
	_auto.demander_sauvegarde()
	await _pas(5)
	change_scene_to_file(Cartes.ACCUEIL)
	await _pas(20)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	_verifier(_moi.dragon.get("etape") == "couve" and float(_moi.dragon["reste_s"]) < 10.0 and _carte.oeuf.global_position.distance_to(ou) < 0.5,
		"jeu rouvert : l'œuf est au même feu, encore %.0f s" % float(_moi.dragon.get("reste_s", -1.0)))
	_moi.personnage.invulnerable = true
	_moi.dragon["reste_s"] = 1.0
	await _pas(90)
	_verifier(_moi.dragon["etape"] == "petit" and is_instance_valid(_carte.dragon), "le temps passé, il éclot")


func _tester_la_croissance() -> void:
	print("-- Il grandit --")
	var dragon: Node3D = _carte.dragon
	var petit: float = dragon.envergure()
	_verifier(petit < 3.0 and not dragon.est_grand(), "né avec %.1f m d'une aile à l'autre" % petit)
	_verifier(not dragon.monter(), "trop petit pour porter le héros")
	_verifier(dragon.find_children("*", "CollisionShape3D", true, false).all(func(f: CollisionShape3D) -> bool:
		return f.get_parent() is Area3D), "il ne bloque personne, ni la caméra")
	await _aller(_corps.global_position + Vector3(0, 0, 15))
	await _pas(240)
	var loin := dragon.global_position.distance_to(_corps.global_position)
	_verifier(loin < 6.0, "il suit le héros, à %.1f m" % loin)
	_moi.dragon["reste_s"] = float(dragon.reglages()["grandit"]["dure_s"]) / 2.0
	await _pas(5)
	_verifier(dragon.envergure() > petit + 2.0 and dragon.envergure() < 9.0, "à mi-chemin : %.1f m" % dragon.envergure())
	_moi.dragon["reste_s"] = 0.05
	await _pas(10)
	_verifier(dragon.est_grand() and _moi.dragon == {"etape": "grand"}, "le temps passé, il est grand : %.0f m" % dragon.envergure())
	_verifier(dragon.reglages()["modele"]["scene"] == load("res://scripts/dragon.gd").MODELES["vorndrak"]["scene"],
		"il a le corps du dragon vaincu")
	# Un modèle qui sait se tenir au sol : le héros s'arrête, il se pose ; il repart, il décolle.
	var gestes: Dictionary = dragon.reglages()["modele"]["gestes"]
	var avait: Variant = gestes.get("repos")
	if avait == null:
		gestes["repos"] = ["plane", 1.0]
	await _pas(400)
	var haut: float = dragon.global_position.y - _corps.global_position.y
	_verifier(dragon._pose_en != Vector3.INF and dragon._lecteur.assigned_animation == gestes["repos"][0],
		"le héros s'arrête, il se pose, le corps à %.1f m du sol" % haut)
	await _aller(_corps.global_position + Vector3(0, 0, 12))
	_corps.velocity = Vector3(0, 0, 8)
	dragon._choisir_de_se_poser(0.1)
	_verifier(dragon._pose_en == Vector3.INF, "le héros repart, il décolle")
	if avait == null:
		gestes.erase("repos")


func _monter() -> bool:
	var dragon: Node3D = _carte.dragon
	for i in 300:
		await physics_frame
		if dragon.a_portee() and _corps.is_on_floor():
			break
	return dragon.clic_droit()


# D'un côté puis de l'autre, plusieurs battements d'ailes : du dos à ses pieds, l'écart ne change pas.
func _virer(dragon: Node3D) -> void:
	var selle: Array = dragon.reglages()["monte"]["selle_m"]
	var pire := 0.0
	var penche := 0.0
	var bas := INF
	var haut := -INF
	Input.action_press("avancer")
	for cote: String in ["pas_gauche", "pas_droite"]:
		Input.action_press(cote)
		for i in 90:
			await physics_frame
			var dos: Vector3 = dragon._squelette.global_transform * dragon._squelette.get_bone_global_pose(dragon._squelette.find_bone(dragon.reglages()["modele"]["dos"])).origin
			var pieds: Vector3 = dos + dragon._penche.global_basis.orthonormalized() * Vector3(selle[0], selle[1], selle[2])
			pire = maxf(pire, pieds.distance_to(_corps.global_position))
			penche = maxf(penche, absf(dragon._penche.rotation.z))
			bas = minf(bas, dragon._dos().y)
			haut = maxf(haut, dragon._dos().y)
		Input.action_release(cote)
	Input.action_release("avancer")
	_verifier(pire < 0.12, "dans les virages (%.0f°) et les battements (%.2f m), le héros reste assis : %.2f m d'écart au plus" % [rad_to_deg(penche), haut - bas, pire])


func _descendre() -> void:
	Input.action_press("descendre")
	for i in 60 * 12:
		await physics_frame
		if not _vol.actif():
			break
	Input.action_release("descendre")
	for i in 60:  # le dragon est sous lui : il descend encore d'un bon mètre
		await physics_frame
		if _corps.is_on_floor():
			break
	await _pas(10)


func _tester_le_vol() -> void:
	print("-- En selle --")
	var dragon: Node3D = _carte.dragon
	await _aller(current_scene.get_node("SpawnPoint").global_position)
	var sol := _corps.global_position
	_verifier(await _monter() and dragon.en_selle and _vol.actif(), "clic droit : le héros est dessus")
	await _pas(60)
	var monte := _corps.global_position.y - sol.y
	_verifier(monte > 2.0 and monte < 14.0, "il décolle sans être projeté : %.1f m" % monte)
	Input.action_press("sauter")
	await _pas(120)
	Input.action_release("sauter")
	var haut := _corps.global_position.y - sol.y
	_verifier(haut > 15.0, "Espace : il monte, %.0f m" % haut)
	Input.action_press("avancer")
	await _pas(90)
	var ici := _corps.global_position
	await _pas(60)
	Input.action_release("avancer")
	var allure := (_corps.global_position - ici).slide(Vector3.UP).length()
	_verifier(allure > 17.0 and allure < 24.0, "il avance à %.0f m/s" % allure)
	_verifier(_corps.global_position.y > ici.y - 1.0, "sans rien toucher, il garde sa hauteur")
	_verifier(dragon.global_position.distance_to(_corps.global_position) < 3.0, "le héros est sur son dos")
	await _virer(dragon)
	_verifier(_corps.get_node("AnimationPlayer").current_animation == "selle/Sit_Chair_Idle", "assis : %s" % _corps.get_node("AnimationPlayer").current_animation)
	_auto.demander_sauvegarde()
	await _pas(5)
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	_verifier(ecrit["partie"]["position"]["y"] < sol.y + 3.0, "la partie garde le sol, pas le ciel : %s" % [ecrit["partie"]["position"]])
	await _descendre()
	_verifier(not _vol.actif() and not dragon.en_selle and _corps.is_on_floor(), "X jusqu'au sol : pied à terre")
	_verifier(is_zero_approx(_corps.camera_rig.recul_ajoute), "la caméra a repris sa place (recul %.2f m)" % _corps.camera_rig.recul_ajoute)
	_verifier(_corps.find_children("*", "CollisionShape3D", false, false).size() <= 2, "le héros a retrouvé sa taille")


func _appeler(id: String, ou: Vector3) -> CharacterBody3D:
	var ennemi := Apparition.creer(id)
	ennemi.position = _carte._au_sol(ou) + Vector3.UP * 0.05
	current_scene.add_child(ennemi)
	return ennemi


func _tester_le_souffle() -> void:
	print("-- Son souffle --")
	var dragon: Node3D = _carte.dragon
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	await _aller(depart)
	await _monter()
	await _pas(40)
	var ennemi := _appeler("squelette_guerrier", _corps.global_position + _corps.devant() * 9.0)
	await _pas(3)
	ennemi.personnage.definir_pv_max(100000000)
	ennemi.personnage.definir_pv(100000000)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_corps.get_node("Ciblage").choisir(ennemi)
	await _pas(5)
	var combat := _corps.get_node("CombatJoueur")
	var mana: int = _moi.personnage.obtenir_mana() if _moi.personnage.has_method("obtenir_mana") else 0
	_verifier(combat.lancer_case(0), "une touche de sort : le dragon souffle")
	_verifier(not combat.lancer_case(1), "pas deux fois de suite")
	await _pas(2)
	_verifier(dragon._lecteur.assigned_animation == dragon.reglages()["modele"]["gestes"]["souffle"][0], "il ouvre la gueule")
	_verifier(current_scene.get_node("Hud").barre_sorts.modulate == Color.WHITE, "les cases de sorts restent allumées en selle")
	_verifier(combat._en_cours.is_empty(), "le héros, lui, ne lance rien")
	_verifier(not _moi.personnage.has_method("obtenir_mana") or _moi.personnage.obtenir_mana() >= mana, "ça ne coûte pas de mana")
	await _pas(150)
	_verifier(dragon._lecteur.assigned_animation == dragon.reglages()["modele"]["gestes"]["vol"][0], "puis la referme")
	var regle: Dictionary = Allie.reglages()["souffle"]
	var perdus: int = 100000000 - ennemi.personnage.obtenir_pv()
	var heros: float = dragon.RegleDegats.reglage("budget_par_seconde") * _moi.personnage.degats_portes(100, 0) / 100.0
	var part := perdus / float(regle["recharge_s"]) / heros
	_verifier(perdus > 0, "l'ennemi brûle : %d dégâts" % perdus)
	_verifier(part < 1.3, "pas plus fort que le héros : %.0f %% de ses dégâts" % (part * 100.0))
	ennemi.queue_free()
	await _descendre()


func _tester_les_iles() -> void:
	print("-- Les îles fermées --")
	var iles: Node3D = current_scene.get_node("Essais/IlesVolantes")
	var evenement := current_scene.get_node("Essais/EvenementManche")
	iles.faire_surgir()
	for i in 1200:
		if iles.presentes:
			break
		await physics_frame
	evenement._presenter("iles", true)
	await _pas(5)
	evenement._fermer_le_chemin()
	await _pas(3)
	_verifier(iles.presentes and _vol._iles_fermees(), "la foudre les ferme")
	await _aller(current_scene.get_node("SpawnPoint").global_position)
	await _monter()
	await _pas(40)
	var ile: Vector3 = iles.to_global(iles.centre(0))
	var cote := (_corps.global_position - ile).slide(Vector3.UP).normalized()
	# Posé près d'elle, il fonce dessus.
	_corps.global_position = ile + cote * (float(iles.positions[0].w) + 30.0) + Vector3.UP * 4.0
	_vol._derniere_position = _corps.global_position
	_corps.global_position.y = minf(_corps.global_position.y, float(Allie.reglages()["monte"]["plafond_m"]) - 1.0)
	_vol._derniere_position = _corps.global_position
	_corps.camera_rig.rotation.y = 0.0
	var dedans := false
	for i in 60 * 6:
		var vers := (ile - _corps.global_position).slide(Vector3.UP).normalized()
		_corps.cap = atan2(vers.x, vers.z)
		_carte.dragon._vitesse = vers * 22.0 if i % 20 == 0 else _carte.dragon._vitesse
		await physics_frame
		dedans = dedans or iles.pose_dessus(_corps.global_position, 1.0, 40.0)
	_verifier(not dedans and _vol.actif(), "il fonce dessus : le dragon s'écarte, à %.0f m" % (ile - _corps.global_position).slide(Vector3.UP).length())
	_vol.arreter("test")
	get_first_node_in_group("barriere_des_iles").ouvrir(true)
	await _aller(current_scene.get_node("SpawnPoint").global_position)


func _tester_les_boss() -> void:
	print("-- Les boss --")
	var dragon: Node3D = _carte.dragon
	await _aller(current_scene.get_node("SpawnPoint").global_position)
	await _monter()
	Input.action_press("sauter")
	await _pas(90)
	Input.action_release("sauter")
	var barre := CanvasLayer.new()
	barre.add_to_group("barres_boss")
	current_scene.add_child(barre)
	for i in 60 * 10:
		await physics_frame
		if not _vol.actif():
			break
	_verifier(not _vol.actif() and _corps.is_on_floor(), "un boss se bat : le dragon se pose")
	for i in 120:
		await physics_frame
		if dragon.a_portee():
			break
	_verifier(not dragon.clic_droit() and not _vol.actif(), "et il refuse de repartir")
	barre.free()
	_verifier(await _monter(), "le combat fini, il accepte")
	await _descendre()


# Le duel du combat final n'a pas de barre en haut (ecran_combat.gd). Fabriqué ici : le combat, réduit à
# ce que les autres en lisent, le groupe « boss_final » et en_cours().
func _tester_le_combat_final() -> void:
	print("-- Le combat final --")
	var dragon: Node3D = _carte.dragon
	await _aller(current_scene.get_node("SpawnPoint").global_position)
	await _monter()
	await _pas(90)
	var regle := GDScript.new()
	regle.source_code = "extends Node\nfunc en_cours() -> bool:\n\treturn true\n"
	regle.reload()
	var combat := Node.new()
	combat.set_script(regle)
	combat.add_to_group("boss_final")
	current_scene.add_child(combat)
	for i in 60 * 10:
		await physics_frame
		if not _vol.actif():
			break
	_verifier(not _vol.actif() and _corps.is_on_floor(), "le combat final commence : le dragon se pose")
	if _vol.actif():
		await _descendre()
	await _pas(180)  # il revient à côté du héros
	_verifier(_corps.global_position.distance_to(dragon.global_position) < float(Allie.reglages()["monte"]["portee_m"]), "le dragon est tout près")
	_verifier(not dragon.a_portee() and not dragon._invite.visible, "il ne se propose pas : ni texte, ni F")
	_verifier(dragon._zone.collision_layer == 0, "le clic droit passe à travers lui, vers le boss")
	_verifier(not dragon.clic_droit() and not _vol.actif(), "le héros ne monte pas dessus")
	if _vol.actif():
		await _descendre()
	combat.free()
	_verifier(await _monter(), "le combat fini, il accepte")
	_verifier(dragon._zone.collision_layer == Calques.CLIC_PNJ, "et se clique de nouveau")
	await _descendre()


func _touche_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		await _pas(3)


# F sert aussi à parler. Fabriqué : quelqu'un à qui parler tout près, réduit à ce que le bouton en
# lit (« actions_speciales »). Le bouton, lui, est le vrai.
func _tester_f_et_parler() -> void:
	print("-- F, avec quelqu'un à qui parler --")
	var dragon: Node3D = _carte.dragon
	await _aller(current_scene.get_node("SpawnPoint").global_position)
	var regle := GDScript.new()
	regle.source_code = "extends Node\nvar paroles := 0\nfunc actions_speciales() -> Array:\n\treturn [{\"id\": \"parler_quete\", \"objet\": self, \"texte\": \"parler\", \"faire\": func() -> String:\n\t\tparoles += 1\n\t\treturn \"\"}]\n"
	regle.reload()
	var quelqu_un := Node.new()
	quelqu_un.set_script(regle)
	quelqu_un.add_to_group("actions_speciales")
	current_scene.add_child(quelqu_un)
	var bouton: Node = load("res://scripts/bouton_special.gd").de(_corps)
	for i in 300:
		await physics_frame
		if bouton.action() == "parler_quete" and dragon.a_portee() and _corps.is_on_floor():
			break
	_verifier(bouton.action() == "parler_quete" and dragon.a_portee(), "le bouton « parler » est montré, le dragon est à portée")
	await _touche_f()
	_verifier(quelqu_un.paroles == 1, "F : il parle (%d fois)" % quelqu_un.paroles)
	_verifier(not dragon.en_selle and not _vol.actif(), "et le même appui ne le fait pas monter")
	if _vol.actif():
		await _descendre()
	_verifier(await _monter(), "le clic droit sur le dragon le fait monter, le bouton toujours montré")
	await _pas(60)
	await _touche_f()
	for i in 60 * 6:
		await physics_frame
		if not _vol.actif():
			break
	_verifier(not _vol.actif() and _corps.is_on_floor(), "en selle, F le fait descendre, même près de quelqu'un")
	quelqu_un.free()
	for i in 300:
		await physics_frame
		if bouton.action() == "" and dragon.a_portee() and _corps.is_on_floor():
			break
	await _touche_f()
	_verifier(dragon.en_selle, "personne à qui parler : F le fait monter")
	await _descendre()


func _tester_la_mort_du_heros() -> void:
	print("-- Le héros meurt --")
	_moi.personnage.invulnerable = false
	_moi.personnage.definir_pv(0)
	await _pas(5)
	await _attendre_la_carte()
	await _pas(5)
	_verifier(_moi.dragon.is_empty() and not is_instance_valid(_carte.dragon) and get_nodes_in_group("dragon_allie").is_empty(),
		"le dragon est perdu avec le reste")
	var terminal := load("res://scripts/commandes_terminal.gd")
	var dits: Array[String] = []
	for etape in ["porte", "couve", "petit", "grand"]:
		dits.append(terminal.executer("/oeuf"))
		await _pas(5)
		_verifier(_moi.dragon.get("etape") == etape, "« /oeuf » : %s" % dits[-1])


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
	for attendu: String in ["[œuf de dragon] œuf laissé en", "[œuf de dragon] étape : porte", "[œuf de dragon] étape : couve",
			"[œuf de dragon] couve : encore", "[œuf de dragon] étape : petit", "[œuf de dragon] étape : grand",
			"[dragon allié] monté en", "[dragon allié] descendu en", "[dragon allié] souffle",
			"[dragon allié] écarté des îles fermées", "[dragon allié] refus : un boss se bat"]:
		_verifier(attendu in texte, "écrit : « %s »" % attendu)
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/fiches_essais/oeuf_dragon.json"))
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
