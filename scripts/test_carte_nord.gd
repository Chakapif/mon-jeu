extends SceneTree
## =============================================================================
## test_carte_nord.gd — La grande carte du Nord s'ouvre, et tout y est à sa place
## =============================================================================
##   godot --headless --path . -s res://scripts/test_carte_nord.gd
## Le héros part de la colline et voit trois buts à l'horizon ; le lac et ses acteurs ont
## suivi ; la harde s'en va quand on se bat ; chaque lieu et chaque ennemi se rejoint à pied
## depuis le départ ; les réglages sont ceux de la carte d'essai.

const Monde := preload("res://scripts/monde/monde.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const SCENE := "res://scenes/mondes/nord.tscn"
const ATTENTE_CHEMINS := 180000  # ms
## On n'y va pas à pied : ils sont dans l'eau, en l'air ou au bout d'une grimpée.
const SANS_CHEMIN := ["lac", "epaves", "rapace", "portail_ys", "cascade", "forteresse", "reine_ouest", "reine_est"]

## Ce qu'on voit du départ : le lieu, et la hauteur de ce qui dépasse de son sol (m).
const HORIZON := {"forteresse": 18.0, "arbre_monde": 70.0, "libre_nord": 1.0, "colosse": 9.0}

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	var systemes_essai := {}
	for nom: String in Catalogue.lister_systemes():
		systemes_essai[nom] = Catalogue.systeme_actif(nom)
	var debut := Time.get_ticks_msec()
	change_scene_to_file(SCENE)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == SCENE:
			break
	for i in 60:
		await physics_frame
	print("ouverte en %d ms" % (Time.get_ticks_msec() - debut))
	var carte := current_scene
	_controler_les_reglages(systemes_essai)
	_controler_les_places(carte)
	_controler_l_horizon(carte)
	_controler_le_dome("nord")
	await _controler_la_harde(carte)
	await _controler_les_chemins(carte)
	await _controler_les_autres_cartes()
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _controler_les_reglages(systemes_essai: Dictionary) -> void:
	_verifier(Monde.ouvert == "nord", "le monde ouvert est le Nord")
	var differents := systemes_essai.keys().filter(func(nom: String) -> bool:
		return Catalogue.systeme_actif(nom) != systemes_essai[nom])
	_verifier(differents.is_empty(), "les mêmes systèmes que la carte d'essai%s" % ("" if differents.is_empty() else " — sauf " + ", ".join(differents)))
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])


