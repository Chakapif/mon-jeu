extends "res://scripts/test_repere_de_sa_carte.gd"
## =============================================================================
## test_retour_apres_la_11.gd — La nuit du siège finie, du village du Nord à la cour, à pied
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_retour_apres_la_11.gd
## Le héros part au siège depuis le village du Nord, comme dans la quête 11. L'aube venue, il grave la
## pierre : le jeu le rend au village. De là il rentre, aux touches, par la carte des chemins : la porte
## de guerre s'ouvre devant lui, puis la porte de la forteresse. Un seul repère à la fois, et c'est
## d'abord cette porte. Puis la même chose, la partie écrite au village, fermée et rouverte.
## Fabriqué : la nuit elle-même est passée. Code 1 si échec.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const VILLAGE := Vector3(95.0, 1.8, -367.0)
const PORTE_DE_GUERRE := Vector2(-75.0, -203.0)
const COUR := Vector3(66.5, 0.0, -8.0)


func _lancer() -> void:
	print("\n-- La nuit finie, le jeu le rend au village --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	sauvegarde.chemin = FICHIER
	sauvegarde._autre_chemin = FICHIER  # chaque carte relit sa partie, comme dans le jeu
	sauvegarde._automatique = true
	_effacer()
	await _ouvrir()
	Histoire.ici(current_scene).deroulement.preparer(11)
	_verifier(_jusqu_a_l_etape("nuit"), "l'étape de la nuit")
	await _au_village()
	if not sauvegarde.en_visite():
		_verifier(sauvegarde.partir_en_visite("grand_siege"), "il part au siège, du village")
	await _attendre("grand_siege")
	root.get_node("Joueur").personnage.immortel = true
	_verifier(_jusqu_a_l_etape("roland"), "l'aube, la pierre")
	await _graver()
	await _attendre("essai")
	_jusqu_a_l_etape("cour")  # ce que la 12 demande d'abord au nord : test_lieux_relies.gd
	var heros := _heros()
	var rendu := Vector2(heros.global_position.x - VILLAGE.x, heros.global_position.z - VILLAGE.z).length()
	_verifier(int(_d().quete_en_cours().get("numero", 0)) == 12 and rendu < 30.0, "la 12 commence, il est au village : %s, étape %s" % [heros.global_position.snappedf(0.1), _d().cle_de_l_etape()])
	await _rentrer_a_pied("rendu par le jeu")

	print("\n-- La partie écrite au village, fermée, rouverte --")
	await _au_village()
	_verifier(sauvegarde._sauvegarder_partie(), "elle s'écrit")
	sauvegarde.conclure()
	change_scene_to_file("res://scenes/accueil.tscn")
	await _secondes(0.5)
	sauvegarde.fermer_carte()
	await _ouvrir()
	await _rentrer_a_pied("partie rouverte")
	_effacer()
	_verifier(_nb >= 14, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _effacer() -> void:
	for fichier: String in [FICHIER, FICHIER + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)


func _ouvrir() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").personnage.immortel = true


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _d():
	return Histoire.ici(current_scene).deroulement


# Le pays du Nord se pose quand on s'en approche : le héros attend son sol.
func _au_village() -> void:
	for i in 200:
		_heros().velocity = Vector3.ZERO
		_heros().global_position = VILLAGE
		_heros().reset_physics_interpolation()
		await _images_vraies(30)
		if _heros().is_on_floor() and _heros().global_position.y > 0.5:
			break
	await _secondes(1.0)


# Un chargement en tâche de fond suit le temps vrai.
func _images_vraies(n: int) -> void:
	for i in n:
		await physics_frame
		OS.delay_msec(2)


func _graver() -> void:
	for i in 60 * 5:
		await physics_frame
		if current_scene.get_node_or_null("PierreDeRoland") != null:
			break
	var pierre := current_scene.get_node_or_null("PierreDeRoland") as Node3D
	_verifier(pierre != null, "la pierre est là")
	if pierre == null:
		return
	_heros().velocity = Vector3.ZERO
	_heros().global_position = pierre.global_position + pierre.global_basis.z * 1.5 + Vector3.UP * 0.2
	for i in 60 * 200:
		await physics_frame
		if current_scene == null or current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
			break


# Le héros suit la carte des chemins jusqu'à la cour. Une porte fermée s'ouvre avec F.
func _rentrer_a_pied(quand: String) -> void:
	await _secondes(2.0)
	var ecran: Node = EcranHistoire.ici(current_scene)
	ecran._rafraichir_objectif()
	var buts := get_nodes_in_group(EcranHistoire.GROUPE_BUT).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	var but: Vector3 = buts[0].global_position if buts.size() > 0 else Vector3.INF
	_verifier(buts.size() == 1 and Vector2(but.x, but.z).distance_to(PORTE_DE_GUERRE) < 12.0, "%s : un seul repère, la porte de guerre (%s) ; « %s », « %s »" % [quand, but.snappedf(1.0), ecran.objectif_ecrit(), ecran.endroit()])
	var temps := await _marcher(Vector3(PORTE_DE_GUERRE.x, 0.0, PORTE_DE_GUERRE.y - 7.0), 90.0)
	_verifier(temps >= 0.0, "%s : du village à la porte de guerre, à pied, en %.0f s" % [quand, temps])
	temps = await _marcher(Vector3(PORTE_DE_GUERRE.x, 0.0, PORTE_DE_GUERRE.y + 12.0), 30.0, true)
	_verifier(temps >= 0.0, "%s : elle s'ouvre, il la passe" % quand)
	await _secondes(1.0)
	ecran._poser_le_but()
	buts = get_nodes_in_group(EcranHistoire.GROUPE_BUT).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	_verifier(buts.size() <= 1 and (buts.is_empty() or Vector2(buts[0].global_position.x, buts[0].global_position.z).distance_to(PORTE_DE_GUERRE) > 20.0), "%s : la porte passée, le repère est le but de l'étape (« %s »)" % [quand, ecran.endroit()])
	temps = await _marcher(COUR, 150.0)
	_verifier(temps >= 0.0, "%s : jusque dans la cour, en %.0f s (%s)" % [quand, temps, _heros().global_position.snappedf(0.1)])


# Les secondes de marche jusqu'à [param la], -1 s'il n'y arrive pas. [param droit] : sans la carte des chemins.
func _marcher(la: Vector3, secondes: float, droit := false) -> float:
	var navigation := Navigation.pour(current_scene)
	for i in 200:
		if navigation.est_prete():
			break
		await _images_vraies(30)
	var heros := _heros()
	var route := PackedVector3Array()
	var avant := heros.global_position
	for i in int(secondes * 60.0):
		if Vector2(la.x - heros.global_position.x, la.z - heros.global_position.z).length() < 4.0:
			Input.action_release("avancer")
			return i / 60.0
		if i % 60 == 0:
			route = PackedVector3Array([la]) if droit else navigation.chemin_complet(heros.global_position, la)
			if route.is_empty() or Vector2(route[-1].x - la.x, route[-1].z - la.z).length() > 4.0:
				route.append(la)
			if i > 0 and heros.global_position.distance_to(avant) < 1.0:
				Input.action_press("fouiller")
				await _images_vraies(2)
				Input.action_release("fouiller")
			avant = heros.global_position
			OS.delay_msec(20)
		while route.size() > 1 and Vector2(route[0].x - heros.global_position.x, route[0].z - heros.global_position.z).length() < 1.2:
			route.remove_at(0)
		var vers := route[0] - heros.global_position
		heros.tourner(angle_difference(heros.cap, atan2(vers.x, vers.z)))
		Input.action_press("avancer")
		await physics_frame
	Input.action_release("avancer")
	print("        arrêté en %s, à %.0f m" % [heros.global_position.snappedf(0.1), heros.global_position.distance_to(la)])
	return -1.0
