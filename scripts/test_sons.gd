extends SceneTree
## =============================================================================
## test_sons.gd — Vérifie la musique et les bruitages dans la vraie scène
## =============================================================================
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_sons.gd
##
## La logique est vérifiée avec des sons factices (un par évènement), pour ne
## pas dépendre des fichiers choisis ; ceux-ci sont vérifiés à part. Code de
## sortie 1 si un test échoue.

const REGLAGES := "user://test_sons_reglages.cfg"
const BOUCLES := ["musique_exploration", "musique_combat", "ambiance_foret", "ambiance_eau",
	"cascade_boucle"]

var _sons: Node
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemi: CharacterBody3D
var _table: Dictionary  # la vraie, lue dans sons.json
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des sons ===")
	_sons = root.get_node("Sons")
	DirAccess.remove_absolute(REGLAGES)
	_sons.chemin_reglages = REGLAGES
	_sons.charger_reglages()
	_table = {"reglages": _sons.reglages, "evenements": _sons.evenements}
	_tester_la_table()
	await _tester_les_capacites_pour_de_vrai()
	_utiliser_les_sons_factices()
	await _charger()
	await _tester_bus_et_evenements()
	await _tester_fichier_absent()
	await _tester_mouvement()
	await _tester_vent()
	await _tester_capacites()
	await _tester_ennemis_et_joueur()
	await _tester_interface()
	await _tester_musique()
	await _tester_ambiance()
	await _tester_squelettes_en_jeu()
	await _tester_coupure_et_reglages()
	await _tester_nombre_de_lecteurs()
	_mesurer_le_cout()
	DirAccess.remove_absolute(REGLAGES)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


## Chaque évènement de la table a au moins un fichier, et tous se chargent.
func _tester_la_table() -> void:
	var sans_fichier := []
	var introuvables := []
	var declares := 0
	for evenement in _table["evenements"]:
		var fichiers: Array = _table["evenements"][evenement].get("fichiers", [])
		if fichiers.is_empty():
			sans_fichier.append(evenement)
		for chemin in fichiers:
			declares += 1
			if not (ResourceLoader.exists(chemin) and load(chemin) is AudioStream):
				introuvables.append(chemin)
	_verifier(sans_fichier.is_empty(), "%d évènements, sans fichier : %s" % [
		_table["evenements"].size(), sans_fichier])
	# Tant que les fichiers ne sont pas dans le dépôt, on le dit sans échouer.
	# Dès que l'un des deux dossiers existe, il les faut tous.
	if not DirAccess.dir_exists_absolute("res://assets/sons") \
			and not DirAccess.dir_exists_absolute("res://assets/musiques"):
		print("[ATTENTE] assets/sons et assets/musiques absents : %d fichiers non vérifiés" % declares)
	else:
		_verifier(introuvables.is_empty(), "%d fichiers déclarés, introuvables : %s" % [
			declares, introuvables])
	for capacite in Catalogue.lister_capacites():
		var nom: String = capacite.get("son", capacite["id"])
		_verifier(_table["evenements"].has(nom), "la capacité %s a un évènement" % capacite["id"])


