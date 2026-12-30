extends SceneTree
## =============================================================================
## test_muraille.gd — La muraille, le chemin du lac, et les deux autres cartes intactes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_muraille.gd
## Sans écran, on ne juge pas l'image.

const Cartes := preload("res://scripts/cartes.gd")
const Muraille := preload("res://scripts/muraille.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> Node:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene


func _hauteur(carte: Node, x: float, z: float) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -20.0, z), 1)
	rayon.exclude = [carte.get_node("Player").get_rid()]
	var touche := (carte as Node3D).get_world_3d().direct_space_state.intersect_ray(rayon)
	return touche.position.y if not touche.is_empty() else NAN


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	print("\n-- Carte d'essai --")
	var carte := await _ouvrir("essai")
	var mur: Node = carte.get_node("Essais/Muraille")
	var r: Dictionary = mur.reglages
	_verifier(carte.scene_file_path == Cartes.CARTES["essai"]["scene"], "le nœud Muraille de la carte d'essai est là")
	_verifier(mur.pieces.has("muraille_pan_a") and mur.pieces["muraille_coin"].size() == 4
		and mur.pieces["muraille_tour"].size() > 25, "%d tours, 4 coins" % mur.pieces["muraille_tour"].size())
	_verifier((mur.pieces["muraille_pan_a"] + mur.pieces["muraille_pan_b"]).all(func(ou: Transform3D) -> bool:
		return ou.basis.get_scale().x > 0.7 and ou.basis.get_scale().x < 1.4), "les pans se suivent sans se chevaucher")

	print("\n-- On n'en sort pas --")
	var espace := (carte as Node3D).get_world_3d().direct_space_state
	for sens: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var trous := 0
		for i in range(-195, 196, 5):
			for haut: float in [3.0, 30.0, 60.0]:
				var depart := sens * 185.0 + sens.cross(Vector3.UP) * i + Vector3.UP * haut
				var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(depart, depart + sens * 40.0, 1 | 2 | 4))
				trous += int(touche.is_empty())
		_verifier(trous == 0, "vers %s : aucun trou, de 3 à 60 m de haut" % sens)

	var restes := 0
	for x in range(-245, 246, 5):
		for z in range(-245, 246, 5):
			if maxf(absf(x), absf(z)) > float(r["ligne"]) + float(r["epaisseur"]) / 2.0:
				restes += int(not is_nan(_hauteur(carte, x, z)))
	_verifier(restes == 0, "derrière le mur, rien où tenir debout (%d endroits)" % restes)

	print("\n-- Le sol --")
	_verifier(_hauteur(carte, 0.0, -198.0) < 1.5 and _hauteur(carte, -198.0, 60.0) < 1.5, "la montagne du bord est rabotée")
	for chemin: Dictionary in r["relief"]["chemins"]:
		var pire := 0.0
		var points: Array = chemin["points"]
		for i in range(1, points.size() - 1):
			pire = maxf(pire, absf(_hauteur(carte, points[i][0], points[i][1])))
		_verifier(pire < 0.6, "chemin %s : plat, à %.2f m près" % [chemin["nom"], pire])
	var flottants := []
	for corps: StaticBody3D in carte.find_children("Rocher*", "StaticBody3D", true, false) + carte.find_children("Tree*", "StaticBody3D", true, false):
		var p := corps.global_position
		if absf(mur.ecart(p.x, p.z)) > 0.05 and p.y > mur._lire(mur._apres, p.x, p.z) + 0.6:
			flottants.append(corps.name)
	_verifier(flottants.is_empty(), "aucun arbre ni rocher en l'air %s" % [flottants])

	print("\n-- Personne derrière le mur --")
	var postes: Array = get_first_node_in_group("postes_ennemis").obtenir_postes()
	var dehors := postes.filter(func(p: Dictionary) -> bool:
		return maxf(absf(p["position"].x), absf(p["position"].z)) > float(r["ligne"]) - 10.0)
	_verifier(postes.size() >= 80 and dehors.is_empty(), "%d postes d'ennemis, tous dans la muraille" % postes.size())
	var mal_poses: Array = r["postes"].keys().filter(func(nom: String) -> bool:
		var ou: Array = r["postes"][nom]
		return not absf(_hauteur(carte, ou[0], ou[2]) - ou[1]) < 0.5)
	_verifier(mal_poses.is_empty(), "les %d ramenés sont posés sur le sol %s" % [r["postes"].size(), mal_poses])

	print("\n-- Les ennemis passent --")
	var nav := Navigation.pour(carte)
	while not nav.est_prete():
		await physics_frame
	var route: PackedVector3Array = NavigationServer3D.map_get_path(nav._carte, Vector3(57.0, 0.2, -10.0), Vector3(73.0, 0.2, -76.0), true)
	_verifier(route.size() > 1 and route[-1].distance_to(Vector3(73.0, 0.2, -76.0)) < 3.0, "de la grande porte au lac, par le chemin")

	print("\n-- Une porte ouverte --")
	var place := -75.0
	var porte: Node3D = mur.get_node("PorteDuNord")
	_verifier(absf(porte.global_position.x - place) < 0.1 and absf(porte.global_position.z + 203.0) < 0.1, "la porte de guerre est dans le mur du nord")
	_verifier(get_nodes_in_group("portes_de_guerre").all(func(p: Node) -> bool: return not p.ouverte and not p.peut_s_ouvrir()),
		"sans pays derrière, elle est fermée et le reste")
	_verifier(get_nodes_in_group("portes_de_guerre").size() == 3, "trois portes : au nord, à l'est et à l'ouest")
	for barree: Array in [["Porte de l'Est", Vector3(203.0, 0.0, 42.0)], ["Porte de l'Ouest", Vector3(-203.0, 0.0, 60.0)]]:
		var elle: Node3D = get_nodes_in_group("portes_de_guerre").filter(func(p: Node) -> bool: return p.fiche["nom"] == barree[0])[0]
		var dedans := elle.global_basis.z  # vers la carte
		_verifier(elle.global_position.distance_to(barree[1]) < 0.1 and dedans.dot(-elle.global_position.normalized()) > 0.9, "%s : à sa place, tournée vers la carte" % barree[0])
		_verifier(not elle.fiche.has("mene_a"), "%s : ne mène nulle part, ne s'ouvre jamais" % barree[0])
		var libre := true
		var ferme := true
		for x: float in [-3.0, 0.0, 3.0]:
			var devant := elle.global_position + elle.global_basis.x * x + Vector3.UP * 1.5
			libre = libre and espace.intersect_ray(PhysicsRayQueryParameters3D.create(devant + dedans * 14.0, devant + dedans * 4.0, 1 | 4)).is_empty()
			ferme = ferme and not espace.intersect_ray(PhysicsRayQueryParameters3D.create(devant + dedans * 4.0, devant - dedans * 8.0, 1)).is_empty()
		_verifier(libre, "%s : rien devant elle" % barree[0])
		_verifier(ferme, "%s : on n'y passe pas" % barree[0])
	var passe := func(x: float, haut: float) -> bool:
		return espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, haut, -190.0), Vector3(x, haut, -215.0), 1 | 2 | 4)).is_empty()
	_verifier(not passe.call(place, 3.0) and not passe.call(place - 3.5, 3.0) and not passe.call(place + 3.5, 3.0), "fermée, on n'y passe pas")
	porte.mettre(true)
	await physics_frame
	await physics_frame
	_verifier(passe.call(place, 3.0) and passe.call(place - 2.2, 3.0) and passe.call(place + 2.2, 3.0), "ouverte, on y passe")
	_verifier(not passe.call(place - 6.0, 3.0) and not passe.call(place + 6.0, 3.0) and not passe.call(place, 12.0)
		and not passe.call(place, 60.0) and not passe.call(163.5, 3.0), "mais ni à côté, ni au-dessus, ni par l'arche de la rivière")

	for autre: String in ["jeu", "jeanzantest"]:
		print("\n-- Carte « %s » --" % autre)
		carte = await _ouvrir(autre)
		var absent := carte.get_node_or_null("Essais/Muraille")
		_verifier(not Catalogue.systeme_actif(Muraille.SYSTEME) and (absent == null or absent.pieces.is_empty()), "pas de muraille")
		_verifier(carte.get_node("Terrain/Sol/Mesh").mesh.resource_path == "res://scenes/terrain_mesh.res"
			and carte.get_node("Terrain/Sol/Collision").shape.resource_path == "res://scenes/terrain_collision.res"
			and is_equal_approx(carte.get_node("Terrain/MursInvisibles/Mur_Nord").position.z, -245.0), "le relief et les bords d'avant")
	print("\nRESUME : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)
