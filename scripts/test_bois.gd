extends SceneTree
## Tests headless de la coupe du bois :
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_bois.gd

const Apparition := preload("res://scripts/apparition.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _bucheron: Node
var _sac: Inventaire


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	var auto: Node = root.get_node("Sauvegarde")
	var chemin := "user://test_bois.json"
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = chemin
	auto.demarrer()
	await _ouvrir_scene()
	_verifier(_sac.compter("hache_bucheron") == 1, "la hache est dans le sac dès le début")
	# Un arbre de chaque rangement : dessin propre, et paquet de la forêt lointaine.
	await _tester_coupe(_scene.get_node("DecorsForest/Tree_01"), true)
	await _tester_coupe(_scene.get_node("ForestFar/TreeFar_001"), false)
	await _tester_un_arbre_disparu()
	await _tester_refus_et_interruption()
	await _tester_priorite()
	await _tester_marchand_et_vitesse()
	await _tester_sauvegarde()
	auto.actif = false
	await _tester_cartes()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _secondes(s: float) -> void:
	await _images(int(s * Engine.physics_ticks_per_second))


func _ouvrir_scene(carte := "res://scenes/essai.tscn") -> void:
	_scene = load(carte).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _suivre_la_scene(_scene)


# [param scene] : ouverte par le test, ou rechargée par le jeu.
func _suivre_la_scene(scene: Node) -> void:
	_scene = scene
	await _images(5)
	_joueur = _scene.get_node("Player")
	_bucheron = _scene.get_node_or_null("Bucheron")
	_sac = root.get_node("Joueur").inventaire
	# Les ennemis se tiennent tranquilles : ils ne doivent pas interrompre.
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var nav := Navigation.pour(_scene)
	while not nav.est_prete():
		await _images(10)


# Le système « bois » est éteint sur la carte de jeu, allumé sur l'essai.
func _tester_cartes() -> void:
	print("\n-- Carte de jeu, puis retour à l'essai --")
	var auto: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	# Une partie de la carte de jeu qui contient déjà une hache.
	auto._automatique = true
	auto._autre_chemin = "user://cartes.json"
	for carte in ["jeu", "essai"]:
		var fichier: String = auto.chemin_de(carte)
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = auto.chemin_de("jeu")
	joueur.reinitialiser()  # sans le bois des essais précédents
	auto.demarrer()
	joueur.inventaire.ajouter("hache_bucheron", 2)
	joueur.inventaire.ajouter("potion_vie", 3)
	auto.sauvegarder(Vector3(0.0, 1.0, 0.0), joueur)
	auto.fermer_carte()

	await _ouvrir_scene("res://scenes/main.tscn")
	_verifier(not Catalogue.systeme_actif("bois") and _sac.compter("hache_bucheron") == 2
		and _sac.compter("potion_vie") == 3, "jeu : les haches enregistrées restent dans le sac")
	_verifier(not _scene.has_node("Bucheron"), "jeu : pas de bûcheron")
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_01")
	await _devant(arbre)
	var camera := root.get_camera_3d()
	var visee := arbre.global_position + Vector3.UP * 1.5
	camera.look_at(visee)
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(camera.unproject_position(visee))
	await _secondes(6.0)
	_verifier(Arbres.est_debout(arbre) and _sac.compter("buche") == 0, "jeu : le clic ne coupe rien")
	_scene.free()
	auto.fermer_carte()

	await _ouvrir_scene()
	_verifier(Catalogue.systeme_actif("bois") and _sac.compter("hache_bucheron") == 1,
		"essai : l'autre partie n'a que la sienne")
	arbre = _scene.get_node("DecorsForest/Tree_01")
	await _devant(arbre)
	_verifier(_bucheron.couper(arbre), "essai : on coupe")
	_scene.free()
	auto.fermer_carte()
	_verifier(_sac.compter("hache_bucheron") == 0 and _sac.compter("buche") == 0,
		"en quittant la carte, rien ne reste en mémoire")


func _devant(arbre: Node3D, ecart := 0.8) -> void:
	var cote := Vector3(Arbres.rayon_tronc(arbre) + ecart, 0.0, 0.0)
	_joueur.global_position = arbre.global_position + cote + Vector3.UP * 0.3
	_joueur.velocity = Vector3.ZERO
	await _secondes(0.6)


func _sur_la_carte(arbre: Node3D) -> float:
	var carte: RID = Navigation.pour(_scene)._carte
	var proche := NavigationServer3D.map_get_closest_point(carte, arbre.global_position)
	return Vector2(proche.x - arbre.global_position.x, proche.z - arbre.global_position.z).length()


func _tester_coupe(arbre: StaticBody3D, par_clic: bool) -> void:
	print("\n-- Couper %s --" % arbre.name)
	await _devant(arbre)
	var taille := Arbres.hauteur(arbre)
	var buches: int = _bucheron.buches_de(arbre)
	_verifier(taille > 3.0 and buches >= int(_bucheron.reglages["buches_petit"]), "%.1f m de haut : %d bûches" % [taille, buches])
	var avant := _sac.compter("buche")
	var loin_avant := _sur_la_carte(arbre)
	_verifier(loin_avant > 0.5, "debout : la carte contourne le tronc (%.2f m)" % loin_avant)

	if par_clic:
		var camera := root.get_camera_3d()
		var visee := arbre.global_position + Vector3.UP * 1.5
		camera.look_at(visee)
		_scene.get_node("Dialogue").clic_dans_le_vide.emit(camera.unproject_position(visee))
	else:
		_bucheron.couper(arbre)
	_verifier(_bucheron.coupe_en_cours(), "la coupe commence" + (" au clic" if par_clic else ""))
	var squelette: Node = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_verifier(squelette.has_node("HacheBucheron"), "la hache est en main")
	await _secondes(float(_bucheron.reglages["duree_coup"]) * 4.0 + float(_bucheron.reglages["delai_impact"]) + 0.2)
	_verifier(not _bucheron.coupe_en_cours() and not Arbres.est_debout(arbre), "au 5e coup il ne bloque plus")
	_verifier(_scene.has_node("Souche") and _sac.compter("buche") == avant, "souche en place, pas encore de bois")
	await _secondes(float(_bucheron.reglages["duree_chute"]) + 0.3)
	_verifier(_sac.compter("buche") == avant + buches, "au sol : %d bûches dans le sac" % (_sac.compter("buche") - avant))
	var apres := _sur_la_carte(arbre)
	_verifier(apres < 0.2, "coupé : la carte passe à sa place (%.2f m)" % apres)
	var nav := Navigation.pour(_scene)
	var p := arbre.global_position
	var traverse: PackedVector3Array = nav.chemin(p + Vector3(-3, 0, 0), p + Vector3(3, 0, 0))
	var longueur := 0.0
	for i in range(1, traverse.size()):
		longueur += traverse[i].distance_to(traverse[i - 1])
	_verifier(longueur > 4.0 and longueur < 7.0, "un chemin de 6 m à travers mesure %.1f m" % longueur)
	await _secondes(float(_bucheron.reglages["duree_au_sol"]) + float(_bucheron.reglages["duree_fumee"]) + 2.0)
	for reste in get_nodes_in_group("effets_bois"):
		print("reste : ", reste)
	_verifier(get_nodes_in_group("effets_bois").is_empty(), "fumée, copeaux et sons retirés")

	# Repousse, jamais sur un personnage.
	_joueur.global_position = arbre.global_position + Vector3(0.3, 0.5, 0.0)
	_bucheron._coupes[arbre]["reste"] = 0.0
	await _images(3)
	_verifier(not Arbres.est_debout(arbre), "le joueur est dessus : il attend")
	await _devant(arbre, 3.0)
	_bucheron._coupes[arbre]["reste"] = 0.0
	await _images(30)  # la carte se met à jour quelques images après
	_verifier(Arbres.est_debout(arbre) and not _scene.has_node("Souche"), "il repousse, sans souche")
	_verifier(absf(_sur_la_carte(arbre) - loin_avant) < 0.05, "repoussé : la carte le contourne de nouveau (%.2f m)" % _sur_la_carte(arbre))
	_verifier(Arbres.hauteur(arbre) > taille - 0.01, "dessin intact")


# Un arbre libéré par autre chose pendant qu'il attend de repousser : oublié sans erreur, et
# les autres repoussent toujours.
func _tester_un_arbre_disparu() -> void:
	print("-- Un arbre disparu pendant qu'il attend --")
	var perdu: StaticBody3D = _scene.get_node("ForestFar/TreeFar_002")
	var voisin: StaticBody3D = _scene.get_node("ForestFar/TreeFar_003")
	for arbre: StaticBody3D in [perdu, voisin]:
		_verifier(_bucheron.renverser(arbre, Vector3.FORWARD), "%s est couché" % arbre.name)
	await _secondes(0.5)
	var souche: Node3D = _bucheron._coupes[perdu]["souche"]
	var ici := perdu.global_position
	perdu.free()
	_verifier(not _bucheron.revient_dans(Rect2(ici.x - 0.1, ici.z - 0.1, 0.2, 0.2)), "rien ne reviendra à sa place")
	await _images(3)
	_verifier(_bucheron._coupes.keys() == [voisin] and not is_instance_valid(souche), "il est oublié, sa souche aussi ; le voisin attend encore")
	_bucheron._coupes[voisin]["reste"] = 0.0
	await _images(5)
	_verifier(_bucheron._coupes.is_empty() and Arbres.est_debout(voisin), "le voisin repousse")


func _tester_refus_et_interruption() -> void:
	print("\n-- Refus et interruption --")
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_02")
	await _devant(arbre, 4.0)
	_verifier(not _bucheron.couper(arbre), "trop loin")
	await _devant(arbre)
	_sac.retirer("hache_bucheron")
	_verifier(not _bucheron.couper(arbre), "sans hache")
	_sac.ajouter("hache_bucheron")
	var avant := _sac.vers_dictionnaire()
	_sac.ajouter("epee", 24)
	_verifier(not _bucheron.couper(arbre) and Arbres.est_debout(arbre), "sac plein : l'arbre reste")
	_sac.charger_dictionnaire(avant)

	_bucheron.couper(arbre)
	await _secondes(1.5)
	_joueur.global_position += Vector3(0.5, 0.0, 0.0)
	await _images(2)
	_verifier(not _bucheron.coupe_en_cours() and Arbres.est_debout(arbre), "bouger interrompt")
	_verifier(_scene.find_children("*", "Node3D", false, false).filter(func(n: Node) -> bool: return n.name == "Souche").is_empty()
		and Arbres.est_dessine(arbre), "l'arbre est intact")
	await _devant(arbre)
	_bucheron.couper(arbre)
	await _secondes(0.5)
	root.get_node("Joueur").personnage.modifier_pv(-1)
	await _images(2)
	_verifier(not _bucheron.coupe_en_cours(), "être touché interrompt")


func _tester_priorite() -> void:
	print("\n-- Un ennemi passe avant l'arbre --")
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_02")
	await _devant(arbre)
	# Un ennemi à lui : ceux de la carte dorment parfois sous terre, sans corps (champ_des_morts.gd).
	var ennemi: Node3D = Apparition.creer("squelette_guerrier")
	ennemi.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	_scene.get_node("Ennemis").add_child(ennemi)
	var camera := root.get_camera_3d()
	var visee := arbre.global_position + Vector3.UP * 1.5
	camera.look_at(visee)
	ennemi.global_position = camera.global_position.lerp(visee, 0.7) + Vector3.DOWN
	await _images(2)
	var point := camera.unproject_position(visee)
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(point)
	_verifier(not _bucheron.coupe_en_cours()
		and _joueur.get_node("Ciblage").cible_actuelle() == ennemi, "l'ennemi devient la cible, pas de coupe")

	# Un corps à portée passe avant l'arbre ; trop loin, il ne gêne pas.
	ennemi.subir_degats(100000)
	ennemi.butin = {"id": "potion_vie", "rarete": "commun", "quantite": 1}
	ennemi.global_position = _joueur.global_position + Vector3(0.0, -0.3, 1.5)
	await _images(2)
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(camera.unproject_position(ennemi.global_position + Vector3.UP * 0.5))
	_verifier(not _bucheron.coupe_en_cours(), "un corps à portée passe avant l'arbre")
	var butin: Node = _scene.get_node("ButinJoueur")
	ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, 12.0)
	await _images(2)
	_verifier(not butin.clic_pour_un_corps(camera.unproject_position(visee)), "un corps au loin ne gêne pas la coupe")

	# Le même corps, loin derrière le tronc, sur la ligne de vue : trop loin, il ne compte
	# que s'il est vraiment visé. Le clic est pour l'arbre, rien à dire du corps.
	camera.look_at(visee)
	ennemi.global_position = visee + (visee - camera.global_position).normalized() * 12.0 + Vector3.DOWN * 0.5
	await _images(2)
	point = camera.unproject_position(visee)
	_verifier(butin.corps_sous(point) == ennemi, "un corps loin derrière l'arbre, sous le clic")
	await _cliquer_a_droite(point)
	_verifier(_bucheron.coupe_en_cours() and not _textes().contains("Trop loin pour fouiller"),
		"on coupe, sans « Trop loin pour fouiller » (%s)" % _textes())
	_bucheron.interrompre()
	# Sans arbre sous le clic, le message reste utile.
	ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, 12.0)
	camera.look_at(ennemi.global_position + Vector3.UP * 0.5)
	await _images(2)
	await _cliquer_a_droite(camera.unproject_position(ennemi.global_position + Vector3.UP * 0.5))
	_verifier(not _bucheron.coupe_en_cours() and _textes().contains("Trop loin pour fouiller"),
		"sans arbre, le corps répond « Trop loin pour fouiller » (%s)" % _textes())


