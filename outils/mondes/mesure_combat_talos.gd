extends SceneTree
## =============================================================================
## mesure_combat_talos.gd — Ce que coûte le combat de Talos : calcul, physique, dessin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mondes/mesure_combat_talos.gd -- <dossier> combat [secondes : 45]
##   godot --resolution 960x540 --fixed-fps 20 --path . -s res://outils/mondes/mesure_combat_talos.gd -- <dossier> dessin [secondes : 20] [sans_vues] [prepare]
## « combat », sans rendu : un pilote se bat, les murs mugissent ; la durée de chaque image
## (calcul et physique ensemble), les plus longues avec ce que le journal disait, et ce que
## coûte à calculer chaque morceau du monde, arrêté à son tour.
## « dessin », avec un vrai rendu : du parvis vers Talos puis vers le labyrinthe, ce qui est
## dessiné (appels de dessin, objets, triangles, ombres), et ce qu'en coûte chaque morceau,
## caché à son tour ; puis le même combat, dessiné : une image bien plus longue que les autres
## est une matière préparée à son premier dessin, et le journal dit laquelle. Peu d'images : un
## serveur sans carte graphique dessine au processeur (compter 12 Go de mémoire et une seconde
## par image sur la carte d'essai). « prepare » : avec les matières du combat dessinées
## d'avance (talos.gd, éteint dans le jeu), pour comparer avec et sans sur une même machine.
##
## Les comptes de dessin ne dépendent pas de la carte graphique : ils se comparent d'une
## version à l'autre. Les durées sont celles de la machine qui mesure. « scripts_pire_ms » et
## « physique_pire_ms » sont les moniteurs de Godot : la pire image de la dernière seconde.
## Une ligne « MESURE » par compte, et tout dans <dossier>/mesure.json.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Pilote := preload("res://scripts/mondes/talos/pilote_talos.gd")
const Talos := preload("res://scripts/mondes/talos/talos.gd")
const PIRES := 12

