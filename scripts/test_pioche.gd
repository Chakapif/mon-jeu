extends "res://scripts/test_bois.gd"
## Miner les gros rochers à la pioche, avec de vrais clics, et leur place sur la
## carte d'essai (abris près des combats, rien de gêné) :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pioche.gd

const Calques := preload("res://scripts/calques.gd")
const Projectile := preload("res://scripts/projectile.gd")
const CHEMIN := "user://test_pioche.json"
## Ce qui doit rester libre : le futur tunnel du train (x), et l'arène de Cethiel.
const TUNNEL := [100.2, 108.8]
const LOIN_DE_CETHIEL := 12.0  # de sa ronde, en plus du rocher
const LOIN_DES_TOURS := 15.0  # leurs murs veulent un sol dégagé : test_ambiance.gd
const HEROS_DEBOUT := 2.2  # ce qu'un abri doit cacher, en mètres

var _mineur: Node


func _lancer() -> void:
	await process_frame
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN
	auto.demarrer()
	await _ouvrir_scene("res://scenes/essai.tscn")
	_mineur = _scene.get_node("Mineur")
	_verifier(_sac.compter("pioche") == 1 and _sac.compter("hache_bucheron") == 1,
		"la pioche et la hache sont dans le sac dès le début")
	_tester_les_places()
	await _tester_le_tour()
	await _tester_les_tirs()
	await _tester_minage()
	await _tester_refus()
	await _tester_un_seul_metier()
	await _tester_carte_neuve()
	await _tester_eteindre_et_rallumer()
	auto.actif = false
	auto._automatique = false
	await _tester_carte_de_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _rochers() -> Array:
	return _scene.get_node("Essais/Rochers").get_children()


func _a_plat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# --- La carte -----------------------------------------------------------------

func _tester_les_places() -> void:
	print("\n-- Où sont les rochers --")
	var rochers := _rochers()
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes().map(
		func(p: Dictionary) -> Vector2: return _a_plat(p["position"]))
	var ronde := Array(_scene.get_node("Essais/BossDragon/BossDragon").circuit)
	var dome: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/ambiance.json"))["dome"]
	var genes := {"tunnel": [], "Cethiel": [], "tours": [], "postes": [], "nom": [], "petits": [], "calque": []}
	var abris := 0
	var plus_haut := 0.0
	for rocher: StaticBody3D in rochers:
		var ici := _a_plat(rocher.global_position)
		var rayon := Arbres.rayon_tronc(rocher)
		if ici.x + rayon > TUNNEL[0] and ici.x - rayon < TUNNEL[1]:
			genes["tunnel"].append(rocher.name)
		if ronde.any(func(p: Vector3) -> bool: return _a_plat(p).distance_to(ici) < rayon + LOIN_DE_CETHIEL):
			genes["Cethiel"].append(rocher.name)
		if dome["tours"].values().any(func(t: Array) -> bool:
				return Vector2(t[0], t[1]).distance_to(ici) < dome["rayon_tour_m"] + rayon + LOIN_DES_TOURS):
			genes["tours"].append(rocher.name)
		if postes.any(func(p: Vector2) -> bool: return p.distance_to(ici) < rayon + 2.0):
			genes["postes"].append(rocher.name)
		if not Arbres.est_un_arbre(rocher, Arbres.ROCHER):
			genes["nom"].append(rocher.name)
		if Arbres.hauteur(rocher) < HEROS_DEBOUT:
			genes["petits"].append(rocher.name)
		if rocher.collision_layer != Calques.DECOR:
			genes["calque"].append(rocher.name)
		plus_haut = maxf(plus_haut, Arbres.hauteur(rocher))
		if ici.length() < 35.0 or postes.any(func(p: Vector2) -> bool: return p.distance_to(ici) < 14.0):
			abris += 1
	_verifier(rochers.size() >= 12, "%d gros rochers posés" % rochers.size())
	_verifier(genes["tunnel"].is_empty(), "aucun sur le passage du futur train %s" % [genes["tunnel"]])
	_verifier(genes["Cethiel"].is_empty() and ronde.size() > 10, "aucun près de la ronde de Cethiel %s" % [genes["Cethiel"]])
	_verifier(genes["tours"].is_empty(), "aucun contre une tour du dôme %s" % [genes["tours"]])
	_verifier(genes["postes"].is_empty() and postes.size() > 30, "aucun sur le poste d'un ennemi %s" % [genes["postes"]])
	_verifier(genes["nom"].is_empty() and genes["calque"].is_empty(), "tous se minent et arrêtent la caméra")
	_verifier(genes["petits"].is_empty(), "tous cachent le héros debout (%.1f m) %s" % [HEROS_DEBOUT, genes["petits"]])
	_verifier(abris >= 8, "%d à portée de pas d'un combat (poste d'ennemis ou départ)" % abris)
	_verifier(plus_haut > 6.0, "le plus haut fait %.1f m : on le voit de loin" % plus_haut)


