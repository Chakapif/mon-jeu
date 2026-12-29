extends SceneTree
## =============================================================================
## test_apparition_gardiens.gd — Où sortent les gardiens des îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_apparition_gardiens.gd
## Carte d'essai : loin des ponts, sans arbre ni rocher sur le chemin. Rejoue le blocage
## vu en jeu sur l'île 3 : même arrivée du joueur, même place du gardien. Les autres
## cartes gardent leur règle : à l'opposé du joueur.

const Cartes := preload("res://scripts/cartes.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const Apparition := preload("res://scripts/apparition_gardien.gd")
const DU_PONT := 4.0  # mètres, au moins, entre le portail et l'arrivée d'un pont
const PRIS := Vector3(127.8, 28.0, -158.7)      # là où il restait coincé
const JOUEUR_ALORS := Vector3(136.0, 28.0, -145.2)

var _echecs := 0
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("\n-- Jeanzantest --")
	await _ouvrir("jeanzantest")
	await _installer_les_iles()
	_verifier(Realistes.apparition().is_empty(), "règle éteinte")
	for i: int in _gardiens.barrieres:
		var ici := _entree(i)
		_gardiens.commencer(i, ici)
		_verifier(_gardiens._portail.global_position.distance_to(_a_l_oppose(i, ici)) < 0.01, "île %d : à l'opposé du joueur" % i)
		_gardiens.reinitialiser()

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	await _installer_les_iles()
	var largeur: float = Realistes.apparition()["largeur_m"]
	for i: int in _gardiens.barrieres:
		var centre: Vector3 = _iles.to_global(_iles.centre(i))
		var rayon: float = _iles.positions[i].w
		var bouts := Apparition.passages(_iles, i)
		_verifier(bouts.size() >= 2, "île %d : %d passages" % [i, bouts.size()])
		var pire := INF
		var trouvees := 0
		var essais := 0
		for a in 12:
			var ici := centre + Vector3.BACK.rotated(Vector3.UP, a * TAU / 12.0) * (rayon - 0.6)
			var place := Apparition.chercher(_iles, i, ici)
			essais += 1
			if place == Vector3.INF:
				continue
			trouvees += int(Apparition.degage(_iles, centre, place, largeur) and Apparition.a_plat(place, centre) <= rayon - 2.0 + 0.01)
			for bout in bouts:
				pire = minf(pire, Apparition.a_plat(place, bout))
		_verifier(trouvees == essais, "île %d : une place libre, d'où que vienne le joueur (%d sur %d)" % [i, trouvees, essais])
		_verifier(pire >= DU_PONT, "île %d : jamais devant un pont (%.1f m au plus près)" % [i, pire])
	await _le_blocage()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_blocage() -> void:
	var centre: Vector3 = _iles.to_global(_iles.centre(3))
	_verifier(not Apparition.degage(_iles, centre, _a_l_oppose(3, _entree(3)), 4.0) and
		Apparition.a_plat(_a_l_oppose(3, _entree(3)), PRIS) < 4.0, "l'ancienne place, à côté du point du blocage, n'est pas libre")
	for id: String in _gardiens.reglages["monstres"].keys():
		_gardiens.reinitialiser()
		await _images(5)
		_gardiens.tirage["3"] = id
		_joueur.global_position = _entree(3)
		_joueur.velocity = Vector3.ZERO
		for i in 600:
			await physics_frame
			if _gardiens.gardien != null and _gardiens.gardien.actif:
				break
		var bete: Node3D = _gardiens.gardien
		if bete == null or bete.donnees["id"] != id:
			_verifier(false, "%s : pas venu" % id)
			continue
		bete._attente = 99.0
		_joueur.global_position = JOUEUR_ALORS
		var portee := float(bete.reglage["portee_m"])
		var secondes := 0.0
		var immobile := 0.0
		var pire := 0.0
		while secondes < 10.0 and Apparition.a_plat(bete.global_position, JOUEUR_ALORS) > portee:
			_joueur.global_position = JOUEUR_ALORS
			_joueur.velocity = Vector3.ZERO
			var avant := bete.global_position
			await physics_frame
			secondes += 1.0 / 60.0
			immobile = immobile + 1.0 / 60.0 if bete.global_position.distance_to(avant) < 0.005 else 0.0
			pire = maxf(pire, immobile)
		_verifier(secondes < 10.0 and pire < 0.5, "%s rejoint le joueur en %.1f s, arrêté %.1f s au plus" % [id, secondes, pire])


# Là où le joueur pose le pied en arrivant : au bout du premier passage de l'île.
func _entree(i: int) -> Vector3:
	var centre: Vector3 = _iles.to_global(_iles.centre(i))
	return Apparition.passages(_iles, i)[0].move_toward(centre, 1.0) + Vector3.UP * 0.1


func _a_l_oppose(i: int, joueur: Vector3) -> Vector3:
	var centre: Vector3 = _iles.to_global(_iles.centre(i))
	var loin := ((centre - joueur) * Vector3(1, 0, 1)).normalized()
	return centre + loin * (float(_iles.positions[i].w) - 2.0)


# Des îles à elles, sans le reste des combats.
func _installer_les_iles() -> void:
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.invulnerable = true
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	current_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(10)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
