extends "res://scripts/test_sac_et_coffre.gd"
## =============================================================================
## test_objets_jetes.gd — Jeter un objet du sac, et le ramasser
## =============================================================================
##   godot --headless --path . -s res://scripts/test_objets_jetes.gd
## La souris, le clavier et les outils viennent de test_sac_et_coffre.gd.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const LEGENDAIRE := "hache:legendaire"
## La forme d'une clé à niveau (#248) : ajoutée au catalogue pour l'essai.
const A_NIVEAU := "epee:rare:25:force"
## Un point du décor, à l'écran, loin de toute fenêtre.
const DECOR := Vector2(300, 330)

var _sol: Node  # Essais/ObjetsAuSol


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_manches.cfg"
	_nettoyer()
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")
	_ajouter_au_catalogue()
	_tester_fichier()

	await _ouvrir(Cartes.CARTES["essai"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_ajouter_au_catalogue()  # le réglage a relu les données
	_sol = _scene.get_node("Essais/ObjetsAuSol")
	await _tester_jet()
	await _tester_refus_de_jeter()
	await _tester_legendaire()
	await _tester_coffre_ouvert()
	await _tester_places()
	await _tester_vide_et_eau()
	await _tester_relecture()
	await _tester_mort()
	await _tester_sur_la_carte_de_jeu()

	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _ajouter_au_catalogue() -> void:
	Catalogue.obtenir_objet("epee")
	Catalogue._objets[A_NIVEAU] = Catalogue.obtenir_objet("epee:rare").merged({"id": A_NIVEAU}, true)
	Catalogue._objets[DE_QUETE] = Catalogue.obtenir_objet("buche").merged({"id": DE_QUETE, "type": "quete"}, true)


func _au_sol() -> String:
	return ", ".join(_auto.au_sol.map(func(f: Dictionary) -> String: return "%s×%d" % [f["cle"], f["quantite"]]))


# Tout ce que le joueur possède, où que ce soit.
func _partout() -> Dictionary:
	var totaux := _totaux([_joueur.inventaire, _auto.coffre])
	for fiche in _auto.au_sol:
		totaux[fiche["cle"]] = int(totaux.get(fiche["cle"], 0)) + fiche["quantite"]
	return totaux


func _attendre(secondes: float) -> void:
	await create_timer(secondes).timeout
	await _images()


# Le sac contient ceci, ouvert, et rien n'est au sol.
func _preparer(contenu: Dictionary) -> Control:
	_joueur.inventaire.vider()
	_auto.au_sol.clear()
	for objet in _sol._objets():
		objet.free()
	for cle in contenu:
		_joueur.inventaire.ajouter(cle, contenu[cle])
	if _hud.panneau_ouvert != _hud.panneau_sac:
		await _touche(KEY_B)
	_effacer_messages()
	await _images()
	return _hud.grille_objets


# --- Le fichier ---------------------------------------------------------------

func _tester_fichier() -> void:
	print("\n-- Dans la sauvegarde --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var joueur := Joueur.new()
	auto.sauvegarder(Vector3.ZERO, joueur)
	_verifier(not _lire()["partie"].has("au_sol"), "rien au sol : rien de plus dans le fichier")
	auto.au_sol = [{"cle": A_NIVEAU, "quantite": 1, "position": [1.5, 0.25, -3.0]},
		{"cle": POTION, "quantite": 20, "position": [0.0, 0.0, 0.0]}]
	auto.sauvegarder(Vector3.ZERO, joueur)
	var ecrit: Array = auto.au_sol.duplicate(true)
	auto.au_sol = []
	_verifier(auto.charger(joueur)["reussite"] and auto.au_sol == ecrit, "relu : %s" % [auto.au_sol])
	var donnees := _lire()
	donnees["partie"]["au_sol"] += ["?", null, {}, {"cle": POTION, "quantite": 0.0, "position": [0.0, 0.0, 0.0]},
		{"cle": 3.0, "quantite": 1.0, "position": [0.0, 0.0, 0.0]}, {"cle": POTION, "quantite": 1.0, "position": [0.0]},
		{"cle": POTION, "quantite": 1.0, "position": [1e30, 0.0, 0.0]}, {"cle": POTION, "quantite": 1.0, "position": ["a", 0.0, 0.0]}]
	_ecrire(donnees)
	_verifier(auto.charger(joueur)["reussite"] and auto.au_sol == ecrit and _copies() == 1,
		"entrées abîmées ignorées, le fichier d'origine gardé en copie")
	donnees["partie"].erase("au_sol")
	_ecrire(donnees)
	_verifier(auto.charger(joueur)["reussite"] and auto.au_sol.is_empty(), "une ancienne sauvegarde se relit")
	auto.free()
	joueur.free()
	_nettoyer()


# --- Jeter et ramasser --------------------------------------------------------

func _tester_jet() -> void:
	print("\n-- Jeter, ramasser --")
	_joueur.reinitialiser()
	# Loin de Maëlle : quand le clic la prendrait, l'invite se tait.
	_scene.get_node("Player").global_position = Vector3(0.0, 1.0, 0.0)
	await _attendre(1.0)
	var sac: Inventaire = _joueur.inventaire
	var grille := await _preparer({A_NIVEAU: 1, POTION: 25})
	sac.deplacer(1, sac, 7)  # la pile de 20, pas la plus petite
	await _images()
	# À chaque changement du sac, tout existe une fois et une seule.
	var attendu := _partout()
	var fautes := [0]
	var controler := func() -> void: fautes[0] += int(_partout() != attendu)
	sac.change.connect(controler)

	await _glisser(grille.get_child(7), DECOR)
	_verifier(_au_sol() == "potion_vie×20" and _voir(sac) == A_NIVEAU + ", -, potion_vie×5",
		"lâchée dans le décor, toute la pile de 20 tombe ; celle de 5 reste (%s)" % _voir(sac))
	await _glisser(grille.get_child(0), DECOR)
	_verifier(_au_sol() == "potion_vie×20, " + A_NIVEAU + "×1" and not sac.possede(A_NIVEAU),
		"la clé reste entière : %s" % _au_sol())
	_verifier(_messages().contains("Jeté : "), "c'est dit : %s" % _messages())
	var corps: Node3D = _scene.get_node("Player")
	var objets: Array = _sol._objets()
	var devant: Vector3 = corps.get_node("Knight").global_basis.z
	_verifier(objets.size() == 2 and (objets[0].global_position - corps.global_position).normalized().dot(devant) > 0.8,
		"il tombe devant le héros")
	var visible := func(o: Node3D) -> bool: return _bien_pose(o.global_position) == "" and o.is_visible_in_tree()
	_verifier(objets.all(visible), "posé au sol, visible")
	_verifier(objets[0].global_position.distance_to(objets[1].global_position) >= 0.59, "le deuxième se pose à côté")
	_verifier(_lire()["partie"]["au_sol"].size() == 2 and not _lire()["partie"]["joueur"]["inventaire"].has(A_NIVEAU),
		"enregistré au sol, plus dans le sac")

	await _touche(KEY_F)
	_verifier(objets.size() == 2 and _auto.au_sol.size() == 2, "F tout de suite : il ne revient pas")
	await _attendre(1.2)
	_verifier(objets[0]._visuel.position.length() < 0.01 and objets[0].get_node("SigneButin").visible
		and objets[0].get_node("SigneButin/Invite").visible, "une seconde après, le signe du butin : « %s »"
			% objets[0].get_node("SigneButin/Invite").text.replace("\n", " "))
	_verifier(_auto.au_sol.size() == 2, "il ne se ramasse pas tout seul")
	_effacer_messages()
	await _touche(KEY_F)
	_verifier(_au_sol() == "" and sac.compter(A_NIVEAU) == 1 and sac.compter(POTION) == 25 and _sol._objets().is_empty(),
		"F ramasse tout, clé et quantité intactes (%s)" % _voir(sac))
	_verifier(_messages().count("Ramassé") == 2 and not _messages().contains("Trop loin"), _messages())

	await _glisser(grille.get_child(sac.cases().find({"cle": A_NIVEAU, "quantite": 1})), DECOR)
	await _attendre(1.2)
	await _touche(KEY_B)
	var ecran := root.get_camera_3d().unproject_position(_sol._objets()[0].global_position + Vector3.UP * 0.4)
	_bouton(ecran, true, MOUSE_BUTTON_RIGHT)
	_bouton(ecran, false, MOUSE_BUTTON_RIGHT)
	await _images()
	_verifier(sac.compter(A_NIVEAU) == 1 and _au_sol() == "", "un clic droit bref aussi")
	_verifier(fautes[0] == 0, "jamais en double, jamais absent, à chaque changement du sac")
	sac.change.disconnect(controler)

	# Repassé par le tirage du butin, il prendrait le niveau du héros à chaque fois (#248).
	_joueur.personnage.definir_niveau(40)
	await _preparer({A_NIVEAU: 1})
	var cles: Array = []
	for tour in 4:
		_sol.jeter(sac.cases().find({"cle": A_NIVEAU, "quantite": 1}), A_NIVEAU)
		await _attendre(1.2)
		if tour % 2 == 0:
			await _touche(KEY_F)
		else:
			_sol.fouiller(_sol._objets()[0])
		cles.append(sac.vers_dictionnaire())
	_verifier(cles.all(func(c: Dictionary) -> bool: return c == {A_NIVEAU: 1}),
		"jeté et repris 4 fois par un héros de niveau 40 : toujours %s" % [cles.back()])

	await _preparer({POTION: 3})
	await _glisser(grille.get_child(0), DECOR)
	await _attendre(1.2)
	for i in int(Catalogue.reglages_butin()["cases_sac"]):
		sac.ajouter("dague")
	await _touche(KEY_F)
	_verifier(_au_sol() == "potion_vie×3" and sac.compter(POTION) == 0 and _messages().contains("Sac plein"),
		"sac plein : il reste au sol (%s)" % _messages())
	var ici := corps.global_position
	sac.vider()
	await _aller(ici + Vector3(0, 30, 0))
	await _touche(KEY_F)
	_verifier(_au_sol() == "potion_vie×3", "de trop loin, F ne le prend pas")
	await _aller(ici)


func _tester_refus_de_jeter() -> void:
	print("\n-- Il revient à sa place --")
	var sac: Inventaire = _joueur.inventaire
	var grille := await _preparer({"epee:rare": 1, POTION: 4, DE_QUETE: 1})
	var avant := _voir(sac)
	var ailleurs := {
		"le bord du sac": _hud.get_node("Racine/PanneauSac/Marge/Contenu/Titre"),
		"la minimap": _scene.get_node("Minimap/ZoneMinimap/Cadre"),
		"une case de sort": _hud.barre_sorts.get_child(0),
		"la barre d'objets": _hud._barre_objets.get_child(2),
	}
	for nom in ailleurs:
		await _glisser(grille.get_child(0), ailleurs[nom])
		_verifier(_voir(sac) == avant and _au_sol() == "", "lâché sur %s" % nom)
	_verifier(not _sol._zone.visible, "sans glissement, rien ne gêne la souris")
	await _glisser(grille.get_child(2), DECOR)
	_verifier(_voir(sac) == avant and _au_sol() == "" and _messages().contains("quête"), "objet de quête : %s" % _messages())
	_debut_glisser(grille.get_child(1))
	sac.retirer(POTION, 4)
	await _images()
	_fin_glisser(DECOR)
	await _images()
	_verifier(_au_sol() == "", "bu pendant le glissement : rien ne tombe")
	_debut_glisser(grille.get_child(0))
	root.gui_cancel_drag()
	_bouton(DECOR, false)
	await _images()
	_verifier(sac.possede("epee:rare") and _au_sol() == "", "glissement annulé")
	await _glisser(_hud._barre_objets.get_child(2), DECOR)
	_verifier(_joueur.barre_objets[2] == "" and sac.possede("epee:rare") and _au_sol() == "",
		"de la barre d'objets : la case se vide comme avant, rien ne tombe")


func _tester_legendaire() -> void:
	print("\n-- Objet légendaire --")
	var sac: Inventaire = _joueur.inventaire
	var grille := await _preparer({LEGENDAIRE: 1})
	var question: ConfirmationDialog = _sol._question
	await _glisser(grille.get_child(0), DECOR)
	_verifier(question.visible and sac.possede(LEGENDAIRE) and _au_sol() == "",
		"une question d'abord : « %s »" % question.dialog_text.replace("\n", " "))
	question.get_cancel_button().pressed.emit()
	await _images()
	_verifier(not question.visible and sac.possede(LEGENDAIRE) and _au_sol() == "", "« Garder » : il reste dans le sac")
	await _glisser(grille.get_child(0), DECOR)
	question.get_ok_button().pressed.emit()
	await _images()
	_verifier(_au_sol() == LEGENDAIRE + "×1" and not sac.possede(LEGENDAIRE), "« Jeter » : il tombe")
	await _preparer({LEGENDAIRE: 1})
	await _glisser(grille.get_child(0), DECOR)
	sac.retirer(LEGENDAIRE)
	question.get_ok_button().pressed.emit()
	await _images()
	_verifier(_au_sol() == "", "vendu avant la réponse : rien ne tombe")


func _tester_coffre_ouvert() -> void:
	print("\n-- Coffre personnel ouvert --")
	await _preparer({"casque": 1})
	await _touche(KEY_B)
	_auto.coffre.vider()
	_auto.coffre.ajouter("dague")
	await _aller(_coffre.global_position + Vector3(0, 0.2, 3.0))
	await _touche(KEY_F)
	var dehors := Vector2(120, 400)
	await _glisser(_fenetre.grille_coffre.get_child(0), dehors)
	_verifier(_auto.coffre.possede("dague") and _au_sol() == "", "du coffre : il y reste")
	await _glisser(_fenetre.grille_sac.get_child(0), dehors)
	_verifier(_au_sol() == "casque×1" and _bien_pose(_sol._objets()[0].global_position) == "", "du sac : il tombe")
	await _touche(KEY_F)
	await _attendre(1.2)
	await _touche(KEY_F)
	_verifier(_joueur.inventaire.possede("casque") and _fenetre.est_ouverte(), "F ramasse et ouvre le coffre à la fois")
	await _touche(KEY_F)


# --- Où il se pose ------------------------------------------------------------

# "" ou ce qui ne va pas à cet endroit, vérifié sans objets_au_sol.gd.
func _bien_pose(point: Vector3) -> String:
	var espace := (_scene as Node3D).get_world_3d().direct_space_state
	var corps: CharacterBody3D = _scene.get_node("Player")
	var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.3, point + Vector3.DOWN * 0.3, 1, [corps.get_rid()]))
	if sol.is_empty():
		return "pas de sol"
	if point.y < PlaceDeCombat.NIVEAU_EAU:
		return "sous l'eau"
	var boule := SphereShape3D.new()
	boule.radius = 0.15
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boule
	demande.transform.origin = point + Vector3.UP * 0.3
	demande.collision_mask = 5
	demande.exclude = [corps.get_rid()]
	return "" if espace.intersect_shape(demande, 1).is_empty() else "dans un mur"


# Le héros partout sur la carte et dans le château, tourné dans tous les sens.
func _tester_places() -> void:
	print("\n-- Partout sur la carte --")
	await _preparer({})
	var corps: CharacterBody3D = _scene.get_node("Player")
	var chevalier: Node3D = corps.get_node("Knight")
	var espace := corps.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_sol._dernier_sol = null
	_sol.set_physics_process(false)
	var bilan := {"essais": 0, "poses": 0, "aucun": 0}
	var fautes: Array = []
	for i in 1500:
		var x := rng.randf_range(55.0, 125.0) if i % 2 == 0 else rng.randf_range(-140.0, 140.0)
		var z := rng.randf_range(-35.0, 35.0) if i % 2 == 0 else rng.randf_range(-140.0, 140.0)
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(x, rng.randf_range(2.0, 40.0), z), Vector3(x, -30.0, z), 1, [corps.get_rid()]))
		if sol.is_empty():
			continue
		corps.global_position = sol["position"]
		chevalier.global_rotation.y = rng.randf_range(0.0, TAU)
		if not _auto.position_valide(corps, corps.global_position):
			continue  # le héros ne tient pas là
		bilan["essais"] += 1
		var point = _sol.ou_poser()
		if point == null:
			bilan["aucun"] += 1
			continue
		bilan["poses"] += 1
		var faute := _bien_pose(point)
		if faute == "" and point.distance_to(corps.global_position) > 3.6:
			faute = "trop loin"
		# Il part à hauteur de poitrine, puis tombe : du haut d'un mur, à son pied.
		var main := corps.global_position + Vector3.UP
		var trajet := [main, Vector3(point.x, main.y, point.z), point + Vector3.UP * 0.1]
		for j in 2:
			if faute == "" and not espace.intersect_ray(PhysicsRayQueryParameters3D.create(
					trajet[j], trajet[j + 1], 1, [corps.get_rid()])).is_empty():
				faute = "derrière un mur"
		if faute != "":
			fautes.append([faute, corps.global_position, point])
	_verifier(fautes.is_empty() and bilan["poses"] > 500, "ni mur, ni eau, ni sous le sol : %s %s" % [bilan, fautes.slice(0, 5)])
	_sol.set_physics_process(true)