# On fait le tour de chacun à pied, par quarts, sur la carte des chemins.
func _tester_le_tour() -> void:
	print("\n-- La place de passer --")
	var nav := Navigation.pour(_scene)
	var bloques: Array = []
	for rocher: StaticBody3D in _rochers():
		var rayon := Arbres.rayon_tronc(rocher) + 1.3
		var tour: Array[Vector3] = []
		for i in 5:
			var p := rocher.global_position + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 4.0) * rayon
			tour.append(NavigationServer3D.map_get_closest_point(nav._carte, p))
			if _a_plat(tour[i]).distance_to(_a_plat(p)) > 1.5:
				bloques.append("%s : rien où marcher, côté %d" % [rocher.name, i])
		for i in 4:
			var marche := _longueur(nav.chemin(tour[i], tour[i + 1]))
			if marche < 1.0 or marche > 1.6 * rayon * PI / 2.0:
				bloques.append("%s : quart %d en %.1f m" % [rocher.name, i, marche])
	_verifier(bloques.is_empty(), "on fait à pied le tour de chaque rocher %s" % [bloques])


func _longueur(trajet: PackedVector3Array) -> float:
	var long := 0.0
	for i in range(1, trajet.size()):
		long += _a_plat(trajet[i]).distance_to(_a_plat(trajet[i - 1]))
	return long


# Un tir du héros et un tir d'ennemi, de part et d'autre du même rocher.
func _tester_les_tirs() -> void:
	print("\n-- À l'abri --")
	for rocher: StaticBody3D in _rochers():
		var arretes := 0
		for camp in [Projectile.MASQUE_JOUEUR, Projectile.MASQUE_ENNEMI]:
			arretes += 1 if (await _tirer(rocher, camp)) < Arbres.rayon_tronc(rocher) + 2.0 else 0
		if arretes < 2:
			_verifier(false, "%s laisse passer un tir" % rocher.name)
			return
	_verifier(true, "chaque rocher arrête les tirs des deux camps")


# Tire à hauteur d'épaule vers le centre du rocher ; rend la distance parcourue.
func _tirer(rocher: StaticBody3D, masque: int) -> float:
	var sens := Vector3.FORWARD
	var depart := rocher.global_position - sens * (Arbres.rayon_tronc(rocher) + 2.0) + Vector3.UP * 1.3
	var tir := Projectile.new()
	tir.direction = sens
	tir.vitesse = 60.0
	tir.portee = 2.0 * Arbres.rayon_tronc(rocher) + 4.0
	tir.masque = masque
	tir.position = depart
	var fin := [tir.portee]
	tir.arrive.connect(func(point: Vector3) -> void: fin[0] = point.distance_to(depart))
	_scene.add_child(tir)
	while is_instance_valid(tir):
		await physics_frame
	return fin[0]


# --- Miner --------------------------------------------------------------------