func _controler_les_places(carte: Node) -> void:
	var depart := Monde.lieu("nord", "camp_de_depart")
	var heros: Node3D = carte.get_node("Player")
	var sol := Monde.hauteur("nord", heros.global_position.x, heros.global_position.z)
	_verifier(Vector2(heros.global_position.x - depart["x"], heros.global_position.z - depart["z"]).length() < 1.0
		and absf(heros.global_position.y - sol) < 0.3, "le héros est debout au départ (%s, sol à %.1f)" % [heros.global_position, sol])
	var regard: Vector3 = -heros.get_node("CameraPivot").global_basis.z
	for id: String in ["lac", "forteresse"]:
		var l := Monde.lieu("nord", id)
		var ecart := rad_to_deg(Vector2(regard.x, regard.z).angle_to(Vector2(l["x"] - heros.global_position.x, l["z"] - heros.global_position.z)))
		_verifier(absf(ecart) < 40.0, "« %s » est à l'écran dès l'arrivée, à %+.0f° du milieu" % [l["nom"], ecart])
	for chemin: String in ["Pnjs/Maelle", "Essais/Tremplin", "Essais/Mannequins/Mannequin1"]:
		var noeud: Node3D = carte.get_node(chemin)
		var p := noeud.global_position
		_verifier(p.distance_to(heros.global_position) < 20.0 and absf(p.y - Monde.hauteur("nord", p.x, p.z)) < 0.5, "%s est près de lui, au sol (%s)" % [chemin, p])
	_verifier(carte.get_node("Terrain").morceaux.size() <= 64, "le sol se dessine en %d morceaux" % carte.get_node("Terrain").morceaux.size())
	_controler_les_sentiers(carte)
	var lac := Monde.lieu("nord", "lac")
	var iles: Node3D = carte.get_node("Essais/IlesVolantes")
	var premiere: Vector3 = iles.to_global(Vector3(iles.positions[0].x, iles.positions[0].z, iles.positions[0].y))
	_verifier(Vector2(premiere.x - lac["x"], premiere.z - lac["z"]).length() < 15.0, "la première île est au-dessus du lac")
	var boss: Node = carte.get_node("Essais/BossDragon/BossDragon")
	var fautes := 0
	var fond: float = boss.reglages["niveau_eau"]
	_verifier(fond < -0.6, "ses gués lui sont permis (sol à %.2f au plus bas)" % fond)
	for i: int in boss.circuit.size():
		var p: Vector3 = boss.circuit[i]
		var milieu := p.lerp(boss.circuit[i - 1], 0.5) if i > 0 else p
		if Monde.hauteur("nord", milieu.x, milieu.z) < fond or Vector2(p.x - lac["x"], p.z - lac["z"]).length() > 75.0 or Monde.hauteur("nord", p.x, p.z) < fond or absf(p.y - Monde.hauteur("nord", p.x, p.z)) > 0.1:
			fautes += 1
			print("  hors circuit : ", p, ", sol à ", Monde.hauteur("nord", p.x, p.z))
	_verifier(fautes == 0, "le circuit de Cethiel fait le tour du lac, sans nager (%d points sur %d en faute)" % [fautes, boss.circuit.size()])
	var coffres := get_nodes_in_group("coffres")
	print("coffres : ", coffres.map(func(c: Node3D) -> Vector3: return c.global_position.round()))
	var postes: Array = get_first_node_in_group("postes_ennemis").obtenir_postes()
	_verifier(postes.size() == 97, "%d ennemis, tous de cette carte" % postes.size())
	var premier := INF
	for poste: Dictionary in postes:
		premier = minf(premier, poste["position"].distance_to(heros.global_position))
	_verifier(premier < 90.0, "le premier ennemi est à %.0f m du départ" % premier)


# La terre nue fait 3 m de large au plus (à un point de l'image près), et les pierres du bord ne barrent pas le passage.
func _controler_les_sentiers(carte: Node) -> void:
	var image := Monde.image("nord", "chemins.png")
	var zone: Vector4 = carte.get_node("Terrain").matiere.get_shader_parameter("chemins_zone")
	var lire := func(p: Vector2) -> float:
		var ici := (p - Vector2(zone.x, zone.y)) / Vector2(zone.z, zone.w) * Vector2(image.get_size())
		return image.get_pixelv(Vector2i(ici)).r * 4.0
	var fautes := 0
	for route: Dictionary in Monde.lire("nord", "relief.json", {})["routes"]:
		var p := Vector2(route["points"][1][0], route["points"][1][1])
		var etroit := 9.9  # la plus courte traversée, d'une herbe à l'autre
		for i in 16:
			var sens := Vector2.from_angle(i * PI / 16.0)
			var large := 0.0
			for cote: float in [-1.0, 1.0]:
				var pas := 0.0
				while pas < 4.0 and lire.call(p + sens * cote * pas) < 1.0:
					pas += 0.1
				large += pas
			etroit = minf(etroit, large)
		if lire.call(p) > 0.5 or etroit > 3.3:
			fautes += 1
			print("  chemin mal tracé : %s (%.2f sur l'axe, %.1f m de large)" % [route["_"], lire.call(p), etroit])
	_verifier(fautes == 0, "les chemins suivent leur tracé, étroits (%d en faute)" % fautes)
	var gros := 0
	for corps: StaticBody3D in carte.get_node("Decors").get_children().filter(func(n: Node) -> bool: return n is StaticBody3D):
		gros += 1 if corps.scale.x >= 0.6 else 0
	_verifier(gros == carte.get_node("Decors").find_children("*", "StaticBody3D", false, false).size(), "les petites pierres ne bloquent pas")