## Avec la vraie table et les vrais fichiers : chaque capacité lancée dans la
## scène doit faire entendre quelque chose. Une capacité ajoutée sans son, ou
## avec un fichier presque muet, fait échouer ce test.
func _tester_les_capacites_pour_de_vrai() -> void:
	await _charger()
	var personnage: Personnage = root.get_node("Joueur").personnage
	for capacite in _qui_partent_seules():
		var id: String = capacite["id"]
		personnage.restaurer_tout()
		_combat._occupe = 0.0
		_combat._effet_dans = -1.0
		_combat._recharges.clear()
		if not _ennemi.est_vivant():  # un sort d'avant l'a tué
			_ennemi = _ennemi_vivant()
		_ennemi.personnage.restaurer_tout()
		_ennemi.global_position = _joueur.global_position + Vector3(0, 0, -_a_quelle_distance(capacite))
		await _attendre(0.1)
		_designer(capacite)
		_combat._charges = 99  # le coup brutal se charge en frappant
		_entendus()
		_sons._joues.clear()
		var lance: bool = _combat.lancer(id)
		var entendus := {}  # noms des fichiers joués
		for i in 120 + roundi(60.0 * float(capacite.get("incantation_s", 0.0))):
			# Les lecteurs fixes, et ceux accrochés aux projectiles en vol.
			for lecteur in _lecteurs() + root.find_children("*", "AudioStreamPlayer3D", true, false):
				if lecteur.playing:
					var flux: AudioStream = lecteur.stream
					var chemin := flux.resource_path if flux.resource_path != "" else flux.resource_name
					entendus[chemin.get_file()] = true
			await physics_frame
		var nom: String = capacite.get("son", id)
		var attendus := [nom]
		for suffixe in ["_effet", "_echo", "_vol", "_impact"]:
			if _sons.evenements.has(nom + suffixe):
				attendus.append(nom + suffixe)
		# Ce que Sons a lancé : un son très court (le dash dure 70 ms) peut finir entre deux
		# images quand la machine est chargée, avant qu'on le voie jouer.
		var partis: Array = _sons._joues.keys().map(func(k: String) -> String: return k.get_slice(" en (", 0))
		var muets := []
		for evenement in attendus:
			var joue := false
			var fichiers: Array = _sons.evenements.get(evenement, {}).get("fichiers", [])
			for chemin in fichiers:
				if entendus.has(chemin.get_file()):
					joue = _audible(load(chemin), _sons.evenements[evenement]["volume_db"])
			if not joue and evenement in partis and not fichiers.is_empty():
				joue = fichiers.all(func(c: String) -> bool: return _audible(load(c), _sons.evenements[evenement]["volume_db"]))
			if not joue:
				muets.append(evenement)
		_verifier(lance and muets.is_empty(), "%s : %s entendus, muets ou trop faibles : %s" % [
			id, attendus, muets])
		_entendus()
		await _attendre(0.5)
	for evenement in ["arbalete", "arbalete_impact", "refus", "refus_mana", "rocher_de_feu_prepare", "rocher_de_feu_choc", "rocher_de_feu_pierres"]:
		var fiche: Dictionary = _sons.evenements[evenement]
		_verifier(_audible(load(fiche["fichiers"][0]), fiche["volume_db"]), "%s audible" % evenement)
	# Les refus : pas encore prête.
	_combat._occupe = 0.0
	_combat._effet_dans = -1.0
	_combat._recharges["dash"] = 2.0
	_entendus()
	_combat.lancer("dash")
	_verifier(_entendus().size() == 1, "capacité pas encore prête : un son d'échec")
	_combat._recharges.clear()
	_scene.free()
	personnage.restaurer_tout()


## Sans la mise à mort : elle attend un ennemi à bout, et prend le son du coup puissant
## (test_coups_d_adresse.gd la vérifie).
func _qui_partent_seules() -> Array:
	return Catalogue.lister_capacites().filter(func(c: Dictionary) -> bool: return not c.get("acheve", false))


## Désigne l'ennemi si le sort l'exige ; sinon aucune cible, comme avant.
func _designer(capacite: Dictionary) -> void:
	_joueur.get_node("Ciblage").choisir(_ennemi if capacite.get("cible_obligatoire", false) else null)


## À 6 m, ou à portée si le sort refuse de partir sans cible (le coup brutal).
func _a_quelle_distance(capacite: Dictionary) -> float:
	return minf(6.0, float(capacite["portee"]) * 0.8) if capacite.get("cible_obligatoire", false) else 6.0


## Crête et puissance moyenne du fichier, volume de la table compris.
func _audible(flux: AudioStream, volume_db: float) -> bool:
	var lecture := flux.instantiate_playback()
	lecture.start()
	var echantillons: PackedVector2Array = lecture.mix_audio(1.0,
		int(flux.get_length() * AudioServer.get_mix_rate()))
	var crete := 0.0
	var somme := 0.0
	for e in echantillons:
		crete = maxf(crete, maxf(absf(e.x), absf(e.y)))
		somme += (e.x * e.x + e.y * e.y) / 2.0
	return linear_to_db(crete) + volume_db >= -12.0 \
		and linear_to_db(sqrt(somme / maxi(echantillons.size(), 1))) + volume_db >= -34.0