# Debout à [param ecart] mètres de la face du rocher, sur le vrai sol.
func _contre(rocher: StaticBody3D, ecart := 1.2, sens := Vector3.RIGHT) -> void:
	var espace := rocher.get_world_3d().direct_space_state
	var loin := rocher.global_position + sens * 12.0 + Vector3.UP * 0.8
	var face := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
		loin, rocher.global_position + Vector3.UP * 0.8, Calques.DECOR, [_joueur.get_rid()]))
	_verifier(face.collider == rocher, "la face du rocher est dégagée")
	var pieds: Vector3 = face.position + sens * ecart
	var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(pieds + Vector3.UP * 4.0,
		pieds + Vector3.DOWN * 6.0, Calques.DECOR, [_joueur.get_rid()]))
	_joueur.global_position = sol.position + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	await _secondes(0.5)


# Un clic droit bref, par la souris, sur ce point du monde.
func _clic_droit(vise: Vector3) -> void:
	var camera := root.get_camera_3d()
	camera.look_at(vise)
	var point := camera.unproject_position(vise)
	var geste := InputEventMouseMotion.new()
	geste.position = point
	geste.global_position = point
	root.push_input(geste, true)
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = point
		clic.global_position = point
		root.push_input(clic, true)
	await process_frame


func _pioche() -> Node3D:
	var attache: Node = _squelette_du_heros().get_node_or_null("Pioche")
	return attache.get_child(0) if attache != null else null


func _squelette_du_heros() -> Skeleton3D:
	return _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]