var _dossier := ""
var _heros: CharacterBody3D
var _monde: Node3D
var _talos: Node3D
var _resultat := {}
var _lignes: Array[String] = []
var _dessine := true
var _images_par_mesure := 40


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0] if not mots.is_empty() else "/tmp/mesure_talos"
	var mode := mots[1] if mots.size() > 1 else "combat"
	var secondes := float(mots[2]) if mots.size() > 2 else 45.0
	DirAccess.make_dir_recursive_absolute(_dossier)
	Talos.prepare_d_avance = "prepare" in mots
	_dessine = DisplayServer.get_name() != "headless"
	if mode == "dessin":
		_images_par_mesure = 6
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var t := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	await _images(10)
	_heros = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	var passage := PassageMonde.de(_heros)
	var t_monde := Time.get_ticks_msec()
	Commandes.executer("/monde labyrinthe")
	while not passage.ailleurs() or passage._en_route:
		await process_frame
	_resultat["ouverture_s"] = {"carte": (t_monde - t) / 1000.0, "labyrinthe": (Time.get_ticks_msec() - t_monde) / 1000.0}
	print("MESURE ouverture %s" % JSON.stringify(_resultat["ouverture_s"]))
	await _images(10)
	_monde = passage.monde
	_talos = _monde.combat
	print("MESURE rendu : %s" % ("dessiné (%s)" % RenderingServer.get_video_adapter_name() if _dessine else "aucun (--headless) : calcul et physique seulement"))
	_resultat["rendu"] = RenderingServer.get_video_adapter_name() if _dessine else "aucun"
	_resultat["noeuds"] = _compter_les_noeuds()
	print("MESURE noeuds %s" % JSON.stringify(_resultat["noeuds"]))
	if mode == "dessin":
		if not "sans_vues" in mots:
			await _vues()
		await _combat(secondes if mots.size() > 2 else 20.0)
	else:
		_talos.process_mode = Node.PROCESS_MODE_DISABLED  # au repos, le temps de compter
		_regarder(Vector2(0.0, -70.0), Vector2(0.0, 0.0))
		_resultat["calcul"] = await _arreter_a_son_tour()
		_talos.process_mode = Node.PROCESS_MODE_INHERIT
		await _combat(secondes)
	var f := FileAccess.open(_dossier.path_join("mesure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_resultat, "\t"))
	f.close()
	print("MESURE finie")
	Commandes.executer("/monde")
	while passage.ailleurs() or passage._en_route:
		await process_frame
	quit(0)


func _images(combien: int) -> void:
	for i in combien:
		await process_frame


# --- Ce qui est posé dans le monde ----------------------------------------------------

func _compter_les_noeuds() -> Dictionary:
	var compte := {"tous": 0, "maillages": 0, "corps_solides": 0, "formes": 0, "particules": 0, "lumieres": 0, "qui_calculent": 0}
	for n: Node in _monde.find_children("*", "", true, false):
		compte["tous"] += 1
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			compte["maillages"] += 1
		if n is PhysicsBody3D:
			compte["corps_solides"] += 1
		if n is CollisionShape3D and not n.disabled:
			compte["formes"] += 1
		if n is CPUParticles3D or n is GPUParticles3D:
			compte["particules"] += 1
		if n is Light3D:
			compte["lumieres"] += 1
		if n.is_processing() or n.is_physics_processing():
			compte["qui_calculent"] += 1
	return compte


# Les morceaux du monde, cachés ou arrêtés à leur tour.
func _morceaux() -> Dictionary:
	var m := {
		"murs": [_monde.get_node("Murs")],
		"decor": [_monde.get_node("Decor")],
		"fil": [_monde.get_node("Fil")],
		"mer_au_large": [_monde.get_node("Large")],
		"terrain": [_monde.terrain],
		"ennemis": _monde.ennemis.filter(func(e: Variant) -> bool: return is_instance_valid(e)),
		"talos": [_talos],
	}
	return m


func _vues() -> void:
	var talos_ici: Vector2 = _talos.ici()
	_talos.process_mode = Node.PROCESS_MODE_DISABLED  # au repos, à sa place, le temps des vues
	for vue: Array in [["vers_talos", Vector2(0.0, -62.0), talos_ici], ["vers_le_labyrinthe", Vector2(0.0, -70.0), Vector2(0.0, 0.0)]]:
		var nom: String = vue[0]
		_regarder(vue[1], vue[2])
		await _images(8)
		_resultat[nom] = await _mesurer(_images_par_mesure)
		print("MESURE %s %s" % [nom, JSON.stringify(_resultat[nom])])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_dossier.path_join("vue_%s.jpg" % nom), 0.85)
		_resultat["dessin_" + nom] = await _cacher_a_son_tour(_resultat[nom])
	_talos.process_mode = Node.PROCESS_MODE_INHERIT


func _regarder(de: Vector2, vers: Vector2) -> void:
	_heros.process_mode = Node.PROCESS_MODE_INHERIT
	_heros.global_position = _monde.to_global(Vector3(de.x, _monde.hauteur(de.x, de.y) + 0.1, de.y))
	_heros.velocity = Vector3.ZERO
	var sens := vers - de
	_heros.cap = atan2(sens.x, sens.y)
	_heros.camera_rig.rotation.y = _heros.cap + PI
	_heros.reset_physics_interpolation()


func _cacher_a_son_tour(tout: Dictionary) -> Dictionary:
	var couts := {}
	var morceaux := _morceaux()
	var soleil := _monde.get_node_or_null("Soleil") as DirectionalLight3D
	for nom: String in morceaux.keys() + ["ombres_du_soleil"]:
		if nom == "ombres_du_soleil":
			if soleil == null:
				continue
			soleil.shadow_enabled = false
		else:
			for n: Node3D in morceaux[nom]:
				n.visible = false
		await _images(2)
		var sans := await _mesurer(_images_par_mesure)
		if nom == "ombres_du_soleil":
			soleil.shadow_enabled = true
		else:
			for n: Node3D in morceaux[nom]:
				n.visible = true
		couts[nom] = {"appels": tout["appels"] - sans["appels"], "triangles": tout["triangles"] - sans["triangles"],
			"appels_ombres": tout["appels_ombres"] - sans["appels_ombres"], "image_ms": snappedf(tout["image_ms"] - sans["image_ms"], 0.1)}
		print("MESURE   ce que coûte à dessiner « %s » : %s" % [nom, JSON.stringify(couts[nom])])
	var reste := {"appels": tout["appels"], "triangles": tout["triangles"], "appels_ombres": tout["appels_ombres"]}
	for nom: String in morceaux:
		for cle: String in reste:
			reste[cle] -= couts[nom][cle]
	couts["le_reste"] = reste
	print("MESURE   le reste (la carte d'essai au loin, le héros, l'écran) : %s" % JSON.stringify(reste))
	await _images(2)
	return couts


func _arreter_a_son_tour() -> Dictionary:
	var couts := {}
	var morceaux := _morceaux()
	morceaux.erase("talos")  # il est déjà arrêté : son calcul se lit pendant le combat
	morceaux["heros"] = [_heros]
	var tout := await _mesurer(_images_par_mesure * 3)
	print("MESURE calcul au repos, tout en marche : %.2f ms par image" % tout["image_ms"])
	for nom: String in morceaux:
		for n: Node in morceaux[nom]:
			n.process_mode = Node.PROCESS_MODE_DISABLED
		var sans := await _mesurer(_images_par_mesure * 3)
		for n: Node in morceaux[nom]:
			n.process_mode = Node.PROCESS_MODE_INHERIT
		couts[nom] = snappedf(tout["image_ms"] - sans["image_ms"], 0.01)
		print("MESURE   ce que coûte à calculer « %s » : %.2f ms par image" % [nom, couts[nom]])
	couts["tout"] = tout["image_ms"]
	return couts


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var cles := {
		"appels": RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME,
		"objets": RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME,
		"triangles": RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME,
	}
	var vues := {
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
	}
	var temps := {"scripts_pire_ms": Performance.TIME_PROCESS, "physique_pire_ms": Performance.TIME_PHYSICS_PROCESS}
	var durees := []
	var avant := Time.get_ticks_usec()
	for i in n:
		await process_frame
		durees.append((Time.get_ticks_usec() - avant) / 1000.0)
		avant = Time.get_ticks_usec()
		for k: String in cles:
			somme[k] = somme.get(k, 0.0) + RenderingServer.get_rendering_info(cles[k])
		for k: String in vues:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(vues[k][0], vues[k][1])
		for k: String in temps:
			somme[k] = somme.get(k, 0.0) + Performance.get_monitor(temps[k]) * 1000.0
	var m := {}
	for k: String in somme:
		m[k] = snappedf(somme[k] / n, 0.01)
	durees.sort()
	m["image_ms"] = snappedf(durees[n / 2], 0.01)  # celle du milieu
	return m


# --- Le combat, image après image --------------------------------------------------------

func _combat(secondes: float) -> void:
	_regarder(Vector2(0.0, -66.0), _talos.ici())
	var pilote := Pilote.new(_heros, _talos)
	pilote.hasard.seed = 100
	_talos.tirage.seed = 1
	var images := []
	await _images(3)
	var dernier := Time.get_ticks_usec()
	var vu := _lignes.size()
	var mugi := false
	var duree := 0.0
	var depart := Engine.get_physics_frames()
	while duree < secondes:
		var avant := duree
		await process_frame
		duree = (Engine.get_physics_frames() - depart) / float(Engine.physics_ticks_per_second)
		pilote.jouer(maxf(duree - avant, 0.001))
		# Un mugissement au milieu du combat, sans attendre celui du monde : ce que coûtent les murs.
		if not mugi and duree > secondes * 0.5 and _talos.en_cours():
			mugi = true
			_monde.murs.mugir()
		if not _talos.est_vivant():
			_talos.recommencer()
		var maintenant := Time.get_ticks_usec()
		images.append({"s": snappedf(duree, 0.01), "image_ms": (maintenant - dernier) / 1000.0,
			"scripts_pire_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"physique_pire_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			"appels": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"journal": _lignes.slice(vu)})
		vu = _lignes.size()
		dernier = maintenant
	Pilote.tout_relacher()
	var bilan := {}
	for cle: String in ["image_ms", "appels", "triangles"]:
		var valeurs := images.map(func(i: Dictionary) -> float: return i[cle])
		valeurs.sort()
		bilan[cle] = {"milieu": snappedf(valeurs[valeurs.size() / 2], 0.01), "95": snappedf(valeurs[int(valeurs.size() * 0.95)], 0.01), "pire": snappedf(valeurs[-1], 0.01)}
		print("MESURE combat %s : %s" % [cle, JSON.stringify(bilan[cle])])
	# Les images les plus longues, et ce qui venait de se passer (le journal de la demi-seconde d'avant).
	var rangs := range(images.size())
	rangs.sort_custom(func(a: int, b: int) -> bool: return images[a]["image_ms"] > images[b]["image_ms"])
	var pires := []
	for r: int in rangs.slice(0, PIRES):
		var autour: Array = []
		for k in range(maxi(r - 30, 0), r + 1):
			autour.append_array(images[k]["journal"])
		var image: Dictionary = images[r].duplicate()
		image["journal"] = autour.slice(-4)
		image["image_ms"] = snappedf(image["image_ms"], 0.1)
		image.erase("scripts_pire_ms")
		image.erase("physique_pire_ms")
		pires.append(image)
		print("MESURE   image longue à %.2f s : %.1f ms ; %s" % [image["s"], image["image_ms"],
			" | ".join(image["journal"].map(func(l: String) -> String: return l.left(110)))])
	bilan["images"] = images.size()
	bilan["pires"] = pires
	bilan["compte"] = _talos.compte.duplicate()
	_resultat["combat"] = bilan
	if _dessine:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_dossier.path_join("vue_combat.jpg"), 0.85)
