extends SceneTree
## =============================================================================
## test_monde.gd — Un monde se construit avec ses seules données
## =============================================================================
##   godot --headless --path . -s res://scripts/test_monde.gd
## Le monde témoin est construit loin de l'origine, comme derrière un portail : hauteurs,
## ce qui bloque, eau, bords, lieux. Puis chaque monde du dépôt est contrôlé, et les trois
## anciennes cartes doivent rester exactement telles quelles.

const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const PoserLieux := preload("res://scripts/monde/poser_lieux.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Catalogue := preload("res://scripts/bdd/catalogue.gd")
const AILLEURS := Vector3(3000.0, 1600.0, -500.0)

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("--- Le monde témoin ---")
	var ici := Node3D.new()
	ici.position = AILLEURS
	root.add_child(ici)
	var terrain: Node3D = TerrainMonde.construire(ici, "temoin")
	await physics_frame
	await physics_frame
	_controler_le_sol(terrain)
	var lieux: Node3D = PoserLieux.poser(ici, "temoin")
	_controler_les_lieux(lieux)
	_controler_les_distances(lieux)
	await _controler_un_decor(lieux)
	ici.free()

	print("--- Les droits d'un monde ---")
	_controler_les_droits()

	print("--- Les mondes du dépôt ---")
	for nom in Monde.liste():
		var fautes := Monde.controler(nom)
		_verifier(fautes.is_empty(), "%s : données sans faute%s" % [nom, "" if fautes.is_empty() else " — " + " ; ".join(fautes)])
		_verifier(Monde.reglages(nom).has("carte") == Cartes.CARTES.has(nom), "%s : dans la liste des cartes seulement s'il a un bloc « carte »" % nom)
		if Cartes.CARTES.has(nom):
			_verifier(ResourceLoader.exists(Cartes.CARTES[nom]["scene"]), "%s : sa scène existe" % nom)

	print("--- Les anciennes cartes ---")
	_verifier(Cartes.CARTES.keys().slice(0, 3) == ["jeu", "essai", "jeanzantest"], "les trois anciennes cartes d'abord, dans le même ordre")
	var fichiers := Cartes.CARTES.values().map(func(c: Dictionary) -> String: return c["sauvegarde"])
	_verifier(fichiers.all(func(f: String) -> bool: return fichiers.count(f) == 1), "chaque carte a sa sauvegarde")
	_verifier(Monde.ouvert == "" and Monde.ici(Vector3(90, 5, 0)) == Vector3(90, 5, 0), "aucune place n'y est traduite")

	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _controler_le_sol(terrain: Node3D) -> void:
	var relief := Monde.relief("temoin")
	_verifier(relief.cote == 65 and relief.hauteurs.size() == 65 * 65, "relief lu : 65 x 65 points")
	_verifier(relief.hauteurs[0] != relief.hauteurs[64] and absf(relief.hauteur(-38, -44) - 26.9) < 1.0,
		"la colline est au nord-ouest, à la bonne hauteur (%.1f m)" % relief.hauteur(-38, -44))
	# Un rayon tombe sur le sol là où monde.gd l'annonce.
	var espace := terrain.get_world_3d().direct_space_state
	var pire := 0.0
	var manques := 0
	for i in 400:
		var x := fmod(i * 37.7, 110.0) - 55.0
		var z := fmod(i * 23.3, 110.0) - 55.0
		var haut := terrain.to_global(Vector3(x, 200.0, z))
		var trouve := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 300.0, 1))
		if trouve.is_empty():
			manques += 1
		else:
			pire = maxf(pire, absf(terrain.to_local(trouve["position"]).y - relief.hauteur(x, z)))
	_verifier(manques == 0, "le sol bloque partout (400 rayons, %d trous)" % manques)
	_verifier(pire < 0.25, "le sol qui bloque est à la hauteur annoncée (écart au plus : %.2f m)" % pire)
	# Le dessin suit la même grille.
	var ecart := 0.0
	for morceau: MeshInstance3D in terrain.morceaux:
		for point: Vector3 in morceau.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			ecart = maxf(ecart, absf(point.y - relief.hauteur(point.x, point.z)))
	_verifier(terrain.morceaux.size() == 4 and ecart < 0.05, "le sol dessiné passe par les mêmes points (%d morceaux, écart %.3f m)" % [terrain.morceaux.size(), ecart])
	_verifier(terrain.get_node("Eau").mesh.get_aabb().has_point(Vector3(34, -0.6, 24)), "l'eau est dans le creux")
	_verifier(not terrain.get_node("Eau").mesh.get_aabb().has_point(Vector3(-38, -0.6, -44)), "pas d'eau sous la colline")
	_verifier(terrain.get_node("MursInvisibles").get_child_count() == 4, "quatre bords")
	_verifier(terrain.duree_ms < 2000, "construit en %d ms" % terrain.duree_ms)