func _tester_vide_et_eau() -> void:
	print("\n-- Dans le vide, dans l'eau --")
	var sac: Inventaire = _joueur.inventaire
	var corps: CharacterBody3D = _scene.get_node("Player")
	var depart: Vector3 = _scene.get_node("SpawnPoint").global_position
	await _preparer({"epee:rare": 1, "casque": 1, "dague": 1})
	await _aller(depart + Vector3.UP)
	for i in 60:
		await physics_frame
	var sec = _sol._dernier_sol
	_verifier(sec != null and sec.distance_to(corps.global_position) < 1.0, "le dernier sol sûr est retenu (%s)" % sec)
	corps.global_position = depart + Vector3(0, 60, 0)
	_verifier(_sol.jeter(0, "epee:rare") and _au_sol_position(0).distance_to(sec) < 0.1,
		"en plein ciel : il se pose là où on a marché en dernier")
	_verifier(_messages().contains("marché en dernier"), "et c'est dit : %s" % _messages())
	corps.global_position = Vector3(100.0, 30.0, -105.0)  # au-dessus du lac
	var fond := corps.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		corps.global_position, corps.global_position + Vector3.DOWN * 60.0, 1, [corps.get_rid()]))
	corps.global_position = fond["position"]
	_verifier(fond["position"].y < PlaceDeCombat.NIVEAU_EAU, "le héros est au fond du lac (%.1f)" % fond["position"].y)
	_verifier(_sol.jeter(1, "casque") and _bien_pose(_au_sol_position(1)) == "", "dans l'eau : il se pose au sec")
	_sol._dernier_sol = null
	corps.global_position = depart + Vector3(0, 60, 0)
	_verifier(not _sol.jeter(2, "dague") and sac.possede("dague") and _auto.au_sol.size() == 2,
		"aucun sol sûr connu : il reste dans le sac")
	await _aller(depart + Vector3.UP)


