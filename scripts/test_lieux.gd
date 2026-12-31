extends SceneTree
## =============================================================================
## test_lieux.gd — /lieu mène où il dit, et jamais dans un piège
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieux.gd

const Terminal := preload("res://scripts/terminal_test.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const ENNEMIS_M := 25.0

var _echecs := 0
var _terminal: Node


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
	return root.get_node("Joueur").personnage


func _abri() -> Node:
	return get_first_node_in_group("retour_sur")


func _combat() -> Node:
	return get_first_node_in_group("boss_final")


func _taper(ligne: String) -> String:
	_terminal.envoyer(ligne)
	return _terminal._conversations.onglets[0]["messages"].back()["texte"]


func _poser(point: Vector3) -> void:
	_heros().global_position = point
	_heros().velocity = Vector3.ZERO
	_heros().reset_physics_interpolation()


func _voler(point: Vector3) -> void:
	_perso().equipement.equiper_objet("longue_vue", "longue_vue")
	root.get_node("Joueur").tenir_la_longue_vue(true)
	await _images(3)
	_heros().get_node("VolMJ").allumer()
	_poser(point)
	await _images(3)


func _lancer() -> void:
	Terminal.fichier_chat = ""
	change_scene_to_file("res://scenes/essai.tscn")
	await _images(60)
	Catalogue.forcer_systeme("boss_final", true)
	change_scene_to_file("res://scenes/accueil.tscn")
	await _images(10)
	change_scene_to_file("res://scenes/essai.tscn")
	await _images(90)
	_terminal = root.get_children().filter(func(n: Node) -> bool:
		return n.get_script() == Terminal and not n.is_queued_for_deletion())[0]
	_terminal.dossier = OS.get_cache_dir().path_join("test_lieux_%d" % OS.get_process_id())
	_perso().gagner_niveaux(20)
	await _revenir_au_chateau()
	await _une_commande_attend()
	await _chaque_lieu()
	_les_noms()
	await _depuis_un_essai()
	await _en_volant()
	await _encercle()
	await _les_boss()
	Catalogue._forces.clear()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Sol sous les pieds, pas de mur, aucun ennemi tout près, et il y est encore après.
func _arrive(nom: String, dit: String, depuis: Vector3) -> void:
	var ici := _heros().global_position
	# Un pays tout juste posé : emmene_moi.gd pose le héros un demi-mètre au-dessus, son sol ne répond pas encore aux rayons.
	if not _heros().is_on_floor():
		for i in 60:
			await physics_frame
			if _heros().is_on_floor():
				break
		if ici.y - _heros().global_position.y < 0.6:
			ici = _heros().global_position
	var refus: String = _abri().pourquoi_pas_sur(_heros(), ici)
	var ennemi: float = _abri().ennemi_le_plus_proche(ici)
	var pv := _perso().obtenir_pv()
	await _secondes(1.0)
	var apres := _heros().global_position
	_verifier(dit.begins_with("Tu es ") and ici.distance_to(depuis) > 1.0 and refus == "" and ennemi >= ENNEMIS_M
		and _heros().is_on_floor() and absf(apres.y - ici.y) < 0.4 and Vector2(apres.x - ici.x, apres.z - ici.z).length() < 1.0
		and _perso().obtenir_pv() >= pv,
		"%s : %s en %s, ennemi à %.0f m, descend de %.2f m %s" % [nom, dit.get_slice("\n", 0), ici.snappedf(0.1), ennemi, ici.y - apres.y, refus])


## Depuis le combat contre Sauron, puis en vol : la cour des marchands, vivant et immortel.
func _revenir_au_chateau() -> void:
	print("\n-- /lieu chateau --")
	for ligne in ["/lieu chateau", "/lieu château", "/lieu Château", "/lieu base", "/lieu cour", "/lieu maison"]:
		_poser(Vector3(0.0, 0.5, 0.0))
		await _images(3)
		_taper("/immortel")
		await _voler(Vector3(20.0, 70.0, 30.0))
		_perso().definir_pv(50)
		_taper("/phase 1")
		await _plus_rien_n_attend()
		await _secondes(0.5)
		var dedans: bool = _combat().en_cours()
		await _voler(_heros().global_position + Vector3.UP * 15.0)
		_perso().definir_pv(1)
		var scene := current_scene.get_instance_id()
		var dit := _taper(ligne)
		var ici := _heros().global_position
		await _images(3)
		_verifier(dedans and dit.begins_with("Tu es au château") and not _combat().en_cours() and _perso().repit
			and root.get_node("Joueur").longue_vue_en_main and not _heros().get_node("VolMJ").actif(), "%s : %s" % [ligne, dit])
		await _secondes(6.0)
		_verifier(Vector2(ici.x - 66.5, ici.z + 8.0).length() < 8.0 and _heros().global_position.distance_to(ici) < 1.0 and _heros().is_on_floor()
			and _perso().est_vivant() and _perso().immortel and _perso().obtenir_pv() == _perso().obtenir_pv_max() and _perso().obtenir_niveau() == 21
			and current_scene.get_instance_id() == scene,
			"    six secondes après : dans la cour, au sol, vivant, immortel, vie pleine, carte pas rechargée (%s, niveau %d)" % [ici.snappedf(0.1), _perso().obtenir_niveau()])
		_taper("/immortel")

	_verifier("lieu" in Aide.noms("lieu") and Aide.marche_ici("lieu") and Aide.systeme_a_allumer("/lieu chateau") == "", "/lieu existe, sans système à allumer")
	Catalogue._systemes["lieu_sorcier"] = false
	_poser(Vector3(0.0, 0.5, 0.0))
	await _images(3)
	_verifier(_taper("/lieu chateau").begins_with("Tu es au château"), "lieu_sorcier éteint : elle marche aussi")
	Catalogue.recharger()


# La première commande du boss recharge la carte, puis attend en vrai temps : sans écran,
# les images filent plus vite que lui.
func _plus_rien_n_attend() -> void:
	var debut := Time.get_ticks_msec()
	await _images(5)
	while not Terminal._a_lancer.is_empty() and Time.get_ticks_msec() - debut < 60000:
		await process_frame
	_terminal = root.get_children().filter(func(n: Node) -> bool:
		return n.get_script() == Terminal and not n.is_queued_for_deletion())[0]


## /phase 1 recharge la carte et attend ; /lieu chateau tapé avant qu'elle parte l'annule.
func _une_commande_attend() -> void:
	print("\n-- Une commande en attente, puis une autre --")
	for suite in ["/lieu chateau", "/teleporter lac", "/plateforme feu"]:
		Catalogue.forcer_systeme("boss_final", false)
		var avant := current_scene.get_instance_id()
		_taper("/phase 1")
		while current_scene == null or current_scene.get_instance_id() == avant or not current_scene.is_node_ready():
			await process_frame
		await _images(2)
		_terminal = root.get_children().filter(func(n: Node) -> bool:
			return n.get_script() == Terminal and not n.is_queued_for_deletion())[0]
		_terminal.dossier = OS.get_cache_dir().path_join("test_lieux_%d" % OS.get_process_id())
		# Comme si elle n'était pas encore partie, même sur un ordinateur lent.
		Terminal._a_lancer = {"ligne": "/phase 1", "carte": current_scene.scene_file_path, "avant": avant,
			"fin": Time.get_ticks_msec() + 60000, "prete": Time.get_ticks_msec() + 400}
		if _combat() != null and _combat().en_cours():
			_combat().arreter()
		var dit := _taper(suite)
		var ici := _heros().global_position
		var debut := Time.get_ticks_msec()
		while Time.get_ticks_msec() - debut < 2000:
			await process_frame
		var sur_plateforme: bool = _combat() != null and _combat().en_cours() and _combat().plateforme != null
		_verifier(Terminal._a_lancer.is_empty() and (sur_plateforme if suite == "/plateforme feu"
			else not _combat().en_cours() and _heros().global_position.distance_to(ici) < 2.0), "%s : %s, et /phase 1 ne part plus" % [suite, dit.get_slice("\n", 0)])
		if _combat().en_cours():
			_combat().arreter()
		await _images(5)


func _chaque_lieu() -> void:
	print("\n-- Chaque lieu --")
	for lieu: Dictionary in EmmeneMoi.lieux(self):
		if lieu.has("commande") or lieu.has("puis") or lieu.has("carte"):  # une autre carte : test_quitter_le_siege.gd
			continue
		_poser(Vector3(-20.0, 0.5, -45.0))
		await _images(3)
		var depuis := _heros().global_position
		var dit := _taper("/lieu %s" % lieu["id"])
		if lieu.has("pont"):
			_verifier("n'existe pas encore" in dit and _heros().global_position.distance_to(depuis) < 1.0, "%s : %s" % [lieu["id"], dit.replace("\n", " | ")])
			continue
		if lieu.has("absent") and EmmeneMoi._cibles(self, lieu, null).is_empty():
			_verifier(dit == lieu["absent"] and _heros().global_position.distance_to(depuis) < 1.0, "%s, pas encore sur la carte : %s" % [lieu["id"], dit])
			continue
		await _arrive(lieu["id"], dit, depuis)
		for noeud in ["noeud", "groupe"]:
			if lieu.has(noeud) and not lieu.has("decale"):
				var cibles := EmmeneMoi._cibles(self, lieu, null)
				var pres: float = cibles.map(func(c: Vector3) -> float: return Vector2(c.x - _heros().global_position.x, c.z - _heros().global_position.z).length()).min()
				_verifier(pres < 40.0, "    à %.0f m du but" % pres)


func _les_noms() -> void:
	print("\n-- Les noms --")
	for cas in [["Château", "chateau"], ["CHATEAU", "chateau"], ["chateu", "chateau"], ["forêt", "foret"], ["Maëlle", "maelle"], ["marchands", "marche"],
			["base", "chateau"], ["cour", "chateau"], ["maison", "chateau"], ["tour ronde", "tour"], ["pont des îles", "pont"], ["terriers du gobelin", "terriers"], ["forteresse du nord", "chateau"], ["Sauron", "sauron"],
			["cethiel", "cethiel"], ["vorndrak", "vorndrak"], ["îles", "iles"], ["sorcier", "sorcier"]]:
		_verifier(EmmeneMoi.trouver(self, cas[0]).get("id", "") == cas[1], "« %s » : %s" % [cas[0], EmmeneMoi.trouver(self, cas[0]).get("id", "")])
	var liste := Commandes.executer("/lieu")
	_verifier("\n/lieu chateau : " in liste and "\n/lieu sauron : " in liste and Aide.se_lit("/lieu"), "/lieu seul : la liste, le chat reste ouvert")
	var inconnu := Commandes.executer("/lieu chapeau")
	_verifier(inconnu.get_slice("\n", 1).begins_with("/lieu chateau") and Aide.se_lit("/lieu chapeau"), "inconnu : %s" % inconnu.left(90).replace("\n", " | "))
	for cas in [["/sauron", "/phase 1"], ["/lieu sauron", "/phase 1"], ["/lieu Foudre", "/plateforme foudre"], ["/lieu eau", "/plateforme eau"],
			["/cethiel", "/lieu cethiel"], ["/lieu chateau", "/lieu chateau"], ["/lieux", "/lieu"]]:
		_verifier(Aide.corriger(cas[0]) == cas[1], "%s -> %s" % [cas[0], Aide.corriger(cas[0])])
	_verifier(Commandes.executer("/aide").get_slice("\n", 1).begins_with("/aide boss") and "/sauron : " in Commandes.executer("/aide boss"), "/aide : les boss d'abord")


func _depuis_un_essai() -> void:
	print("\n-- Depuis un combat d'essai --")
	for debut in ["/plateforme foudre", "/plateforme eau", "/plateforme feu", "/plateforme air", "/plateforme terre", "/phase 1", "/phase 6"]:
		for fin in (["/lieu chateau", "/teleporter depart"] if debut == "/plateforme foudre" else ["/lieu chateau"]):
			_poser(Vector3(0.0, 0.5, 0.0))
			await _images(3)
			_taper("/immortel")
			root.get_node("Joueur").inventaire.gagner_pieces(10)
			var pieces: int = root.get_node("Joueur").inventaire.pieces
			_taper(debut)
			await _secondes(1.0)
			var dedans: bool = _combat().essai.en_essai
			root.get_node("Joueur").inventaire.gagner_pieces(500)
			var dit := _taper(fin)
			var ici := _heros().global_position
			await _secondes(2.0)
			_verifier(dedans and not _combat().en_cours() and _heros().global_position.distance_to(ici) < 1.0 and ici.y < 20.0
				and _perso().immortel and root.get_node("Joueur").inventaire.pieces == pieces and _perso().obtenir_pv() == _perso().obtenir_pv_max(),
				"%s puis %s : il y est et il y reste, avec ses affaires (%s, %s)" % [debut, fin, ici.snappedf(0.1), dit.get_slice("\n", 0)])
			_taper("/immortel")
	var geste := _taper("/geste courant")
	await _secondes(0.5)
	var en_geste: bool = get_first_node_in_group("gestes_boss").en_cours()
	var dit := _taper("/lieu lac")
	await _secondes(1.0)
	_verifier(en_geste and not get_first_node_in_group("gestes_boss").en_cours() and _heros().global_position.y < 20.0, "/geste (%s) puis /lieu lac : %s" % [geste, dit])
	_taper("/plateforme feu")
	await _secondes(0.5)
	Catalogue.forcer_systeme("arene_vide", true)  # en réserve : un monde sans combat, pour l'essai du passage
	dit = _taper("/monde arene_vide")
	_verifier(dit.begins_with("En route") and not _combat().en_cours(), "/plateforme puis /monde : %s" % dit)
	await _secondes(4.0)
	_verifier(_heros().global_position.x < -1000.0, "il y est vraiment : %s" % _heros().global_position.snappedf(1.0))
	dit = _taper("/teleporter lac")
	_verifier("/monde : " in dit and _heros().global_position.x < -1000.0, "dans un autre monde, /teleporter dit de rentrer : %s" % dit.replace("\n", " | "))
	dit = _taper("/lieu chateau")
	await _secondes(6.0)
	_verifier(Vector2(_heros().global_position.x - 66.5, _heros().global_position.z + 8.0).length() < 8.0 and _heros().is_on_floor(), "/lieu chateau ramène d'un autre monde : %s, %s" % [dit, _heros().global_position.snappedf(0.1)])
	_poser(Vector3(0.0, 0.5, 0.0))
	await _images(5)
	_combat().entrer()
	await _secondes(0.3)
	var avant := _heros().global_position
	dit = _taper("/lieu chateau")
	_verifier("vrai combat" in dit and _combat().en_cours() and _heros().global_position.distance_to(avant) < 5.0, "vrai combat : %s" % dit)
	_combat().arreter()
	await _images(5)


func _en_volant() -> void:
	print("\n-- En vol avec la longue-vue --")
	for ligne in ["/phase 1", "/plateforme feu", "/lieu chateau", "/teleporter lac"]:
		await _voler(Vector3(90.0, 60.0, 0.0))
		var volait: bool = _heros().get_node("VolMJ").actif()
		var dit := _taper(ligne)
		await _images(5)
		var combat: bool = ligne in ["/phase 1", "/plateforme feu"]
		_verifier(volait and not _heros().get_node("VolMJ").actif() and root.get_node("Joueur").longue_vue_en_main
			and _combat().en_cours() == combat and _heros().get_node("CombatJoueur").est_vivant(), "%s : %s" % [ligne, dit.get_slice("\n", 0)])
		var pv := _perso().obtenir_pv()
		await _secondes(2.0)
		_verifier(combat or _heros().is_on_floor() and _perso().obtenir_pv() >= pv, "    au sol, sans chute")
		if combat:
			dit = _taper("/phase 0")
			_verifier(_heros().global_position.y < 20.0 and _abri().pourquoi_pas_sur(_heros(), _heros().global_position) == "", "    /phase 0 : %s" % dit)
	_perso().definir_pv(0)
	await _images(2)
	_verifier("mort" in _taper("/lieu chateau"), "mort : la vraie raison")
	await _secondes(14.0)


# Des ennemis partout autour du but : on n'y va pas, et on le dit.
func _encercle() -> void:
	print("\n-- Trop d'ennemis --")
	_terminal = root.get_children().filter(func(n: Node) -> bool:
		return n.get_script() == Terminal and not n.is_queued_for_deletion())[0]
	_terminal.dossier = OS.get_cache_dir().path_join("test_lieux_%d" % OS.get_process_id())
	EmmeneMoi.donnees()["cherche_m"] = 3.0
	# Les ennemis n'existent que près du héros : on en prend un, et l'on va avec lui près d'elle.
	_poser(Vector3(0.0, 0.5, 0.0))
	await _secondes(2.0)
	var ennemi: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.name.begins_with("Squelette"))[0]
	ennemi.set_physics_process(false)
	ennemi.global_position = current_scene.get_node("Pnjs/Maelle").global_position + Vector3(4.0, 0.0, 0.0)
	_poser(current_scene.get_node("Pnjs/Maelle").global_position + Vector3(-25.0, 0.3, 0.0))
	var avant := _heros().global_position
	await _images(2)
	var dit := _taper("/lieu maelle")
	_verifier("Tu n'as pas bougé" in dit and _heros().global_position.distance_to(avant) < 1.0, dit)
	EmmeneMoi._donnees = {}
	dit = _taper("/lieu maelle")
	await _arrive("maelle, un ennemi à côté d'elle", dit, avant)


func _les_boss() -> void:
	print("\n-- Les boss --")
	var dit := _taper("/sauron")
	_verifier("Combat contre le Sorcier" in dit and "/phase 0 pour en sortir" in dit and _combat().en_cours(), "/sauron : %s" % dit.replace("\n", " | "))
	await _secondes(0.5)
	var avant := _heros().global_position
	dit = _taper("/cethiel")
	_verifier(not _combat().en_cours() and get_first_node_in_group("vagues").numero == 10 and "/vague stop" in dit, "/cethiel : %s" % dit.replace("\n", " | "))
	_verifier(Vector2(_heros().global_position.x - 58.0, _heros().global_position.z + 104.0).length() < 45.0 and avant.distance_to(_heros().global_position) > 100.0, "au bord du lac")
	_taper("/vague stop")
