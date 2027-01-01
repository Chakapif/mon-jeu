extends SceneTree
## =============================================================================
## test_retour_sur.gd — Un essai fini ou une carte rechargée ne tue pas le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_retour_sur.gd
##   ... -- sans : la même scène, système éteint. Elle doit être rouge.
## La scène : vie basse, /immortel, en vol avec la longue-vue au-dessus du château,
## /platforme foudre, /phase 0 ; l'éléphant et ses archers près du dernier sol touché.

const Cartes := preload("res://scripts/cartes.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const Immortel := preload("res://scripts/immortel.gd")
const FICHIER := "user://test_retour_sur.json"
const DERNIER_SOL := Vector3(111.6, 0.95, 50.4)
const EN_VOL := Vector3(90.0, 40.0, 0.0)
const VIE := 564

var _echecs := 0
var _auto: Node
var _donnees: Node
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(duree: float) -> void:
	await _images(roundi(duree * Engine.physics_ticks_per_second))


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _perso() -> Personnage:
	return _donnees.personnage


func _abri() -> Node:
	return get_first_node_in_group("retour_sur")


func _combat_final() -> Node:
	return get_first_node_in_group("boss_final")


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_retour_sur"):
			DirAccess.remove_absolute("user://" + fichier)


func _copies(raison := "") -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(f: String) -> bool:
		return f.begins_with("test_retour_sur.json.copie-") and f.ends_with(raison))


func _ouvrir() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _carte_prete(0)


func _carte_prete(avant: int) -> void:
	while current_scene == null or current_scene.get_instance_id() == avant \
			or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"] or not current_scene.is_node_ready():
		await process_frame
	await _images(10)


func _taper(ligne: String) -> void:
	var terminal: Node = root.get_children().filter(func(n: Node) -> bool: return n.get_script() == Terminal)[0]
	terminal.dossier = OS.get_cache_dir().path_join("test_retour_sur_%d" % OS.get_process_id())
	terminal.envoyer(ligne)


func _poser(point: Vector3) -> void:
	_heros().global_position = point
	_heros().velocity = Vector3.ZERO
	_heros().reset_physics_interpolation()


func _depart() -> Vector3:
	return current_scene.get_node("SpawnPoint").global_position


# Pour un témoin rouge : les ennemis les plus proches de [param point] (ou ceux de [param id]),
# vivants ou non, même sous terre, avec leurs groupes.
func _ou_sont_ils(point: Vector3, id: String) -> String:
	var tous := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and (id == "" or e.get("id_pnj") == id))
	tous.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(point) < b.global_position.distance_to(point))
	return " (près de %s : %s)" % [point.snappedf(0.1), ", ".join(tous.slice(0, 4).map(func(e: Node3D) -> String:
		return "%s à %.0f m, vivant %s, %s" % [e.get("id_pnj"), e.global_position.distance_to(point), e.est_vivant(),
			"sous terre" if e.is_in_group("en_coulisses") else "debout"]))]


func _elephant() -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("id_pnj") == "elephant_guerre" and e.est_vivant())