func _au_sol_position(rang: int) -> Vector3:
	var p: Array = _auto.au_sol[rang]["position"]
	return Vector3(p[0], p[1], p[2])


# --- Recharger, mourir --------------------------------------------------------

func _tester_relecture() -> void:
	print("\n-- Quitter et revenir --")
	var grille := await _preparer({A_NIVEAU: 1, POTION: 7})
	for i in 40:
		await physics_frame
	await _glisser(grille.get_child(0), DECOR)
	await _glisser(grille.get_child(1), DECOR)
	var pose := _au_sol_position(0)
	_auto.au_sol[1]["position"] = [pose.x, pose.y + 40.0, pose.z]  # une île qui n'est plus là
	_auto.sauvegarder(_scene.get_node("Player").global_position, _joueur)
	_auto.demarrer()  # comme au lancement : tout vient du fichier
	reload_current_scene()
	await process_frame
	await _attendre_la_carte(false)
	_sol = _scene.get_node("Essais/ObjetsAuSol")
	for i in 40:
		await physics_frame
	var objets: Array = _sol._objets()
	_verifier(objets.size() == 2 and _au_sol() == A_NIVEAU + "×1, potion_vie×7" and not _joueur.inventaire.possede(POTION),
		"relus au sol : %s" % _au_sol())
	_verifier(objets[0].global_position.distance_to(pose) < 0.1 and objets[0].pret, "à la même place, prêts à être repris")
	_verifier(_bien_pose(objets[1].global_position) == "", "le sol a disparu sous l'autre : il se pose près du héros")