func _tester_minage() -> void:
	var rocher: StaticBody3D = _rochers()[0]
	print("\n-- Miner %s --" % rocher.name)
	await _contre(rocher)
	var centre := rocher.global_position
	var taille := Arbres.hauteur(rocher)
	var pierres: int = _mineur.buches_de(rocher)
	var avant := _sac.compter("pierre")
	var loin_avant := _sur_la_carte(rocher)
	var r: Dictionary = _mineur.reglages
	_verifier(pierres >= int(r["pierres_petit"]), "%.1f m de haut : %d pierres" % [taille, pierres])
	_verifier(loin_avant > 1.0, "entier : la carte le contourne (%.2f m)" % loin_avant)

	await _clic_droit(_mineur_vise(rocher))
	_verifier(_mineur.coupe_en_cours(), "un clic droit sur le rocher, et il s'y met")
	var pioche := _pioche()
	_verifier(pioche != null, "la pioche vient toute seule dans sa main")
	if pioche == null or not _mineur.coupe_en_cours():
		return
	_verifier(not _scene.get_node("Bucheron").coupe_en_cours(), "la hache reste rangée")

	# Le premier coup : la pointe part de haut, descend et entre dans la pierre.
	var sommet := -INF
	var pointe := Vector3.ZERO
	while _mineur._coups == 0 and _mineur.coupe_en_cours():
		await physics_frame
		pointe = pioche.global_transform * _mineur.POINTES
		sommet = maxf(sommet, pointe.y - _joueur.global_position.y)
	var devant := (centre - _joueur.global_position) * Vector3(1, 0, 1)
	var profondeur: float = (pointe - _mineur._face).dot(devant.normalized())
	var arrivee := pointe.y - _joueur.global_position.y
	_verifier(sommet > 1.6 and arrivee < 1.1, "la pointe passe de %.2f m à %.2f m du sol" % [sommet, arrivee])
	_verifier(profondeur > -0.15 and profondeur < 0.45, "elle touche la pierre (%.2f m dedans)" % profondeur)
	var bas: Vector3 = pioche.global_basis.x.normalized()
	_verifier(bas.y < -0.6, "pointe vers le bas, pas à plat (%.2f)" % bas.y)
	var main: Vector3 = _squelette_du_heros().global_transform * HerosVisible.pose(_squelette_du_heros(), "handslot.l").origin
	_verifier(main.distance_to(pioche.global_position) < 0.2, "à deux mains")

	# La fente s'élargit à chaque coup.
	var largeurs: Array = []
	var cassures: Array = []
	while _mineur.coupe_en_cours():
		var fait: int = _mineur._coups
		await _secondes(0.3)
		if _mineur._moities.size() == 2 and _mineur._coups == fait:
			cassures = _mineur._moities.map(func(m: Node3D) -> Material: return (m.get_child(0) as MeshInstance3D).material_override)
			largeurs.append(snappedf(_mineur._moities[0].global_position.distance_to(_mineur._moities[1].global_position), 0.01))
		while _mineur.coupe_en_cours() and _mineur._coups == fait:
			await physics_frame
	var grandit := largeurs.size() == int(r["coups"]) - 1
	for i in range(1, largeurs.size()):
		grandit = grandit and largeurs[i] > largeurs[i - 1]
	_verifier(grandit, "il se fend un peu plus à chaque coup %s" % [largeurs])
	_verifier(_mineur.has_node("PierreAVif") and not _mineur.get_node("PierreAVif").visible, "la pierre à vif est prête dès l'ouverture de la carte")
	_verifier(cassures.size() == 2 and cassures.all(func(m: ShaderMaterial) -> bool:
		return m.shader == _mineur.ROCHE_FENDUE and m.get_shader_parameter("grain") == _mineur.GRAIN and m.get_shader_parameter("image") != null)
		and cassures[0].get_shader_parameter("cote") == -cassures[1].get_shader_parameter("cote"), "ses deux moitiés montrent la même cassure, en vraie pierre")

	await _images(2)
	_verifier(not Arbres.est_debout(rocher) and _scene.has_node("Gravats"), "au %de coup il cède, il reste des gravats" % int(r["coups"]))
	_verifier(_pioche() == null, "la pioche est rangée")
	await _secondes(float(r["duree_chute"]) + 0.2)
	# Les images de fumée ont un fond noir : posées telles quelles, elles font des carrés.
	var bouffees := get_nodes_in_group("effets_bois").filter(func(e: Node) -> bool: return e is CPUParticles3D).map(
		func(e: CPUParticles3D) -> Material: return e.material_override if e.material_override != null else e.mesh.surface_get_material(0))
	_verifier(bouffees.any(func(m: Material) -> bool: return m is ShaderMaterial and (m.get_shader_parameter("image") in _mineur.FUMEES or _sans_fond(m.get_shader_parameter("planche"))))
		and not bouffees.any(func(m: Material) -> bool: return m is StandardMaterial3D and m.albedo_texture in _mineur.FUMEES),
		"la poussière n'a pas de fond noir (%d effets)" % bouffees.size())
	_verifier(_sac.compter("pierre") == avant + pierres, "%d pierres dans le sac" % (_sac.compter("pierre") - avant))
	_verifier(_sur_la_carte(rocher) < 0.3, "sa place redevient praticable (%.2f m)" % _sur_la_carte(rocher))
	for sens in [Vector3.RIGHT, Vector3.BACK]:
		var rayon := Arbres.rayon_tronc(rocher) + 1.5
		var long := _longueur(Navigation.pour(_scene).chemin(centre + sens * rayon, centre - sens * rayon))
		_verifier(long > rayon and long < 2.0 * rayon + 1.0, "un chemin de %.1f m le traverse en %.1f m" % [2.0 * rayon, long])
	_verifier(await _tirer(rocher, Projectile.MASQUE_ENNEMI) > 2.0 * Arbres.rayon_tronc(rocher), "il ne protège plus des tirs")
	await _secondes(float(r["duree_au_sol"]) + float(r["duree_fumee"]) + 1.0)
	_verifier(get_nodes_in_group("effets_bois").is_empty(), "éclats, poussière et moitiés retirés")

	# Il revient, jamais sur quelqu'un.
	_joueur.global_position = centre + Vector3(0.4, 1.0, 0.0)
	_mineur._coupes[rocher]["reste"] = 0.0
	await _images(3)
	_verifier(not Arbres.est_debout(rocher), "le héros est à sa place : il attend")
	_joueur.global_position = centre + Vector3(12.0, 2.0, 0.0)
	_mineur._coupes[rocher]["reste"] = 0.0
	await _images(30)
	_verifier(Arbres.est_debout(rocher) and not _scene.has_node("Gravats") and Arbres.est_dessine(rocher),
		"il revient, sans gravats")
	_verifier(absf(_sur_la_carte(rocher) - loin_avant) < 0.05, "la carte le contourne de nouveau")
	_verifier(await _tirer(rocher, Projectile.MASQUE_ENNEMI) < Arbres.rayon_tronc(rocher) + 2.0, "il protège de nouveau")