func _lancer() -> void:
	Terminal.fichier_chat = ""
	_auto = root.get_node("Sauvegarde")
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_nettoyer()
	_auto.chemin_carnet = "user://test_retour_sur_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	var sans := "sans" in OS.get_cmdline_user_args()
	Catalogue.choisir_reglages("essai")
	# Éteint au départ : « /platforme foudre » l'allume et recharge la carte, ce que cette
	# scène éprouve. Déjà allumé, rien ne se recharge et on attendrait sans fin.
	Catalogue.forcer_systeme("boss_final", false)
	if sans:
		Catalogue.forcer_systeme("retour_sur", false)
	_donnees.relire_donnees()
	await _ouvrir()
	await _la_scene()
	if not sans:
		await _mort_juste_apres()
		await _place_sure()
		await _arrivee_choisie()
		await _carte_quittee()
		await _ouvrir_pres_d_un_ennemi()
		await _deplacement()
		await _un_geste()
		await _mort_pour_de_vrai()
		await _copies_rondes()
	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_scene() -> void:
	print("\n-- /platforme foudre en vol, vie basse, puis /phase 0 --")
	_perso().gagner_niveaux(59)
	_donnees.inventaire.ajouter("epee")
	_donnees.inventaire.gagner_pieces(777)
	_perso().equipement.equiper_objet("longue_vue", "longue_vue")
	_poser(DERNIER_SOL)
	await _images(3)
	_perso().definir_pv(VIE)
	_taper("/immortel")
	var vol: Node = _heros().get_node("VolMJ")
	vol.allumer(DERNIER_SOL)
	_poser(EN_VOL)
	await _images(3)
	_verifier(vol.actif() and _perso().immortel and _perso().obtenir_niveau() == 60,
		"témoin : en vol, immortel, niveau 60, vie %d" % _perso().obtenir_pv())
	var sac: Dictionary = _donnees.inventaire.vers_dictionnaire().duplicate(true)
	var pieces: int = _donnees.inventaire.pieces
	var avant := current_scene.get_instance_id()
	_taper("/platforme foudre")
	await _carte_prete(avant)
	while not Terminal._a_lancer.is_empty():  # elle part en vrai temps, pas en images
		await process_frame
	await _secondes(1.5)
	_verifier(_combat_final() != null and _combat_final().en_cours() and _combat_final().essai.en_essai,
		"carte rechargée : il est sur la plateforme")
	_verifier(_perso().immortel, "immortel pendant l'essai")
	await _secondes(3.0)
	# La partie d'avant l'essai : presque plus de vie, comme le jour où c'est arrivé.
	_combat_final().essai._donnees["personnage"]["points_de_vie"] = VIE
	_combat_final().essai._donnees["personnage"]["mana"] = 10
	_taper("/phase 0")
	var ici := _heros().global_position
	print("        posé en %s, vie %d sur %d" % [ici.snappedf(0.1), _perso().obtenir_pv(), _perso().obtenir_pv_max()])
	_verifier(_perso().immortel, "/immortel est toujours actif")
	_verifier(_perso().obtenir_pv() == _perso().obtenir_pv_max() and _perso().obtenir_mana() == _perso().obtenir_mana_max(), "vie et mana pleines")
	var elephants := _elephant()
	# Son poste est passé à l'est du château, loin de la gare (essai/elephants_guerre.json) : à 67 m.
	_verifier(not elephants.is_empty() and elephants[0].global_position.distance_to(DERNIER_SOL) < 80.0,
		"témoin : l'éléphant est près du dernier sol touché%s" % _ou_sont_ils(DERNIER_SOL, "elephant_guerre"))
	_verifier(elephants.all(func(e: Node3D) -> bool: return e.global_position.distance_to(ici) >= 25.0), "l'éléphant est à plus de 25 m")
	if _abri() != null:
		var refus: String = _abri().pourquoi_pas_sur(_heros(), ici)
		_verifier(refus == "", "la place est sûre : du sol, pas de mur, aucun ennemi (%s)" % refus)
	await _secondes(0.5)
	_verifier(_heros().is_on_floor() and absf(_heros().global_position.y - ici.y) < 0.6, "il ne tombe pas")
	await _secondes(10.0)
	_verifier(_perso().est_vivant() and _perso().obtenir_niveau() == 60, "dix secondes après : vivant, niveau %d" % _perso().obtenir_niveau())
	var rendu: Dictionary = _donnees.inventaire.vers_dictionnaire()
	_verifier(rendu == sac and _donnees.inventaire.pieces == pieces and _perso().equipement.obtenir("longue_vue") == "longue_vue",
		"toutes ses affaires, la longue-vue à sa place (%s, %d pièces ; avant : %s, %d)" % [rendu, _donnees.inventaire.pieces, sac, pieces])
	_verifier(_copies("essai").size() == 1, "une copie de la partie avant l'essai")
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[sécurité] essai fini, vie") and "immortel" in l)
		and _journal.any(func(l: String) -> bool: return l.begins_with("[sécurité] posé ")), "au journal : vie, immortel, lieu et pourquoi")


# Un essai depuis [param point]. Renvoie où le héros est rendu.
func _essai_depuis(point: Vector3) -> Vector3:
	_poser(point)
	await _images(3)
	_taper("/plateforme feu")
	await _secondes(0.5)
	_taper("/phase 0")
	return _heros().global_position


func _mort_juste_apres() -> void:
	print("\n-- Mourir juste après un essai --")
	_taper("/immortel")
	_verifier(not _perso().immortel and not Immortel.voulu, "témoin : /immortel éteint par le joueur")
	await _essai_depuis(_depart())
	_verifier(not _perso().immortel, "l'essai fini ne le rallume pas")
	var pleine := _perso().obtenir_pv()
	_heros().get_node("CombatJoueur").tuer(true)
	_verifier(_perso().obtenir_pv() == pleine, "un coup mortel dans les cinq secondes : rien")
	await _secondes(6.0)
	var pieces: int = _donnees.inventaire.pieces
	_heros().get_node("CombatJoueur").tuer(true)
	_verifier(not _perso().est_vivant(), "témoin : ensuite, les coups comptent")
	await _secondes(12.0)
	_verifier(_perso().est_vivant() and _perso().obtenir_niveau() == 60 and _donnees.inventaire.pieces == pieces,
		"mort juste après un essai : il revient avec tout, niveau %d" % _perso().obtenir_niveau())


