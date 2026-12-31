extends SceneTree
## =============================================================================
## mesure_nord.gd — Ce que les scripts coûtent à la porte du nord, morceau par morceau
## =============================================================================
##   godot --headless --path . -s res://outils/rendu/mesure_nord.gd -- <dossier> [heros_x heros_z]
## Partie neuve sur la carte d'essai. Le pays du nord est posé d'un coup (etre_pret), puis le
## héros attend devant la porte, côté carte d'essai, à 12 m. On mesure le temps des scripts
## (_process) et de la physique, en moyenne sur IMAGES images, avec tout, puis chaque morceau
## arrêté à son tour (ses _process et _physics_process, pas ses formes) : les enfants du pays, ceux de ses lieux, de son
## décor, et les ennemis de chaque côté de la porte. Sans image (--headless) : le processeur
## seul, ce qui se mesure sur le serveur. Une ligne « NORD » par mesure, tout dans
## <dossier>/nord.json. Rien n'est changé dans le jeu.

const CARTE := "res://scenes/essai.tscn"
const IMAGES := 120
## Au-delà de ce gain (ms de scripts ou de physique), on regarde aussi les enfants.
const DESCEND_MS := 0.4

var _dossier := ""
var _joueur: Node3D
var _pays: Node3D
var _resultat := {}
var _t0 := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_t0 = Time.get_ticks_msec()
	seed(7)
	var mots := OS.get_cmdline_user_args()
	_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(120)
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	_pays = get_first_node_in_group("pays_voisins") as Node3D
	if _pays == null:
		_noter("pays du nord absent")
		quit(1)
		return
	var porte: Vector2 = _pays._porte
	var ici := Vector3(porte.x, 0, porte.y + 12.0)
	if mots.size() >= 3:
		ici = Vector3(float(mots[1]), 0, float(mots[2]))
	_resultat["heros"] = str(ici)
	# Avant le pays : la même place, la carte seule.
	_joueur.global_position = _sol(ici) + Vector3.UP * 0.3
	await _images(200)
	_resultat["sans_pays_pose"] = await _mesurer()
	_noter("devant la porte, pays %s : %s" % [_pays.Etat.keys()[_pays.etat], JSON.stringify(_resultat["sans_pays_pose"])])
	var t := Time.get_ticks_msec()
	_pays.etre_pret(Vector3(porte.x, 0, porte.y - 20.0))
	_noter("pays posé d'un coup en %d ms" % (Time.get_ticks_msec() - t))
	_joueur.global_position = _sol(ici) + Vector3.UP * 0.3
	await _images(300)  # les ennemis de la bulle arrivent un par image
	_joueur.process_mode = Node.PROCESS_MODE_DISABLED  # il reste là, même sans sol dessous
	var base := await _mesurer()
	_resultat["tout"] = base
	_noter("tout : %s" % JSON.stringify(base))
	_resultat["morceaux"] = await _morceaux(base)
	var fin := await _mesurer()
	_resultat["tout_a_la_fin"] = fin
	_noter("tout, à la fin : %s" % JSON.stringify(fin))
	_ecrire()
	_noter("finie en %d s" % ((Time.get_ticks_msec() - _t0) / 1000))
	quit()


func _morceaux(base: Dictionary) -> Array:
	var sortie := []
	var a_voir: Array = []
	for n in _pays.get_children():
		a_voir.append(n)
	for n in current_scene.get_children():
		if n != _pays and n != _joueur:
			a_voir.append(n)
	var essais := current_scene.get_node_or_null("Essais")
	if essais != null:
		for n in essais.get_children():
			if n != _pays:
				a_voir.append(n)
	var vus := 0
	while not a_voir.is_empty() and vus < 160:
		var n: Node = a_voir.pop_front()
		if not is_instance_valid(n) or not n.can_process():
			continue
		vus += 1
		var actifs := _actifs(n)
		if actifs == Vector2i.ZERO:
			continue
		var arretes := _arreter(n)
		await _images(3)
		var m := await _mesurer(40)
		_reprendre(arretes)
		await _images(3)
		var d := {"morceau": str(current_scene.get_path_to(n)), "scripts_ms": snappedf(base["scripts_ms"] - m["scripts_ms"], 0.01),
			"physique_ms": snappedf(base["physique_ms"] - m["physique_ms"], 0.01), "noeuds": n.get_child_count(),
			"en_process": actifs.x, "en_physique": actifs.y,
			"script": n.get_script().resource_path if n.get_script() != null else ""}
		_noter("morceau %s" % JSON.stringify(d))
		sortie.append(d)
		if (d["scripts_ms"] > DESCEND_MS or d["physique_ms"] > DESCEND_MS) and n.get_child_count() > 1:
			for c in n.get_children():
				a_voir.append(c)
		_ecrire()
	sortie.sort_custom(func(x, y) -> bool: return x["scripts_ms"] > y["scripts_ms"])
	return sortie


## Les _process et _physics_process de [param n] et de ses enfants arrêtés ; les formes qui
## arrêtent restent : rien ne tombe. Rend ce qu'il faut relancer.
func _arreter(n: Node) -> Array:
	var r := []
	for c: Node in [n] + n.find_children("*", "", true, false):
		if c.is_processing() or c.is_physics_processing():
			r.append([c, c.is_processing(), c.is_physics_processing()])
			c.set_process(false)
			c.set_physics_process(false)
	return r


func _reprendre(arretes: Array) -> void:
	for a: Array in arretes:
		if is_instance_valid(a[0]):
			(a[0] as Node).set_process(a[1])
			(a[0] as Node).set_physics_process(a[2])


## Combien de nœuds, dessous, ont un _process et un _physics_process qui tournent.
func _actifs(n: Node) -> Vector2i:
	var r := Vector2i.ZERO
	for c in [n] + n.find_children("*", "", true, false):
		r += Vector2i(int(c.is_processing()), int(c.is_physics_processing()))
	return r


func _mesurer(n := IMAGES) -> Dictionary:
	var s := 0.0
	var p := 0.0
	var pire := 0.0
	for i in n:
		await process_frame
		var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		s += ms
		pire = maxf(pire, ms)
		p += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	return {"scripts_ms": snappedf(s / n, 0.01), "physique_ms": snappedf(p / n, 0.01), "pire_scripts_ms": snappedf(pire, 0.01),
		"noeuds": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "ennemis": get_nodes_in_group("ennemis").size()}


func _ecrire() -> void:
	var f := FileAccess.open(_dossier.path_join("nord.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_resultat, "\t"))
	f.close()


func _noter(texte: String) -> void:
	print("NORD [%ds] %s" % [(Time.get_ticks_msec() - _t0) / 1000, texte])


func _sol(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 80, p + Vector3.DOWN * 80)
	q.collision_mask = 1
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if h else p


func _images(n: int) -> void:
	for i in n:
		await process_frame