## Même table, mais un son factice par évènement : on reconnaît qui joue.
func _utiliser_les_sons_factices() -> void:
	var table := _table.duplicate(true)
	for evenement in table["evenements"]:
		var son := AudioStreamWAV.new()
		var donnees := PackedByteArray()
		donnees.resize(22050)  # une demi-seconde de silence
		son.data = donnees
		son.resource_name = evenement
		table["evenements"][evenement]["fichiers"] = ["factice://" + evenement]
		_sons.enregistrer_flux("factice://" + evenement, son)
	table["reglages"]["fondu"] = 0.2
	table["reglages"]["calme_avant_retour"] = 1.0
	_sons.charger_table(table)


## Scène neuve, ennemis immobiles et loin.
func _charger() -> void:
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	# Sans la bulle : les squelettes écartés au loin doivent rester en scène.
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	_ennemi = _ennemi_vivant()
	await _attendre(1.0)


## N'importe quel ennemi vivant de la scène : leurs noms peuvent changer.
func _ennemi_vivant() -> CharacterBody3D:
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.est_vivant():
			return ennemi
	return null


## Noms des bruitages en cours, puis silence.
func _entendus() -> Array:
	var noms := []
	for lecteur in _lecteurs():
		if lecteur.playing:
			noms.append(lecteur.stream.resource_name)
			lecteur.stop()
	_sons._dernier.clear()
	noms.sort()
	return noms


func _lecteurs() -> Array:
	return _sons._lecteurs + _sons._lecteurs_3d


func _tester_bus_et_evenements() -> void:
	for nom in ["Musique", "Bruitages", "Ambiance"]:
		var index := AudioServer.get_bus_index(nom)
		_verifier(index > 0 and AudioServer.get_bus_send(index) == &"Master",
			"bus %s sous le bus principal" % nom)
	_verifier(_sons.obtenir_volume("musique") < _sons.obtenir_volume("bruitages"),
		"musique moins forte que les bruitages")
	_entendus()
	var fautes := []
	for evenement in _sons.evenements:
		if evenement in BOUCLES:
			continue
		var lecteur: Node = _sons.jouer(evenement)
		if lecteur == null or not lecteur.playing or lecteur.stream.resource_name != evenement \
				or lecteur.bus != StringName(_sons.evenements[evenement].get("bus", "Bruitages")):
			fautes.append(evenement)
		_entendus()
	_verifier(fautes.is_empty(), "chaque bruitage joue son son sur son bus (Bruitages, sinon celui de sa fiche) : %s" % [fautes])
	var situe: Node = _sons.jouer("ennemi_mort", Vector3(1, 2, 3))
	_verifier(situe is AudioStreamPlayer3D and situe.max_distance == 35.0
		and situe.position == Vector3(1, 2, 3), "son d'ennemi situé, portée limitée")
	_entendus()
	var premier: Node = _sons.jouer("clic")
	_verifier(premier != null and _sons.jouer("clic") == null,
		"le même son au même instant ne part qu'une fois")
	_entendus()
	await process_frame


func _tester_fichier_absent() -> void:
	_sons.evenements["essai"] = {"fichiers": ["res://assets/sons/pas_la.ogg"]}
	var rien: bool = _sons.jouer("essai") == null and _sons.jouer("essai") == null \
		and _sons.jouer("inconnu") == null and _sons.jouer("inconnu") == null
	_verifier(rien and _sons._avertis.keys().count("res://assets/sons/pas_la.ogg") == 1
		and _sons._avertis.has("inconnu"), "fichier absent ou évènement inconnu : rien, un avertissement")
	_sons.evenements.erase("essai")
	_entendus()


