extends SceneTree
## =============================================================================
## test_ambiance.gd — L'ambiance spatiale, et la carte de jeu intacte
## =============================================================================
##   godot --headless --path . -s res://scripts/test_ambiance.gd
## Il passe aussi en images fixes (--fixed-fps 60), plus vite que le temps réel.
## Il ouvre scenes/main.tscn et scenes/essai.tscn (nœud Essais/Ambiance).
## Sans écran, on ne juge pas l'image : on vérifie ce qui est réglé, ce qui
## revient comme avant, et que le dôme ne gêne rien.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CielNeant := preload("res://scripts/boss_final/decor/ciel_neant.gd")
const SYSTEMES := ["ciel_spatial", "lumiere_spatiale", "matieres_sobres", "dome_magique"]
const COTES := ["Nord", "Est", "Sud", "Ouest"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> Node:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 600:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene


# Tout ce que l'ambiance pourrait changer, lisible et comparable.
func _etat(carte: Node) -> Dictionary:
	var e: Environment = carte.get_node("WorldEnvironment").environment
	var etat := {}
	for p in e.get_property_list():
		if p["usage"] & PROPERTY_USAGE_STORAGE and p["type"] != TYPE_OBJECT:
			etat["env." + p["name"]] = e.get(p["name"])
	etat["ciel"] = e.sky.sky_material.get_class()
	var soleil: DirectionalLight3D = carte.get_node("Sun")
	etat["soleil"] = [soleil.light_color, soleil.light_energy, soleil.transform]
	etat["sol"] = carte.get_node("Terrain/Sol/Mesh").get_surface_override_material(0) == null
	var eau: ShaderMaterial = carte.get_node("Terrain/Eau").material_override
	etat["eau"] = [eau.get_shader_parameter("eau_claire"), eau.get_shader_parameter("eau_profonde")]
	for nom in ["Decors", "DecorsForest", "ForestFar", "DecorsCollines", "Chateau"]:
		var maillages: Array = carte.get_node(nom).find_children("*", "MeshInstance3D", true, false).map(
			func(m): return m.mesh)
		maillages.append_array(carte.get_node(nom).find_children("*", "MultiMeshInstance3D", true, false).map(
			func(m): return m.multimesh.mesh))
		for maillage: Mesh in maillages:
			for s in maillage.get_surface_count():
				var m := maillage.surface_get_material(s) as BaseMaterial3D
				if m == null:
					continue
				var image: Texture2D = m.albedo_texture
				etat["%s %s %d" % [nom, maillage.resource_path, s]] = [m.albedo_color, m.roughness,
					"" if image == null else image.resource_path, m.normal_enabled, m.uv1_triplanar, m.uv1_scale]
	return etat


func _differences(a: Dictionary, b: Dictionary) -> Array:
	return a.keys().filter(func(cle) -> bool: return not b.has(cle) or a[cle] != b[cle])


func _lancer() -> void:
	print("\n-- La carte de jeu ne change pas --")
	var jeu := _etat(await _ouvrir("jeu"))
	_verifier(jeu.size() > 60, "%d valeurs relevées sur la carte de jeu" % jeu.size())
	_verifier(jeu["ciel"] == "ProceduralSkyMaterial", "elle a son ciel bleu")
	# La maison de départ de /poser, qu'on peut retirer, touche le tour de la tour sud : on juge le terrain.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("maquette", false)
	var essai := await _ouvrir("essai")
	var tout := _etat(essai)
	var changes := _differences(jeu, tout)
	_verifier(changes.size() > 20, "la carte d'essai, elle, change (%d valeurs)" % changes.size())
	await _controler_essai(essai)
	var retour := _etat(await _ouvrir("jeu"))
	_verifier(_differences(jeu, retour).is_empty() and jeu.size() == retour.size(),
		"après l'essai, la carte de jeu est comme avant %s" % [_differences(jeu, retour).slice(0, 4)])
	_verifier(get_nodes_in_group("dome_magique").is_empty(), "elle n'a pas de dôme")
	_verifier(current_scene.get_node("Player").collision_mask & Calques.DOME == 0, "rien n'y arrête le héros en l'air")

	print("\n-- Chaque partie s'éteint seule --")
	Catalogue.choisir_reglages("essai")
	# La Forteresse du Nord remplace le château, donjon et tour ouverts changent son
	# maillage : la comparaison s'en passe.
	Catalogue.forcer_systeme("chateau_nord", false)
	Catalogue.forcer_systeme("donjon_ouvert", false)
	Catalogue.forcer_systeme("tour_ouverte", false)
	Catalogue.forcer_systeme("reflets_du_ciel", false)
	# La lande a sa propre eau : éteinte, celle de la carte de jeu doit revenir.
	Catalogue.forcer_systeme("sol_lande", false)
	for systeme in SYSTEMES:
		Catalogue.forcer_systeme(systeme, false)
	var rien := _etat(await _ouvrir("essai"))
	_verifier(_differences(jeu, rien).is_empty(), "tout éteint : comme la carte de jeu %s" % [_differences(jeu, rien).slice(0, 4)])
	for systeme in SYSTEMES:
		Catalogue.forcer_systeme(systeme, true)
		var carte := await _ouvrir("essai")
		var seul := _differences(jeu, _etat(carte))
		var ciel := seul.has("ciel")
		var soleil := seul.has("soleil")
		var sol := seul.has("sol") and seul.any(func(cle: String) -> bool: return cle.begins_with("Chateau"))
		var dome := not get_nodes_in_group("dome_magique").is_empty()
		_verifier([ciel, soleil, sol, dome] == SYSTEMES.map(func(s) -> bool: return s == systeme),
			"« %s » allumé seul ne change que sa partie" % systeme)
		if systeme == "ciel_spatial":
			_verifier(carte.get_node("WorldEnvironment").environment.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED,
				"« reflets_du_ciel » éteint : le ciel d'avant, sans reflets")
		Catalogue.forcer_systeme(systeme, false)
	Catalogue.revenir_aux_differences()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# F1 passe des ombres d'avant aux ombres allégées sans recharger la carte, et le journal le dit.
func _controler_les_ombres(carte: Node, ambiance: Node, soleil: DirectionalLight3D) -> void:
	var lignes: Array[String] = []
	var noter := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	var panneau: Node = carte.get_node("Essais/PanneauF1")
	var ombres: Dictionary = ambiance.reglages["ombres_au_loin"]
	var au_depart := [soleil.directional_shadow_max_distance, soleil.directional_shadow_split_1, ambiance.carte_des_ombres]
	var choix_du_depart: Dictionary = ombres["choix"].filter(func(c: Dictionary) -> bool: return c["id"] == ombres["depart"])[0]
	_verifier(is_equal_approx(au_depart[0], choix_du_depart.get("distance_m", 70.0)), "les ombres vont jusqu'où dit le choix du départ (%.0f m)" % au_depart[0])
	for choix: Dictionary in ombres["choix"]:
		var bouton: Button = panneau.find_child("Ombres_" + choix["id"], true, false)
		_verifier(bouton != null, "ombres « %s » : un bouton dans F1" % choix["nom"])
		if bouton == null:
			continue
		lignes.clear()
		bouton.pressed.emit()
		var pose := [soleil.directional_shadow_max_distance, soleil.directional_shadow_split_1, ambiance.carte_des_ombres]
		var voulu := [choix.get("distance_m", 70.0), choix.get("partage", 0.3), int(choix.get("carte_px", ambiance.reglages["ombres"]["carte_px"]))]
		_verifier(is_equal_approx(pose[0], voulu[0]) and is_equal_approx(pose[1], voulu[1]) and pose[2] == voulu[2]
			and pose[2] == nearest_po2(pose[2]), "ombres « %s » : %s" % [choix["nom"], pose])
		_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[image] ombres du soleil choisies dans F1 : " + choix["nom"])), "et une ligne au journal")
		if choix["id"] == ombres["depart"]:
			_verifier(pose == au_depart, "c'est le choix du départ")
		var parts := {DirectionalLight3D.SHADOW_ORTHOGONAL: 1, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS: 2, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS: 4}
		_verifier(parts[soleil.directional_shadow_mode] == int(choix.get("decoupes", 2)), "ombres « %s » : en %d part(s)" % [choix["nom"], parts[soleil.directional_shadow_mode]])
		var sans: Dictionary = choix.get("sans_ombre", {})
		var heros: Array = carte.get_node("Player").find_children("*", "GeometryInstance3D", true, false).filter(
			func(g: GeometryInstance3D) -> bool: return g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_verifier(not heros.is_empty(), "ombres « %s » : le héros garde son ombre" % choix["nom"])
		if carte.has_node("Essais/Muraille"):
			var mur: Array = carte.get_node("Essais/Muraille").find_children("*", "MultiMeshInstance3D", true, false)
			var a_l_ombre := mur.filter(func(g: GeometryInstance3D) -> bool: return g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()
			_verifier(mur.is_empty() or (a_l_ombre == 0) == sans.get("decors", []).has("Essais/Muraille"),
				"ombres « %s » : la muraille %s (%d paquets sur %d)" % [choix["nom"], "sans ombre" if a_l_ombre == 0 else "avec son ombre", a_l_ombre, mur.size()])
	root.get_node("Debug").ligne_notee.disconnect(noter)
	ambiance.choisir_les_ombres(ombres["depart"])
	ambiance.ombres_choisies = ""


func _controler_essai(carte: Node) -> void:
	print("\n-- Ciel et lumière --")
	var ambiance: Node = carte.get_node("Essais/Ambiance")
	var soleil: DirectionalLight3D = carte.get_node("Sun")
	var ciel: ShaderMaterial = carte.get_node("WorldEnvironment").environment.sky.sky_material
	_verifier(ciel.get_shader_parameter("vers_soleil").distance_to(soleil.global_basis.z) < 0.001,
		"le soleil dessiné est là d'où vient la lumière")
	for nom in ["etoiles", "nebuleuse", "geante", "lune"]:
		_verifier(ciel.get_shader_parameter(nom) is Texture2D, "image du ciel : %s" % nom)
	_verifier(ciel.get_shader_parameter("etoiles_rondes") == true
		and ciel.get_shader_parameter("etoiles").resource_path.ends_with("/voie_lactee.webp"), "étoiles rondes, sur une Voie lactée sans étoiles")
	_controler_les_ombres(carte, ambiance, soleil)
	var env: Environment = carte.get_node("WorldEnvironment").environment
	_verifier(env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY and ciel.get_shader_parameter("reflets") == true
		and ciel.get_shader_parameter("reflet_horizon").length() > 0.1, "le métal a un ciel à refléter")
	_verifier(env.sky.process_mode != Sky.PROCESS_MODE_REALTIME
		and not RegEx.create_from_string("//[^\\n]*").sub(ciel.shader.code, "", true).contains("TIME"), "ce reflet n'est calculé qu'une fois : rien ne bouge dans le ciel")
	var terrain: Node = load("res://scenes/terrain.tscn").instantiate()
	_verifier(carte.get_node("Terrain/Eau").material_override.get_shader_parameter("part_du_ciel") == 0.0
		and terrain.get_node("Eau").material_override.get_shader_parameter("part_du_ciel") != 0.0,
		"l'eau ne reflète pas ce ciel-là : elle garde sa couleur, et celle des autres cartes n'a pas bougé")
	terrain.free()
	var neant := CielNeant.new()
	_verifier(neant.environnement.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED
		and neant.environnement.sky.sky_material.get_shader_parameter("reflets") != true, "le Néant garde sa lumière, sans reflets")
	neant.free()
	var portee := 0.0
	for id in Catalogue.lister_capacites():
		portee = maxf(portee, float(id.get("portee", 0.0)))
	_verifier(env.fog_depth_begin >= portee + 8.0,
		"le brouillard commence après la plus longue portée (%.0f m + 8 m de caméra)" % portee)

	print("\n-- Tours --")
	var dome: Node3D = ambiance.get_node("Dome")
	var espace: PhysicsDirectSpaceState3D = dome.get_world_3d().direct_space_state
	var joueur: CharacterBody3D = carte.get_node("Player")
	var depart: Vector3 = carte.get_node("SpawnPoint").global_position
	var navigation := Navigation.pour(carte)
	# Elle se calcule à côté du jeu, en temps réel : on attend qu'elle soit finie, pas
	# un nombre d'images (--fixed-fps les passe plus vite). La limite évite d'attendre
	# sans fin si le calcul échoue.
	var limite := Time.get_ticks_msec() + 180000
	while not navigation.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(navigation.est_prete(), "la carte des chemins est calculée (en %d ms)" % navigation.duree_calcul_ms)
	for nom in COTES:
		var tour: StaticBody3D = dome.get_node("Tour" + nom)
		var place := tour.global_position
		var bas := INF
		var haut := -INF
		var gene: Array = []
		# Le sol devant sa porte, sur 6 m de large, du bas de ses marches à 15 m de ses murs. Sur les
		# côtés, la campagne a ses buttes (tour du Nord), ses murs cassables (tour de l'Est) et ses repères.
		for cote in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			for rayon in [12.0, 15.0, 18.0, 21.0, 24.0]:
				var ou := tour.to_global(Vector3(cote, 0, rayon))
				var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
					ou + Vector3.UP * 60.0, ou + Vector3.DOWN * 30.0, Calques.OBSTACLES, [joueur.get_rid()]))
				if touche.is_empty() or touche["collider"] != carte.get_node("Terrain/Sol"):
					gene.append(touche.get("collider"))
					continue
				bas = minf(bas, touche["position"].y)
				haut = maxf(haut, touche["position"].y)
		_verifier(gene.is_empty() and haut - bas < 2.0 and bas > -0.55,
			"%s : devant sa porte, sol dégagé et presque plat sur 15 m (%.1f m d'écart), à %.0f m du départ %s" % [
				nom, haut - bas, Vector2(place.x - depart.x, place.z - depart.z).length(), gene.slice(0, 2)])
		var pied := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			place + Vector3.UP * 60.0, place + Vector3.DOWN * 5.0, Calques.DECOR))
		var chemin := NavigationServer3D.map_get_path(navigation._carte, depart, place, true)
		_verifier(not chemin.is_empty() and Vector2(chemin[-1].x - place.x, chemin[-1].z - place.z).length() < 14.0,
			"%s : on y va à pied depuis le départ" % nom)
		_verifier(pied.get("collider") == tour and pied["position"].y > 25.0, "%s : la tour est solide et haute" % nom)

	print("\n-- Dôme --")
	_verifier(espace.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(0, 150, 0), Vector3(400, 150, 0), 0xFFFFFFFF & ~Calques.DOME)).is_empty(),
		"ni tir, ni clic, ni caméra ne le touchent")
	_verifier(not espace.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(0, 150, 0), Vector3(400, 150, 0), Calques.DOME)).is_empty(), "sa limite est bien là, en hauteur")
	_verifier(joueur.test_move(Transform3D(Basis(), Vector3(200, 120, 0)), Vector3(80, 0, 0)),
		"le héros en vol est arrêté au bord, à 120 m de haut")
	_verifier(not joueur.test_move(Transform3D(Basis(), Vector3(-150, 60, 150)), Vector3(50, 40, -50)),
		"il vole librement à l'intérieur")
	var masques: Array = get_nodes_in_group("ennemis").filter(
		func(e) -> bool: return e is CollisionObject3D and e.collision_mask & Calques.DOME != 0)
	_verifier(masques.is_empty(), "aucun ennemi n'est arrêté par le dôme")
	var plus_haut := 0.0
	for ile: Vector4 in carte.get_node("Essais/IlesVolantes").positions:
		plus_haut = maxf(plus_haut, ile.z)
	var vol: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/vol.json"))
	plus_haut += float(vol["hauteur_saut"]) + float(vol["duree_combat"]) * float(vol["vitesse_verticale_combat"])
	_verifier(not joueur.test_move(Transform3D(Basis(), Vector3(10, 60, -160)), Vector3(0, plus_haut - 60.0, 0)),
		"depuis l'île la plus haute, le vol de combat (%.0f m) passe dessous" % plus_haut)
	var dragon: Node = carte.get_node("Essais/DragonVolant")
	_verifier(dragon.sommet_sous(Vector3(100, 0, 130), 5.0) < 60.0, "le dragon ne prend pas le dôme pour un relief")
	_verifier(dragon.sommet_sous(dome.get_node("TourSud").global_position, 5.0) > 30.0, "mais il survole les tours")

	print("\n-- Pans --")
	var recus: Array = []
	dome.pan_change.connect(func(nom: String, allume: bool) -> void: recus.append([nom, allume]))
	dome.eteindre_pan("Est")
	_verifier(not dome.pan_allume("Est") and COTES.filter(dome.pan_allume).size() == 3, "un pan s'éteint, les trois autres restent")
	dome.eteindre_pan("Est")
	await create_timer(float(dome.reglages["duree_extinction_s"]) + 0.5).timeout
	_verifier(not dome.get_node("PanEst").visible and dome.get_node("PanNord").visible, "il a disparu à la fin de l'effet")
	_verifier(dome.get_node("TourEst/Cristal").material_override.emission_energy_multiplier < 0.01, "son cristal est éteint")
	if Catalogue.systeme_actif("tours_du_nord"):
		_verifier(dome.get_node("TourEst/Lueur/Lumiere").light_energy < 0.01 and dome.get_node("TourNord/Lueur/Lumiere").light_energy > 1.0,
			"sa lueur sur les créneaux aussi, pas celle des autres")
	dome.rallumer_pan("Est")
	await create_timer(float(dome.reglages["duree_extinction_s"]) + 0.5).timeout
	_verifier(dome.get_node("PanEst").visible and dome.pan_allume("Est")
		and is_equal_approx(dome.get_node("PanEst").material_override.get_shader_parameter("allume"), 1.0), "il se rallume")
	_verifier(recus == [["Est", false], ["Est", true]], "le signal part une fois par changement %s" % [recus])
