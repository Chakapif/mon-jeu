extends SceneTree
## =============================================================================
## mesure_nord.gd — Ce que les scripts coûtent à la porte du nord, morceau par morceau
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/rendu/mesure_nord.gd -- <dossier> [pose]
## « pose » : la pose du pays faite étape par étape, le temps de chacune.
## Partie neuve sur la carte d'essai, sans image (--headless) : le processeur seul, ce qui se
## mesure sur le serveur. Une image du jeu = un pas de physique (--fixed-fps 60) ; on compte le
## temps qu'elle prend vraiment (horloge), scripts, physique et serveurs compris, en moyenne et
## au pire. Les moniteurs de Godot ne servent pas : ils ne changent qu'une fois par seconde.
##   1. au départ ;
##   2. le héros posé à 12 m de la porte du nord, côté carte d'essai : chaque seconde, ce qu'ont
##      pris les images pendant que le pays se prépare et se pose (« arrivee ») ;
##   3. une fois le pays là : tout, puis chaque morceau arrêté à son tour (ses _process et
##      _physics_process, pas ses formes : rien ne tombe), les ennemis de chaque côté de la porte,
##      et le pays entier (« sans_pays » : caché et arrêté).
## Une ligne « NORD » par mesure, tout dans <dossier>/nord.json. Rien n'est changé dans le jeu.

const CARTE := "res://scenes/essai.tscn"
const IMAGES := 180
## Au-delà de ce gain (ms par image), on regarde aussi les enfants.
const DESCEND_MS := 0.3
## Une image plus longue se note, avec où en est le pays.
const LENTE_MS := 20.0

var _dossier := ""
var _joueur: Node3D
var _pays: Node3D
var _resultat := {}
var _t0 := 0
var _lentes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_t0 = Time.get_ticks_msec()
	seed(7)
	_dossier = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(300)
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	_pays = get_first_node_in_group("pays_voisins") as Node3D
	if _pays == null:
		_noter("pays du nord absent")
		quit(1)
		return
	_resultat["depart"] = await _mesurer()
	_noter("au départ : %s" % JSON.stringify(_resultat["depart"]))
	var porte: Vector2 = _pays._porte
	var ici := _sol(Vector3(porte.x, 0, porte.y + 12.0)) + Vector3.UP * 0.3
	_joueur.global_position = ici
	_resultat["arrivee"] = []
	if "pose" in OS.get_cmdline_user_args():
		await _poser_a_la_main()
	for s in 20:  # vingt secondes de jeu
		var m := await _mesurer(60)
		m["pays"] = _pays.Etat.keys()[_pays.etat]
		_resultat["arrivee"].append(m)
		_noter("arrivée, seconde %d : %s" % [s, JSON.stringify(m)])
	while not _pays.est_la():
		await _images(60)
		_noter("le pays n'est pas encore là : %s" % _pays.Etat.keys()[_pays.etat])
	_resultat["pose"] = {"plus_long_morceau_ms": snappedf(_pays._pire_ms, 0.1), "morceaux_longs": Array(_pays.longs),
		"images_lentes": _lentes}
	_noter("pose : %s" % JSON.stringify(_resultat["pose"]))
	_joueur.global_position = ici
	await _images(120)
	_joueur.process_mode = Node.PROCESS_MODE_DISABLED  # il reste là, même sans sol dessous
	var base := await _mesurer()
	_resultat["tout"] = base
	_noter("tout : %s" % JSON.stringify(base))
	_resultat["morceaux"] = await _morceaux(base, porte)
	_pays.visible = false
	var arretes := _arreter([_pays])
	await _images(10)
	_resultat["sans_pays"] = await _mesurer()
	_noter("sans le pays (caché, arrêté) : %s" % JSON.stringify(_resultat["sans_pays"]))
	_reprendre(arretes)
	_pays.visible = true
	await _images(10)
	_resultat["tout_a_la_fin"] = await _mesurer()
	_noter("tout, à la fin : %s" % JSON.stringify(_resultat["tout_a_la_fin"]))
	_ecrire()
	_noter("finie en %d s" % ((Time.get_ticks_msec() - _t0) / 1000))
	quit()