func _tester_mouvement() -> void:
	await _attendre(0.5)
	_verifier(not "pas" in _entendus(), "immobile : aucun pas")
	Input.action_press("avancer")
	var departs := 0
	var tour: int = _sons._tour
	await _attendre(2.0)
	departs = posmod(_sons._tour - tour, _sons.NB_LECTEURS)
	Input.action_release("avancer")
	_verifier("pas" in _entendus() and departs >= 4 and departs <= 6,
		"course de 2 s : %d pas" % departs)
	await _attendre(0.3)
	_entendus()
	Input.action_press("sauter")
	await _attendre(0.1)
	Input.action_release("sauter")
	_verifier(_entendus() == ["saut"], "saut")
	Input.action_press("avancer")
	await _attendre(0.3)
	var en_l_air := _entendus()
	Input.action_release("avancer")
	_verifier(not _joueur.is_on_floor() and not "pas" in en_l_air, "en l'air : aucun pas")
	await _attendre(1.0)
	_entendus()


func _tester_vent() -> void:
	var vol: Node3D = _joueur.get_node("VolPlane")
	var vents := func() -> Array:
		return vol.get_children().filter(func(n): return (n is AudioStreamPlayer3D
			and not n.is_queued_for_deletion() and n.stream.resource_name == "vent_vol"))  # son factice
	_verifier(vents.call().is_empty(), "à pied : pas de vent")
	vol.vol_change.emit(true)
	_verifier(vents.call().is_empty(), "carte de jeu : vent coupé (réglage à 0)")
	vol.vol_change.emit(false)
	Catalogue._reglages["vent_vol"] = 1.0  # comme sur la carte d'essai
	vol.vol_change.emit(true)
	var souffle: Array = vents.call()
	_verifier(souffle.size() == 1 and souffle[0].playing and souffle[0].stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "en vol : le vent, en boucle")
	vol.vol_change.emit(false)
	await process_frame
	_verifier(vents.call().is_empty(), "vol fini : le vent cesse")
	Catalogue._reglages["vent_vol"] = 0.0


func _tester_capacites() -> void:
	var personnage: Personnage = root.get_node("Joueur").personnage
	var place := _ennemi.global_position
	for capacite in _qui_partent_seules():
		personnage.restaurer_tout()
		_combat._occupe = 0.0
		_combat._effet_dans = -1.0
		_combat._recharges.clear()
		_combat._charges = 99
		if capacite.get("cible_obligatoire", false):
			_ennemi.personnage.restaurer_tout()
			_ennemi.global_position = _joueur.global_position + Vector3(0, 0, -_a_quelle_distance(capacite))
			await _attendre(0.1)
			_designer(capacite)
		_entendus()
		_combat.lancer(capacite["id"])
		if capacite.get("incantation_s", 0.0) > 0.0:  # le son vient quand le sort part
			await _attendre(capacite["incantation_s"] + 0.1)
		_verifier(capacite.get("son", capacite["id"]) in _entendus(), "capacité %s" % capacite["id"])
		if capacite.get("cible_obligatoire", false):  # coupé avant le coup : la suite retrouve l'ennemi vivant, à sa place
			_combat.interrompre()
			_ennemi.global_position = place
			_joueur.get_node("Ciblage").choisir(null)
		await _attendre(1.2)
		_combat.interrompre()  # un bouclier encore levé arrêterait la suite
	personnage.definir_mana(0)
	_combat._recharges.clear()
	_entendus()
	_combat.lancer("coup_rapide")
	_verifier(_entendus() == ["refus_mana"], "refus par manque de mana")
	personnage.restaurer_tout()


func _tester_ennemis_et_joueur() -> void:
	var personnage: Personnage = root.get_node("Joueur").personnage
	_entendus()
	_ennemi.subir_degats(10)
	_verifier(_entendus() == ["ennemi_touche", "impact"], "ennemi touché : impact et os")
	_ennemi.subir_degats(1000)
	var entendus := _entendus()
	_verifier("ennemi_mort" in entendus and "impact" in entendus, "mort de l'ennemi : %s" % [entendus])
	_ennemi = _ennemi_vivant()
	_combat.recevoir_degats(5)
	_verifier(_entendus() == ["joueur_blesse"], "blessure du joueur")
	_combat.recevoir_degats(10000)
	_verifier(_entendus() == ["joueur_mort"], "mort du joueur")
	await _attendre(0.2)
	_entendus()
	var niveau := personnage.obtenir_niveau()
	personnage.ajouter_experience(personnage.obtenir_experience_requise())
	_verifier(personnage.obtenir_niveau() > niveau and "montee_niveau" in _entendus(),
		"montée de niveau")