func _tester_mort() -> void:
	print("\n-- Mourir --")
	_auto.coffre.vider()
	_auto.coffre.ajouter("dague")
	_joueur.inventaire.ajouter(LEGENDAIRE)
	_verifier(_auto.au_sol.size() == 2, "deux objets au sol")
	_joueur.personnage.definir_pv(0)
	await _images()
	_verifier(_auto.au_sol.is_empty() and _sol._objets().is_empty(), "la mort efface ce qui est au sol")
	_verifier(not _sol.jeter(0, _joueur.inventaire.cases()[0]["cle"]) and _auto.au_sol.is_empty(), "mort, on ne jette rien")
	await _attendre_le_retour()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(not _lire()["partie"].has("au_sol") and _auto.coffre.possede("dague"), "le coffre, lui, est intact")


func _tester_sur_la_carte_de_jeu() -> void:
	print("\n-- La carte de jeu --")
	_auto.fermer_carte()
	_nettoyer()
	await _ouvrir(Cartes.CARTES["jeu"])
	_verifier(_scene.find_children("ObjetsAuSol*", "", true, false).is_empty(), "rien pour jeter")
	_joueur.inventaire.vider()
	_joueur.inventaire.ajouter("epee")
	await _touche(KEY_B)
	await _glisser(_hud.grille_objets.get_child(0), DECOR)
	_verifier(_joueur.inventaire.possede("epee") and _auto.au_sol.is_empty(), "lâché dans le décor : il revient")
	_auto.actif = false