func _place_sure() -> void:
	print("\n-- Sa place d'avant, si elle est sûre --")
	_poser(Vector3(62.0, 0.3, -6.0))
	await _images(10)
	var cour := _heros().global_position
	var refus: String = _abri().pourquoi_pas_sur(_heros(), cour)
	_verifier(refus == "", "témoin : la cour est sûre (%s)" % refus)
	var rendu: Vector3 = await _essai_depuis(cour)
	_verifier(rendu.distance_to(cour) < 1.0, "rendu là où il était : %s" % rendu.snappedf(0.1))
	rendu = await _essai_depuis(EN_VOL)
	_verifier(rendu.y < 3.0 and _abri().pourquoi_pas_sur(_heros(), rendu) == "", "parti de plein ciel : rendu au sol, %s" % rendu.snappedf(0.1))
	_poser(_depart())
	_combat_final().essai.commencer(cour)
	_combat_final().aller_a_la_phase(1)
	await _secondes(0.3)
	_perso().definir_pv(50)
	_combat_final()._demonter.call_deferred()  # comme après l'arme choisie
	await _images(3)
	_verifier(_perso().obtenir_pv() == _perso().obtenir_pv_max() and _perso().repit, "victoire : même retour, vie pleine et protégé")
	_verifier(_heros().global_position.distance_to(cour) < 1.0, "rendu au lieu demandé à commencer()")


# Devant le portail du sorcier, un poste de squelettes était à vingt-cinq mètres : le héros partait à
# l'autre bout de la carte. Une arrivée qu'il a choisie ne se refuse plus. Le poste n'y est plus :
# le test pose un squelette immobile à vingt mètres, comme lui.
func _arrivee_choisie() -> void:
	print("\n-- Une arrivée choisie --")
	var lieu: Node3D = load("res://scripts/lieux/lieu_vivant.gd").trouver(self, "sorcier")
	var devant: Vector3 = lieu.portail.to_global(Vector3(0.0, 0.0, 5.0))
	devant.y = lieu.sol(devant) + 0.1
	var garde: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	garde.id_pnj = "squelette_guerrier"
	garde.position = lieu.portail.to_global(Vector3(0.0, 0.0, 25.0))
	garde.position.y = lieu.sol(garde.position) + 0.2
	current_scene.add_child(garde)
	garde.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(3)
	var refus: String = _abri().pourquoi_pas_sur(_heros(), devant)
	_verifier(refus.begins_with("un ennemi à"), "témoin : devant le portail, %s%s" % [refus, _ou_sont_ils(devant, "")])
	_abri().mettre_a_l_abri(_heros(), devant)
	_verifier(_heros().global_position.distance_to(devant) > 20.0, "témoin : pas choisie, elle est refusée")
	_poser(_depart())
	_combat_final().essai.commencer(devant)
	_combat_final().aller_a_la_phase(1)
	await _secondes(0.3)
	_taper("/phase 0")
	_verifier(_heros().global_position.distance_to(devant) < 1.0 and _perso().repit, "choisie : il y revient, protégé")
	garde.queue_free()
	await _images(3)
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = devant + Vector3(3.0, 0.2, 0.0)
	current_scene.add_child(ennemi)
	await _images(5)
	_abri().mettre_a_l_abri(_heros(), devant, true)
	var ecart := _heros().global_position.distance_to(devant)
	_verifier(ecart > 1.0 and ecart < 7.0, "un ennemi à trois mètres : décalé de %.1f m seulement" % ecart)
	_verifier(_heros().global_position.distance_to(ennemi.global_position) > 7.0, "loin de lui (%.1f m)" % _heros().global_position.distance_to(ennemi.global_position))
	ennemi.queue_free()
	await _images(3)


func _carte_quittee() -> void:
	print("\n-- Carte quittée en plein essai --")
	_taper("/immortel")
	_taper("/plateforme feu")
	await _secondes(0.5)
	_perso().definir_pv(30)
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	await _ouvrir()
	_verifier(_perso().obtenir_niveau() == 60 and _perso().obtenir_pv() == _perso().obtenir_pv_max(),
		"rouverte : niveau %d, vie %d sur %d" % [_perso().obtenir_niveau(), _perso().obtenir_pv(), _perso().obtenir_pv_max()])
	_verifier(_perso().immortel and current_scene.has_node("Hud/Racine/ZoneVitales/SigneImmortel"), "/immortel est remis, son signe aussi")
	_taper("/immortel")