func _tester_interface() -> void:
	var hud := _scene.get_node("Hud")
	_entendus()
	hud.bouton_sac.pressed.emit()
	await process_frame
	_verifier(_entendus() == ["clic", "panneau_ouverture"], "bouton : clic et ouverture")
	hud.bouton_profil.pressed.emit()
	await process_frame
	_verifier(_entendus() == ["clic", "panneau_ouverture"], "d'un panneau à l'autre : une ouverture")
	hud._fermer_tous_les_panneaux()
	await process_frame
	_verifier(_entendus() == ["panneau_fermeture"], "fermeture d'un panneau")
	hud._fermer_tous_les_panneaux()
	await process_frame
	_verifier(_entendus().is_empty(), "rien à fermer : aucun bruit")


## Les squelettes tels que le jeu les crée, laissés à leur propre comportement :
## ils approchent, frappent ou tirent, sont frappés et meurent.
func _tester_squelettes_en_jeu() -> void:
	var personnage: Personnage = root.get_node("Joueur").personnage
	_joueur.global_position = Vector3(0, 1, 0)
	for autre in get_nodes_in_group("ennemis"):
		autre.free()
	await _attendre(0.5)
	var coups := {
		"squelette_guerrier": "ennemi_coup",
		"squelette_hache": "ennemi_coup",
		"squelette_bretteur": "ennemi_coup",
		"squelette_hache_bouclier": "ennemi_coup",
		"squelette_arbaletrier": "arbalete",
		"squelette_mage_feu": "boule_de_feu",
		"squelette_mage_foudre": "foudre",
	}
	for id in coups:
		personnage.restaurer_tout()
		var squelette: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		squelette.id_pnj = id
		# Assez loin pour qu'il marche, tireurs compris.
		squelette.position = _joueur.global_position + Vector3(14, 0.5, 0)
		_scene.add_child(squelette)
		_entendus()
		var entendus := {}
		for i in 600:  # jusqu'à son premier coup
			await physics_frame
			for nom in _entendus():
				entendus[nom] = true
			if entendus.has(coups[id]):
				break
		_verifier(entendus.has("ennemi_pas") and entendus.has(coups[id]),
			"%s : pas et %s %s" % [id, coups[id], entendus.keys()])
		squelette.subir_degats(1)
		var touche := _entendus()
		squelette.subir_degats(1000)
		var mort := _entendus()
		_verifier("ennemi_touche" in touche and "ennemi_mort" in mort,
			"%s : touché et mort" % id)
		squelette.free()
		get_nodes_in_group("projectiles_ennemis").map(func(p): p.free())
	personnage.restaurer_tout()


func _tester_musique() -> void:
	_joueur.global_position = _ennemi.global_position + Vector3(60, 1, 0)
	await _attendre(1.0)
	var calme: AudioStreamPlayer = _sons.lecteur_boucle("musique_exploration")
	_verifier(calme != null and calme.playing and calme.bus == &"Musique"
		and calme.stream.resource_name == "musique_exploration"
		and calme.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED,
		"exploration : musique en boucle")
	_verifier(not _sons.lecteur_boucle("musique_combat").playing, "pas de musique de combat au calme")

	_joueur.global_position = _ennemi.global_position + Vector3(8, 1, 0)
	_ennemi.etat = _ennemi.Etat.POURSUITE
	await _attendre(0.3)
	var combat: AudioStreamPlayer = _sons.lecteur_boucle("musique_combat")
	_verifier(combat != null and combat.playing and calme.playing
		and _sons._gains["musique_combat"] > 0.0, "poursuite : fondu vers le combat")
	await _attendre(0.6)
	_verifier(_sons._gains["musique_combat"] == 1.0 and _sons._gains["musique_exploration"] == 0.0
		and calme.playing, "combat établi, l'exploration continue en silence")

	_ennemi.etat = _ennemi.Etat.REPOS
	await _attendre(0.5)
	_verifier(_sons._gains["musique_combat"] == 1.0, "court calme : toujours le combat")
	_ennemi.etat = _ennemi.Etat.ATTAQUE
	await _attendre(0.5)
	_verifier(_sons.lecteur_boucle("musique_combat") == combat, "reprise : aucun nouveau lecteur")
	_ennemi.etat = _ennemi.Etat.POURSUITE
	_joueur.global_position = _ennemi.global_position + Vector3(60, 1, 0)
	await _attendre(2.0)
	_verifier(_sons._gains["musique_exploration"] == 1.0 and not combat.playing and calme.playing,
		"ennemi semé : retour à l'exploration")
	_ennemi.etat = _ennemi.Etat.REPOS