## Un vrai clic droit bref : tout ce qui écoute la souris le reçoit.
func _cliquer_a_droite(point: Vector2) -> void:
	for ligne in _scene.get_node("ButinJoueur")._messages.get_children():
		ligne.free()
	for appui in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appui
		clic.position = point
		clic.global_position = point
		root.push_input(clic, true)
	await _images(2)


func _textes() -> String:
	return " | ".join(_scene.get_node("ButinJoueur")._messages.get_children().map(
		func(ligne: Label) -> String: return ligne.text))


func _tester_marchand_et_vitesse() -> void:
	print("\n-- Gaspard, les PNJ et la course --")
	var donnees: Node = root.get_node("Joueur")
	_verifier(donnees.marchand.vendre("hache_bucheron", _sac) != "" and _sac.compter("hache_bucheron") == 1,
		"Gaspard n'achète pas la hache")
	var pieces := _sac.pieces
	var buches := _sac.compter("buche")
	_verifier(donnees.marchand.vendre("buche", _sac) == "" and _sac.compter("buche") == buches - 1
		and _sac.pieces - pieces == 5, "une bûche vendue %d cuivre" % (_sac.pieces - pieces))

	# Un PNJ devant un arbre : le clic lui parle, il ne coupe pas.
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_02")
	await _devant(arbre)
	var gaspard: Node3D = _scene.get_node("Pnjs/Gaspard")
	var poste := gaspard.global_position
	var camera := root.get_camera_3d()
	var visee := arbre.global_position + Vector3.UP * 1.5
	camera.look_at(visee)
	gaspard.global_position = camera.global_position.lerp(visee, 0.7) + Vector3.DOWN
	await _images(2)
	camera.look_at(visee)
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = camera.unproject_position(visee)
		_scene.get_node("Dialogue")._unhandled_input(clic)
	_verifier(not _bucheron.coupe_en_cours(), "un PNJ sous le clic passe avant l'arbre")
	gaspard.global_position = poste

	# À la vitesse de course, au clavier : partir arrête la coupe tout de suite.
	await _devant(arbre)
	_verifier(_bucheron.couper(arbre), "la coupe reprend")
	await _secondes(1.2)
	var depart := _joueur.global_position
	Input.action_press("reculer")
	await _secondes(0.2)
	Input.action_release("reculer")
	# Un tronc voisin peut l'arrêter tôt : un demi-mètre suffit à montrer le départ.
	_verifier(not _bucheron.coupe_en_cours() and Arbres.est_debout(arbre)
		and depart.distance_to(_joueur.global_position) > 0.5, "courir (%.0f m/s) interrompt" % _joueur.vitesse)


func _tester_sauvegarde() -> void:
	print("\n-- Sauvegarde --")
	var nombre := _sac.compter("buche")
	var auto: Node = root.get_node("Sauvegarde")
	auto.demander_sauvegarde()
	await _secondes(1.0)
	_scene.free()
	_sac.vider()
	auto.demarrer()
	await _ouvrir_scene()
	_verifier(nombre > 0 and _sac.compter("buche") == nombre and _sac.compter("hache_bucheron") == 1,
		"relu : %d bûches et une seule hache" % _sac.compter("buche"))
	_scene.free()