# Le haut de la face qui regarde la caméra.
func _mineur_vise(rocher: StaticBody3D) -> Vector3:
	return rocher.global_position + Vector3.UP * minf(Arbres.hauteur(rocher) * 0.5, 1.6)


# La planche de fumée des beaux sorts (signes_realistes) : vraiment transparente au coin.
func _sans_fond(planche: Variant) -> bool:
	if not planche is Texture2D:
		return false
	var image: Image = planche.get_image()
	if image.is_compressed():
		image.decompress()
	return image.get_pixel(0, 0).a < 0.05


func _tester_refus() -> void:
	print("\n-- Refus --")
	var rocher: StaticBody3D = _rochers()[1]
	await _contre(rocher, 4.0)
	await _clic_droit(_mineur_vise(rocher))
	_verifier(not _mineur.coupe_en_cours(), "trop loin")
	await _contre(rocher)
	_sac.retirer("pioche")
	await _clic_droit(_mineur_vise(rocher))
	_verifier(not _mineur.coupe_en_cours(), "sans pioche, la hache ne sert pas")
	_sac.ajouter("pioche")
	var avant := _sac.vers_dictionnaire()
	_sac.ajouter("epee", _sac.nombre_de_cases())
	await _clic_droit(_mineur_vise(rocher))
	_verifier(not _mineur.coupe_en_cours() and Arbres.est_debout(rocher), "sac plein : le rocher reste")
	_sac.charger_dictionnaire(avant)
	_joueur.global_position = rocher.global_position + Vector3.UP * (Arbres.hauteur(rocher) + 0.2)
	await _images(3)
	_verifier(not _mineur.couper(rocher), "monté dessus")

	# Partir au clavier arrête tout, le rocher est intact.
	await _contre(rocher)
	await _clic_droit(_mineur_vise(rocher))
	await _secondes(1.0)
	_verifier(_mineur.coupe_en_cours() and _mineur._coups == 1, "un premier coup")
	Input.action_press("reculer")
	await _secondes(0.3)
	Input.action_release("reculer")
	_verifier(not _mineur.coupe_en_cours() and Arbres.est_debout(rocher)
		and Arbres.est_dessine(rocher) and _pioche() == null, "partir interrompt, le rocher est entier")


# La hache et la pioche ne servent jamais ensemble.
func _tester_un_seul_metier() -> void:
	print("\n-- Un métier à la fois --")
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_02")
	await _devant(arbre)
	_bucheron.reglages["portee"] = 100.0
	var rocher: StaticBody3D = _rochers()[1]
	await _contre(rocher)
	_verifier(_bucheron.couper(arbre) and _bucheron.coupe_en_cours(), "il coupe un arbre")
	_verifier(_mineur.couper(rocher) and not _bucheron.coupe_en_cours(), "il passe au rocher : la hache est rangée")
	_verifier(_squelette_du_heros().find_children("HacheBucheron*", "", false, false).all(
		func(n: Node) -> bool: return n.is_queued_for_deletion()), "une seule chose en main")
	_mineur.interrompre()
	await _images(3)