# systemes_reserves.json : un monde a les droits de la carte qu'il cite dans « comme ».
func _controler_les_droits() -> void:
	Catalogue.choisir_reglages("essai")
	var essai := [Catalogue.systeme_actif("beaux_sorts"), Catalogue.obtenir_pnj("infernal")]
	Catalogue.choisir_reglages("")
	var commun := [Catalogue.systeme_actif("beaux_sorts"), Catalogue.obtenir_pnj("infernal")]
	_verifier(essai[0] != commun[0] and essai[1] != commun[1], "la carte d'essai a son système et sa fiche à elle")
	var reglages := Monde.reglages("temoin")
	for comme in ["", "essai"]:
		reglages["carte"] = {"comme": comme}
		Catalogue.choisir_reglages("essai+" + Monde.PREFIXE + "temoin")
		_verifier([Catalogue.systeme_actif("beaux_sorts"), Catalogue.obtenir_pnj("infernal")] == (commun if comme == "" else essai),
			"un monde sans « comme » n'a rien de réservé" if comme == "" else "un monde « comme : essai » a tout ce qui lui est réservé")
		Catalogue.choisir_reglages("")
	reglages.erase("carte")


func _controler_les_lieux(lieux: Node3D) -> void:
	var rocher: Node3D = lieux.lieu("rocher")
	_verifier(rocher != null and absf(rocher.position.y - Monde.hauteur("temoin", -30, -30)) < 0.01, "un lieu est posé au sol")
	_verifier(rocher != null and not rocher.find_children("*", "CollisionShape3D", true, false).is_empty(), "son modèle bloque")
	_verifier(lieux.lieu("perche").position.y == 40.0, "un lieu dans l'air est à sa hauteur")
	_verifier(lieux.lieu("ferme") == null, "un lieu dont le système est éteint n'est pas posé")
	_verifier(lieux.lieu("chateau") == null, "un groupe n'est pas un lieu à poser")
	_verifier(get_nodes_in_group("lieux_portail").size() == 1 and lieux.lieu("portail").get_meta("lieu")["vers"] == "gnipa", "le portail dit où il mène")
	_verifier(Monde.ecart("temoin", Vector2(95, 3)) == Vector3(-60, 2, -20), "un point de l'ancienne carte suit son groupe")
	_verifier(Monde.ecart("temoin", Vector2(-50, 3)) == Vector3.ZERO, "un point hors des groupes ne bouge pas")


const ROCHER := "res://assets/kaykit/forest/Assets/gltf/Rock_1_N_Color1.gltf"


func _dessins(noeud: Node) -> Array:
	return noeud.find_children("*", "GeometryInstance3D", true, false)


func _controler_les_distances(lieux: Node3D) -> void:
	var fiche := {"id": "essai", "genre": "lieu", "x": 10, "z": 10, "modele": ROCHER}
	var simple: Node3D = lieux._creer(fiche)
	_verifier(_dessins(simple).all(func(d: GeometryInstance3D) -> bool: return d.visibility_range_end == 0.0),
		"sans « vu_m », un lieu se voit de partout")
	simple.free()
	var borne: Node3D = lieux._creer(fiche.merged({"vu_m": 300}))
	_verifier(not _dessins(borne).is_empty() and _dessins(borne).all(func(d: GeometryInstance3D) -> bool: return d.visibility_range_end == 300.0),
		"« vu_m » : son dessin s'arrête à 300 m")
	borne.free()
	var double: Node3D = lieux._creer(fiche.merged({"loin": ROCHER, "pres_m": 50, "vu_m": 400}))
	lieux.add_child(double)
	var leger: GeometryInstance3D = _dessins(double).filter(func(d: GeometryInstance3D) -> bool: return d.visibility_range_begin > 0.0)[0]
	var pres := _dessins(double).filter(func(d: GeometryInstance3D) -> bool: return d != leger)
	_verifier(leger.visibility_range_begin == 50.0 and leger.visibility_range_end == 400.0, "« loin » : le modèle léger va de 50 à 400 m")
	_verifier(not pres.is_empty() and pres.all(func(d: GeometryInstance3D) -> bool: return d.get_node(d.visibility_parent) == leger),
		"et c'est lui qui cache le modèle complet")
	double.free()


func _controler_un_decor(lieux: Node3D) -> void:
	var lieu: Node3D = lieux._creer({"id": "decor_essai", "genre": "lieu", "x": 10, "z": 10, "decor": ROCHER, "charge_m": 100})
	lieux.add_child(lieu)
	var decor: Node3D = lieu.get_node("Decor")
	decor.set_process(false)  # le test tient lui-même la place de la caméra
	var ici := decor.global_position
	decor.avancer(ici + Vector3(120, 0, 0))
	_verifier(decor.etat == decor.Etat.LOIN and decor.get_child_count() == 0, "à 120 m, son décor n'est pas chargé")
	for i in 600:
		decor.avancer(ici + Vector3(80, 0, 0))
		if decor.etat == decor.Etat.POSE:
			break
		await process_frame
	_verifier(decor.etat == decor.Etat.POSE and decor.get_child_count() == 1, "à 80 m, il arrive en tâche de fond")
	decor.avancer(ici + Vector3(110, 0, 0))
	_verifier(decor.etat == decor.Etat.POSE, "à 110 m, il reste : pas d'hésitation au bord")
	decor.avancer(ici + Vector3(130, 0, 0))
	await process_frame
	await process_frame
	_verifier(decor.etat == decor.Etat.LOIN and decor.get_child_count() == 0, "à 130 m, il est parti")
	# Partir pendant la fabrication ne laisse rien derrière.
	decor.avancer(ici)
	lieu.free()