func _tester_ambiance() -> void:
	var jeu: Node = _sons.get_node("Jeu")
	var loin := Vector3(0, 1, 0)
	var lac := Vector3(100, 1, -105)
	_verifier(jeu.distance_eau(lac) < 4.0 and jeu.distance_eau(loin) > 28.0,
		"distance à l'eau : %.0f m au lac, %.0f m au départ" % [
		jeu.distance_eau(lac), jeu.distance_eau(loin)])
	_joueur.global_position = loin
	await _attendre(0.6)
	var foret: AudioStreamPlayer = _sons.lecteur_boucle("ambiance_foret")
	var eau: AudioStreamPlayer = _sons.lecteur_boucle("ambiance_eau")
	_verifier(foret != null and foret.playing and foret.bus == &"Ambiance"
		and (eau == null or not eau.playing), "forêt en fond, pas d'eau au loin")
	_joueur.global_position = lac
	await _attendre(0.6)
	eau = _sons.lecteur_boucle("ambiance_eau")
	_verifier(eau != null and eau.playing and eau.bus == &"Ambiance", "eau près du lac")


func _f9() -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F9
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


func _tester_coupure_et_reglages() -> void:
	var lecteur: AudioStreamPlayer = _sons.lecteur_boucle("musique_exploration")
	await _f9()
	_verifier(AudioServer.is_bus_mute(0), "F9 coupe tout le son")
	_sons.definir_volume("musique", 0.25)
	_sons.muet = false
	_sons._volumes_choisis.clear()
	AudioServer.set_bus_mute(0, false)
	_sons.charger_reglages()
	var bus := AudioServer.get_bus_index("Musique")
	_verifier(_sons.muet and AudioServer.is_bus_mute(0)
		and is_equal_approx(_sons.obtenir_volume("musique"), 0.25)
		and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(bus)), 0.25),
		"coupure et volume relus dans le fichier")
	await _f9()
	_verifier(not AudioServer.is_bus_mute(0) and lecteur.playing
		and _sons.lecteur_boucle("musique_exploration") == lecteur, "F9 rétablit, sans redémarrage")
	var fichier := ConfigFile.new()
	fichier.load(REGLAGES)
	_verifier(fichier.get_value("son", "muet") == false
		and not fichier.has_section_key("son", "volume_ambiance"),
		"seuls les volumes choisis sont écrits")


func _tester_nombre_de_lecteurs() -> void:
	var avant := _sons.get_child_count()
	_sons.reglages["anti_doublon_ms"] = 0
	for i in 200:
		_sons.jouer("pas")
		_sons.jouer("impact", Vector3(i, 0, 0))
	_verifier(_sons.get_child_count() == avant and _lecteurs().size() == 2 * _sons.NB_LECTEURS,
		"200 sons : toujours %d lecteurs" % _lecteurs().size())
	_entendus()
	await process_frame


func _mesurer_le_cout() -> void:
	var jeu: Node = _sons.get_node("Jeu")
	var debut := Time.get_ticks_usec()
	for i in 6000:  # 100 s de jeu
		jeu._physics_process(1.0 / 60.0)
		_sons._process(1.0 / 60.0)
	var cout := (Time.get_ticks_usec() - debut) / 6000.0
	_verifier(cout < 200.0, "coût moyen par image : %.1f µs" % cout)