func _ouvrir_pres_d_un_ennemi() -> void:
	print("\n-- Partie rouverte à côté de l'éléphant --")
	_poser(_elephant()[0].global_position + Vector3(-12.0, 0.3, 0.0))
	_auto._sauvegarder_partie()
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	await _ouvrir()
	var elephant: Node3D = _elephant()[0]
	var loin := _heros().global_position.distance_to(elephant.global_position)
	_verifier(loin >= 25.0, "déplacé, à %.0f m de lui" % loin)
	_verifier(_perso().repit and not elephant._joueur_vivant(), "protégé, et l'éléphant ne le vise pas")
	var pv := _perso().obtenir_pv()
	_heros().get_node("CombatJoueur").recevoir_degats(300, true)
	_verifier(_perso().obtenir_pv() == pv, "un coup : rien")
	await _secondes(5.5)
	_verifier(not _perso().repit and elephant._joueur_vivant(), "cinq secondes plus tard : le jeu reprend")
	# Tant que l'écran de chargement cache l'image, le temps ne part pas.
	var voile := Node.new()
	voile.add_to_group("prechauffage")
	root.add_child(voile)
	_abri().proteger("essai du test")
	await _secondes(7.0)
	_verifier(_perso().repit, "image pas encore affichée : toujours protégé")
	voile.free()
	await _secondes(5.5)
	_verifier(not _perso().repit, "puis cinq secondes")


func _deplacement() -> void:
	print("\n-- Déplacé par une commande --")
	_poser(_depart())
	_taper("/etat")
	_verifier(not _perso().repit, "témoin : /etat ne bouge pas le héros, rien")
	_taper("/teleporter gaspard")
	_verifier(_perso().repit, "/teleporter : protégé")
	await _secondes(5.5)


func _un_geste() -> void:
	print("\n-- /geste : le même retour --")
	var gestes: Node = get_first_node_in_group("gestes_boss")
	if gestes == null or not Catalogue.systeme_actif("gestes_boss"):
		print("        gestes_boss n'est pas sur cette carte")
		return
	var cour := _heros().global_position
	_perso().definir_pv(40)
	_taper("/immortel")
	var refus: String = gestes.lancer("bascule")
	_verifier(refus == "" and gestes.en_cours(), "témoin : le geste est lancé (%s)" % refus)
	await _secondes(1.0)
	gestes.arreter("test")
	_verifier(_perso().obtenir_pv() == _perso().obtenir_pv_max() and _perso().immortel and _perso().repit
		and _heros().global_position.distance_to(cour) < 1.0, "vie pleine, immortel, protégé, à sa place")
	_taper("/immortel")
	await _secondes(5.5)
	_abri().proteger("test", true)
	_abri().lever("test")
	_verifier(not _perso().repit and not _abri().mort_gratuite(), "un vrai combat lève la protection")
	var duel := Node.new()
	duel.add_to_group("mort_gratuite")
	current_scene.add_child(duel)
	_verifier(_abri().mort_gratuite(), "un duel du groupe « mort_gratuite » : mourir n'y coûte rien")
	duel.free()
	_verifier(not _abri().mort_gratuite(), "le duel parti, la règle revient")


func _mort_pour_de_vrai() -> void:
	print("\n-- Une vraie mort, loin de tout essai --")
	_abri()._sursis = 0.0
	_auto._sauvegarder_partie()
	var avant := _copies("mort").size()
	_heros().get_node("CombatJoueur").tuer(true)
	await _images(3)
	_verifier(_copies("mort").size() == avant + 1, "une copie avant la mort")
	if _copies("mort").is_empty():
		return
	var copie = JSON.parse_string(FileAccess.get_file_as_string("user://" + _copies("mort").back()))
	var ecrite = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	_verifier(int(copie["partie"]["joueur"]["personnage"]["niveau"]) == 60, "la copie a le niveau d'avant")
	_verifier(int(ecrite["partie"]["joueur"]["personnage"]["niveau"]) == 60 and ecrite["partie"]["joueur"]["histoire"].get("a_refaire") == true,
		"la règle ne change pas : rien n'est perdu, la quête est à refaire")
	await _secondes(12.0)


func _copies_rondes() -> void:
	print("\n-- Les copies --")
	for i in 7:
		_auto.garder_une_copie("essai")
		await _images(2)
	_verifier(_copies().size() == 5, "cinq au plus : %d" % _copies().size())
	var vraie := FileAccess.get_md5(FICHIER)
	DirAccess.make_dir_absolute(FICHIER + ".copie_en_cours")  # la copie ne peut plus s'écrire
	_verifier(_auto.garder_une_copie("essai") == "" and FileAccess.get_md5(FICHIER) == vraie,
		"copie impossible : la vraie sauvegarde n'a pas bougé")
	DirAccess.remove_absolute(FICHIER + ".copie_en_cours")