# La mort remet la carte à zéro en la rechargeant : les rochers sont entiers, la
# pierre du sac est gardée par la sauvegarde.
func _tester_carte_neuve() -> void:
	print("\n-- La carte rechargée --")
	var rocher: StaticBody3D = _rochers()[0]
	await _contre(rocher)
	_mineur.reglages["coups"] = 1
	_verifier(_mineur.couper(rocher), "on mine d'un seul coup")
	await _secondes(3.5)
	_verifier(not Arbres.est_debout(rocher), "le rocher est en morceaux")
	var pierres := _sac.compter("pierre")
	var auto: Node = root.get_node("Sauvegarde")
	auto.demander_sauvegarde()
	await _secondes(1.0)
	_scene.free()
	_sac.vider()
	auto.demarrer()
	await _ouvrir_scene()
	_mineur = _scene.get_node("Mineur")
	_verifier(_rochers().all(func(n: Node) -> bool: return Arbres.est_debout(n) and Arbres.est_dessine(n)),
		"tous les rochers sont entiers")
	_verifier(pierres > 0 and _sac.compter("pierre") == pierres and _sac.compter("pioche") == 1,
		"%d pierres et une seule pioche" % _sac.compter("pierre"))
	var donnees: Node = root.get_node("Joueur")
	_verifier(donnees.marchand.vendre("pioche", _sac) != "" and _sac.compter("pioche") == 1, "Gaspard n'achète pas la pioche")
	_verifier(donnees.marchand.vendre("pierre", _sac) == "" and _sac.compter("pierre") == pierres - 1, "il achète la pierre")
	_scene.free()


# Par F1, comme un joueur : la carte se recharge, la partie passe par le fichier.
# Ni perte, ni double, ni cadeau de départ redonné.
func _tester_eteindre_et_rallumer() -> void:
	print("\n-- « bois » et « pierre » éteints puis rallumés --")
	var auto: Node = root.get_node("Sauvegarde")
	auto._automatique = true
	auto._autre_chemin = CHEMIN
	var tous := ["arbalete", "arc", "hache_bucheron", "pioche", "longue_vue", "cuirasse", "cape_elfe", "robe_magicien"]
	var en_plus := {"hache_bucheron": 3, "hache_bucheron:cuivre": 1, "pioche": 2, "buche": 12}
	var outils := {"hache_bucheron": 1, "pioche": 1}
	var places := _sac.nombre_de_cases()  # cases_sac : 32 sur la carte d'essai
	# le cas, le sac, le coffre, les cadeaux déjà reçus (null : sauvegarde d'avant), combien de fois
	for cas: Array in [
			["sac plein, outils dedans", {"epee": places - 2}.merged(outils), [], null, 3],
			["sac plein, outils jamais reçus", {"epee": places}, [], [], 3],
			["hache au coffre, pioche partie", {"epee": 1}, [{"cle": "hache_bucheron", "quantite": 1}], tous, 1],
			["des outils en plus", en_plus, [], tous, 3]]:
		await _ouvrir_une_partie(cas[1], cas[2], cas[3])
		var avant := _possessions()
		# Déjà reçue mais nulle part : la longue-vue, objet divin, revient (#1060). Les outils, non.
		var voulu: Dictionary = cas[1].merged({"longue_vue": 1}) if cas[3] == tous else cas[1]
		_verifier(_sac.vers_dictionnaire() == voulu, "%s : %s" % [cas[0], _sac.vers_dictionnaire()])
		for fois in cas[4]:
			for allume: bool in [false, true]:
				await _regler_les_metiers(allume)
				var apres := _possessions()
				_verifier(_scene.has_node("Bucheron") == allume and _scene.has_node("Mineur") == allume and apres == avant,
					"%s, fois %d : rien n'a bougé" % ["rallumés" if allume else "éteints", fois + 1])
				if apres != avant:
					print("        %s\n        au lieu de %s" % [apres, avant])

	var pierres := _sac.compter("pierre")
	var buches := _sac.compter("buche")
	await _contre(_rochers()[0])
	_verifier(_mineur.couper(_rochers()[0]), "la pioche sert de nouveau")
	while _mineur.coupe_en_cours():
		await physics_frame
	await _secondes(3.0)
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_01")
	await _devant(arbre)
	_verifier(_bucheron.couper(arbre), "la hache aussi")
	while _bucheron.coupe_en_cours():
		await physics_frame
	await _secondes(3.0)
	_verifier(_sac.compter("pierre") > pierres and _sac.compter("buche") > buches,
		"%d pierres et %d bûches de plus" % [_sac.compter("pierre") - pierres, _sac.compter("buche") - buches])

	await _ouvrir_une_partie({"epee": places}, [], [])
	_verifier(_sac.vers_dictionnaire() == {"epee": places} and _sac.places_prises() == places and root.get_node("Joueur").cadeaux == ["longue_vue"],
		"sac plein (%d cases) : rien d'écrasé, les outils sont encore dus ; la longue-vue, elle, est à sa place" % places)
	await _regler_les_metiers(false)
	_sac.retirer("epee", 10)
	await _regler_les_metiers(true)
	_verifier(_sac.compter("hache_bucheron") == 1 and _sac.compter("pioche") == 1 and _sac.compter("longue_vue") == 0
		and root.get_node("Joueur").longue_vue_portee() == "longue_vue" and _sac.compter("epee") == places - 10,
		"de la place : les outils de départ arrivent, la longue-vue n'a pas bougé")
	await _regler_les_metiers(false)
	await _regler_les_metiers(true)
	_verifier(_sac.compter("hache_bucheron") == 1 and _sac.compter("pioche") == 1, "une seule fois")
	_scene.free()