func _controler_l_horizon(carte: Node) -> void:
	var oeil: Vector3 = carte.get_node("Player").global_position + Vector3.UP * 1.7
	for id: String in HORIZON:
		var l := Monde.lieu("nord", id)
		var but := Vector3(l["x"], Monde.hauteur("nord", l["x"], l["z"]) + float(HORIZON[id]), l["z"])
		var cache := 0
		var pas := int(oeil.distance_to(but) / 3.0)
		for i in range(1, pas - 3):
			var p := oeil.lerp(but, float(i) / pas)
			if Monde.hauteur("nord", p.x, p.z) > p.y:
				cache += 1
		_verifier(cache == 0, "du départ, on voit « %s », à %.0f m" % [l["nom"], oeil.distance_to(but)])


# Deux pans voisins se touchent du pied au sommet : ni trou dans le ciel, ni passage pour le héros.
func _controler_le_dome(carte: String) -> void:
	for dome in get_nodes_in_group("dome_magique"):
		var bords: Array[PackedVector3Array] = []
		for nom: String in dome.COTES:
			bords.append(dome.get_node("Pan" + nom).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
		var pire := 0.0
		for i in 4:
			for r: int in dome.RANGS + 1:
				var debut_de_rang: int = r * (dome.COLONNES + 1)
				pire = maxf(pire, bords[i][debut_de_rang + dome.COLONNES].distance_to(bords[(i + 1) % 4][debut_de_rang]))
		_verifier(pire < 0.05, "%s : le dôme est fermé (écart au plus entre deux pans : %.2f m)" % [carte, pire])


func _controler_la_harde(carte: Node) -> void:
	var harde: Node3D = carte.get_node("Lieux/troupeau").get_child(0)
	var fautes := 0
	for bete: Node3D in harde.betes():
		var p := bete.global_position
		if absf(p.y - Monde.hauteur("nord", p.x, p.z)) > 0.3 or p.y < -0.6:
			fautes += 1
	_verifier(harde.est_la() and fautes == 0, "la harde est au bord du lac, au sec (%d bêtes, %d mal posées)" % [harde.betes().size(), fautes])
	var dessin: MeshInstance3D = harde.betes()[0].find_children("*", "MeshInstance3D", true, false)[0]
	var boite := dessin.global_transform * dessin.get_aabb()
	_verifier(boite.size.y > 1.0 and boite.size.y < 2.8, "une bête fait %.1f m de haut" % boite.size.y)
	# Un vrai combat : le boss s'éveille, la harde vide la place.
	var boss: Node = carte.get_node("Essais/BossDragon/BossDragon")
	var avant: int = boss.etat
	boss.set_physics_process(false)
	boss.etat = boss.Etat.ATTAQUE
	var debut := Time.get_ticks_msec()
	while harde.etat != harde.Etat.ABSENT and Time.get_ticks_msec() - debut < 30000:
		await process_frame
	_verifier(harde.etat == harde.Etat.ABSENT and not harde.betes().any(func(b: Node3D) -> bool: return b.visible),
		"le combat du lac la fait partir (%.1f s)" % ((Time.get_ticks_msec() - debut) / 1000.0))
	boss.etat = avant
	boss.set_physics_process(true)
	harde._absence = 0.5
	debut = Time.get_ticks_msec()
	while not harde.est_la() and Time.get_ticks_msec() - debut < 10000:
		await process_frame
	_verifier(harde.est_la(), "elle revient après")
	_verifier(carte.get_node("Lieux/nornes").get_child_count() == 11, "onze pierres levées")
	_verifier(get_nodes_in_group("lieux_portail").size() == 6 and get_nodes_in_group("lieux_gare").size() == 7, "six portails et sept arrêts du train")


func _controler_les_chemins(carte: Node) -> void:
	var chemins := Navigation.pour(carte.get_node("Player"))
	var debut := Time.get_ticks_msec()
	while not chemins.est_prete() and Time.get_ticks_msec() - debut < ATTENTE_CHEMINS:
		await process_frame
	print("chemins : lecture %d ms, calcul %d ms, %d polygones" % [chemins.duree_lecture_ms, chemins.duree_calcul_ms, chemins.nombre_polygones])
	_verifier(chemins.est_prete(), "la carte des chemins est prête")
	var depart: Vector3 = carte.get_node("Player").global_position
	var perdus: Array[String] = []
	var longs := []
	for l: Dictionary in Monde.lieux("nord"):
		if l["id"] in SANS_CHEMIN or l.get("sol", "") == "air":
			continue
		var but := Vector3(l["x"], Monde.hauteur("nord", l["x"], l["z"]), l["z"])
		var route: PackedVector3Array = chemins.chemin_complet(depart, but)
		var longueur := 0.0
		for i in range(1, route.size()):
			longueur += route[i].distance_to(route[i - 1])
		longs.append("%s %.0f s" % [l["id"], longueur / 10.0])
		# Au pied de ce qui est bâti en son milieu, sinon au milieu.
		var pres: float = l.get("rayon_m", 9.0) if l.has("modele") or l["id"] == "abbaye" else 4.0
		if route.is_empty() or Vector2(route[-1].x - but.x, route[-1].z - but.z).length() > pres:
			perdus.append("%s (à %.0f m)" % [l["id"], route[-1].distance_to(but) if not route.is_empty() else -1.0])
	print("temps de course depuis le départ : ", ", ".join(longs))
	_verifier(perdus.is_empty(), "tous les lieux se rejoignent à pied%s" % ("" if perdus.is_empty() else " — sauf " + ", ".join(perdus)))
	var bloques: Array[String] = []
	for poste: Dictionary in get_first_node_in_group("postes_ennemis").obtenir_postes():
		var route: PackedVector3Array = chemins.chemin_complet(depart, poste["position"])
		if route.is_empty() or route[-1].distance_to(poste["position"]) > 1.5:
			bloques.append(str(poste["position"].round()))
	_verifier(bloques.is_empty(), "tous les ennemis aussi%s" % ("" if bloques.is_empty() else " — sauf " + ", ".join(bloques)))


## Les trois autres cartes, ouvertes pour de vrai après celle-ci : leur ancien terrain, leurs
## places et leurs données, à l'identique.
func _controler_les_autres_cartes() -> void:
	for nom: String in ["jeu", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[nom].get("reglages", ""))
		change_scene_to_file(Cartes.CARTES[nom]["scene"])
		for i in 600:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[nom]["scene"]:
				break
		for i in 30:
			await physics_frame
		var carte := current_scene
		var ancien := carte.has_node("Terrain/Sol/Mesh") and carte.has_node("ForestFar") and not carte.has_node("Lieux")
		_verifier(Monde.ouvert == "" and ancien, "%s : son terrain et ses arbres d'origine" % nom)
		var depart: Node3D = carte.get_node("SpawnPoint")
		_verifier(Vector2(depart.global_position.x, depart.global_position.z).length() < 0.1, "%s : départ au même endroit" % nom)
		var garde := 0
		for poste: Dictionary in get_first_node_in_group("postes_ennemis").obtenir_postes():
			if absf(poste["position"].x) > 250.0 or absf(poste["position"].z) > 250.0:
				garde += 1
		_verifier(garde == 0, "%s : aucun ennemi du Nord" % nom)
		_controler_le_dome(nom)
		var memes := true
		for fichier: String in ["ambiance", "evenements_manche", "construction"]:
			var chemin := "res://scripts/bdd/data/%s.json" % fichier
			memes = memes and Monde.donnees(chemin) == JSON.parse_string(FileAccess.get_file_as_string(chemin))
		_verifier(memes and Monde.fichier("res://scripts/bdd/data/postes_ennemis.json").ends_with("data/postes_ennemis.json")
			and Monde.ici(Vector3(100, 1, -105)) == Vector3(100, 1, -105), "%s : mêmes données, aucune place traduite" % nom)