## La pose du pays faite ici, étape par étape, comme pays_voisin.gd la fait (_travailler) :
## le temps de chacune, les plus longues d'abord.
func _poser_a_la_main() -> void:
	while _pays.etat == _pays.Etat.LOIN:
		await process_frame
	_pays.set_process(false)
	var t := Time.get_ticks_usec()
	while not ((_pays._tache < 0 or WorkerThreadPool.is_task_completed(_pays._tache)) and _pays._fichiers_lus()):
		await process_frame
	_noter("pose à la main : préparé en %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	t = Time.get_ticks_usec()
	_pays._poser()
	var etapes := [{"etape": "_poser", "ms": snappedf((Time.get_ticks_usec() - t) / 1000.0, 0.01)}]
	var file: Array = _pays._a_faire
	while not file.is_empty():
		var etape: Callable = file.pop_front()
		t = Time.get_ticks_usec()
		var suite: Variant = etape.call()
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		if suite is Array:
			for i in suite.size():
				file.insert(i, suite[i])
		var arguments := etape.get_bound_arguments().map(func(a: Variant) -> String:
			return str(a.get("id", "")) if a is Dictionary else str(a).left(40))
		etapes.append({"etape": "%s.%s %s" % [str(etape.get_object()).left(40), etape.get_method(), arguments], "ms": snappedf(ms, 0.01)})
	var total := 0.0
	for e: Dictionary in etapes:
		total += e["ms"]
	_pays._arrive()
	_pays.set_process(true)
	etapes.sort_custom(func(a, b) -> bool: return a["ms"] > b["ms"])
	_resultat["pose_a_la_main"] = {"etapes": etapes.size(), "total_ms": snappedf(total, 0.1), "plus_longues": etapes.slice(0, 40)}
	_noter("pose à la main : %d étapes, %.0f ms en tout" % [etapes.size(), total])
	for e: Dictionary in etapes.slice(0, 40):
		_noter("étape %.2f ms : %s" % [e["ms"], e["etape"]])
	_ecrire()


func _morceaux(base: Dictionary, porte: Vector2) -> Array:
	var sortie := []
	var a_voir: Array = []  # [nom, [nœuds]]
	var nord: Array = []
	var sud: Array = []
	for e: Node3D in get_nodes_in_group("ennemis"):
		(nord if e.global_position.z < porte.y else sud).append(e)
	a_voir.append(["ennemis au nord de la porte (%d)" % nord.size(), nord])
	a_voir.append(["ennemis au sud de la porte (%d)" % sud.size(), sud])
	for parent: Node in [_pays, current_scene, current_scene.get_node_or_null("Essais")]:
		if parent == null:
			continue
		for n in parent.get_children():
			if n != _joueur and (parent != current_scene or n.name != "Essais"):
				a_voir.append([str(current_scene.get_path_to(n)), [n]])
	var vus := 0
	while not a_voir.is_empty() and vus < 200:
		var nom: String = a_voir[0][0]
		var noeuds: Array = a_voir.pop_front()[1].filter(is_instance_valid)
		var actifs := Vector2i.ZERO
		for n: Node in noeuds:
			actifs += _actifs(n)
		if actifs == Vector2i.ZERO:
			continue
		vus += 1
		var arretes := _arreter(noeuds)
		await _images(5)
		var m := await _mesurer()
		_reprendre(arretes)
		await _images(5)
		var d := {"morceau": nom, "gain_ms": snappedf(base["image_ms"] - m["image_ms"], 0.01),
			"gain_pire_ms": snappedf(base["pire_ms"] - m["pire_ms"], 0.01),
			"en_process": actifs.x, "en_physique": actifs.y,
			"script": noeuds[0].get_script().resource_path if noeuds.size() == 1 and noeuds[0].get_script() != null else ""}
		_noter("morceau %s" % JSON.stringify(d))
		sortie.append(d)
		if d["gain_ms"] > DESCEND_MS and noeuds.size() == 1 and noeuds[0].get_child_count() > 1:
			for c in noeuds[0].get_children():
				a_voir.append([str(current_scene.get_path_to(c)), [c]])
		_ecrire()
	sortie.sort_custom(func(x, y) -> bool: return x["gain_ms"] > y["gain_ms"])
	return sortie


## Les _process et _physics_process de ces nœuds et de leurs enfants arrêtés ; les formes qui
## arrêtent restent : rien ne tombe. Rend ce qu'il faut relancer.
func _arreter(noeuds: Array) -> Array:
	var r := []
	for n: Node in noeuds:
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


## Le temps vrai de [param n] images : moyenne, médiane, pire.
func _mesurer(n := IMAGES) -> Dictionary:
	var durees := PackedFloat32Array()
	await process_frame
	var avant := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var t := Time.get_ticks_usec()
		durees.append((t - avant) / 1000.0)
		if durees[-1] > LENTE_MS and _pays != null:
			_lentes.append("%.1f ms, pays %s" % [durees[-1], _pays.Etat.keys()[_pays.etat]])
		avant = t
	var somme := 0.0
	for d in durees:
		somme += d
	durees.sort()
	return {"image_ms": snappedf(somme / n, 0.01), "mediane_ms": snappedf(durees[int(n / 2.0)], 0.01),
		"pire_ms": snappedf(durees[n - 1], 0.01), "noeuds": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"ennemis": get_nodes_in_group("ennemis").size()}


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