func _ouvrir_une_partie(sac: Dictionary, coffre: Array, cadeaux: Variant) -> void:
	if is_instance_valid(_scene):
		_scene.free()
	var joueur := {"inventaire": sac, "proteges": ["hache_bucheron"]}
	if cadeaux != null:
		joueur["cadeaux"] = cadeaux
	FileAccess.open(CHEMIN, FileAccess.WRITE).store_string(JSON.stringify({"version": 5, "compte": {"coffre": coffre},
		"partie": {"position": {"x": 0.0, "y": 1.0, "z": 0.0}, "joueur": joueur}}))
	root.get_node("Joueur").reinitialiser()
	await _ouvrir_scene()
	_mineur = _scene.get_node("Mineur")


func _regler_les_metiers(allume: bool) -> void:
	var ancienne: Node = _scene
	Catalogue.forcer_systeme("bois", allume)
	ancienne.get_node("Essais/PanneauF1").regler_systeme("pierre", allume)
	while is_instance_valid(ancienne) or current_scene == null or not current_scene.is_node_ready():
		await process_frame
	await _suivre_la_scene(current_scene)
	_mineur = _scene.get_node_or_null("Mineur")


func _possessions() -> Dictionary:
	var joueur: Node = root.get_node("Joueur")
	var cases := _sac.cases()
	while not cases.is_empty() and cases.back().is_empty():
		cases.pop_back()
	return {"cases": cases, "sac": _sac.vers_dictionnaire(), "proteges": _sac.proteges.duplicate(),
		"cadeaux": joueur.cadeaux.duplicate(), "porte": joueur.personnage.equipement.vers_dictionnaire(),
		"coffre": root.get_node("Sauvegarde").coffre.vers_dictionnaire(), "or": _sac.pieces}


func _tester_carte_de_jeu() -> void:
	print("\n-- La carte de jeu ne change pas --")
	root.get_node("Joueur").reinitialiser()
	_sac.ajouter("pioche")
	await _ouvrir_scene("res://scenes/main.tscn")
	_verifier(not Catalogue.systeme_actif("pierre") and _sac.compter("pioche") == 1 and not _scene.has_node("Mineur"),
		"pas de mineur, une pioche déjà possédée reste au sac")
	_verifier(_scene.find_children("Rocher*", "StaticBody3D", true, false).is_empty(), "ni gros rochers")
	_scene.free()
