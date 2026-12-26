extends SceneTree
## =============================================================================
## mesurer_decor.gd — ce que le décor coûte à dessiner, selon les réglages
## =============================================================================
## Ouvre UNE fenêtre (les compteurs de rendu valent zéro en --headless) et se
## ferme seul. Aucune image par seconde : seulement des comptes (objets,
## triangles, appels de dessin), identiques d'une machine à l'autre.
##
## Usage :
##   SORTIE=/un/dossier godot --path . --script res://outils/mesurer_decor.gd
## Écrit mesures.json, tableaux.txt et des captures PNG dans SORTIE.

const TITRE := "mesure-bulle-decor"
const ORIENTATIONS := 8
const LIEUX := {
	"depart": Vector2(0, 0), "foret": Vector2(-36, 32),
	"colline": Vector2.INF, "porte_chateau": Vector2(47, -9),
}
## [nom, côté des cases (0 = sans découpe), rayon détails, distance arbres]
const VARIANTES := [
	["avant", 0, 0, 0],
	["cases15", 15, 0, 0], ["cases25", 25, 0, 0], ["cases40", 40, 0, 0],
	["c15_b100", 15, 100, 200], ["c25_b100", 25, 100, 200], ["c40_b100", 40, 100, 200],
]
const COMPTEURS := {
	"objets": Viewport.RENDER_INFO_OBJECTS_IN_FRAME,
	"triangles": Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME,
	"appels": Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME,
}

var _sortie := ""
var _main: Node
var _joueur: Node3D
var _pivot: Node3D
var _bulle: Node
var _positions := {}


func _initialize() -> void:
	_sortie = OS.get_environment("SORTIE")
	if _sortie == "":
		_sortie = "user://mesures_decor"
	DirAccess.make_dir_recursive_absolute(_sortie)
	DisplayServer.window_set_title(TITRE)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_mesurer()


func _images(n: int = 3) -> void:
	for i in n:
		await process_frame


func _preparer() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	DisplayServer.window_set_title(TITRE)
	_joueur = _main.get_node("Player")
	_pivot = _joueur.get_node("CameraPivot")
	_bulle = _main.get_node("BulleDecor")
	# Scène figée : mêmes images d'une variante à l'autre.
	_joueur.set_physics_process(false)
	_joueur.get_node("AnimationPlayer").process_mode = Node.PROCESS_MODE_DISABLED
	var ennemis := _main.get_node_or_null("Ennemis")
	if ennemis != null:
		ennemis.process_mode = Node.PROCESS_MODE_DISABLED
		ennemis.visible = false
	_main.get_node("Hud").visible = false
	await _images(10)
	for lieu in LIEUX:
		var p: Vector2 = LIEUX[lieu]
		if p == Vector2.INF:
			p = _colline()
		_positions[lieu] = Vector3(p.x, _sol(p), p.y)


## Le coin des collines le plus garni de rochers et de buissons.
func _colline() -> Vector2:
	var points: Array[Vector2] = []
	for paquet in _main.get_node("DecorsCollines").find_children("*", "MultiMeshInstance3D", false, false):
		var b: PackedFloat32Array = paquet.multimesh.buffer
		for i in paquet.multimesh.instance_count:
			points.append(Vector2(b[i * 12 + 3], b[i * 12 + 11]))
	var meilleur := points[0]
	var record := 0
	for p in points:
		var n := 0
		for q in points:
			if p.distance_to(q) < 30.0:
				n += 1
		if n > record and p.length() > 80.0:
			record = n
			meilleur = p
	return meilleur


func _sol(p: Vector2) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.y), Vector3(p.x, -50, p.y), 1)
	var sol: Node = _main.get_node("Terrain/Sol")
	var exclus: Array[RID] = []
	while true:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			return 0.0
		if touche.collider == sol:
			return touche.position.y
		exclus.append(touche.rid)
	return 0.0


func _appliquer(v: Array) -> void:
	if v[1] == 0:
		_bulle.defaire()
	else:
		_bulle.taille_case = v[1]
		_bulle.rayon_details = v[2]
		_bulle.distance_arbres = v[3]
		_bulle.construire()


func _placer(lieu: String, orientation: int) -> void:
	_joueur.global_position = _positions[lieu]
	_pivot.rotation.y = TAU * orientation / ORIENTATIONS


func _compter() -> Dictionary:
	var r := {}
	for nom in COMPTEURS:
		var visibles := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, COMPTEURS[nom])
		var ombres := root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, COMPTEURS[nom])
		r[nom] = visibles + ombres
		r[nom + "_ombres"] = ombres
	return r


func _capture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _mesurer() -> void:
	await _preparer()
	var resultats := {}
	for v in VARIANTES:
		_appliquer(v)
		await _images(5)
		var donnees := {
			"noeuds": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"memoire_video": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
			"memoire": Performance.get_monitor(Performance.MEMORY_STATIC),
			"lieux": {},
		}
		for lieu in _positions:
			var vues := []
			for o in ORIENTATIONS:
				_placer(lieu, o)
				await _images(2)
				vues.append(_compter())
			donnees.lieux[lieu] = vues
		resultats[v[0]] = donnees
		printerr("variante ", v[0], " mesurée")
		_ecrire(resultats)
	await _captures()
	await _comparer_bords()
	quit()


## Captures avant / après aux 4 endroits.
func _captures() -> void:
	for v in [VARIANTES[0], VARIANTES[6]]:
		_appliquer(v)
		for lieu in _positions:
			for o in [2, 6]:
				_placer(lieu, o)
				await _images(6)
				(await _capture()).save_png("%s/%s_%s_%d.png" % [_sortie, v[0], lieu, o])


## Aucun arbre ni aucune ombre ne doit manquer avec les cases : on compare les
## images pixel par pixel avec le décor non découpé, sans niveaux de détail ni
## eau animée, sans limite de distance.
func _comparer_bords() -> void:
	root.mesh_lod_threshold = 0.0
	_main.get_node("Terrain/Eau").visible = false
	var references := {}
	var bilan := ""
	for v in [VARIANTES[0], VARIANTES[0], VARIANTES[1], VARIANTES[2], VARIANTES[3]]:
		_appliquer(v)
		var temoin: bool = v[0] == "avant" and not references.is_empty()
		var pire := 0
		for lieu in _positions:
			for o in ORIENTATIONS:
				# Rotation rapide : on vient d'une direction opposée.
				_placer(lieu, o + 4)
				await _images()
				_placer(lieu, o)
				await _images()
				var image := await _capture()
				var cle := "%s%d" % [lieu, o]
				if not references.has(cle):
					references[cle] = image
					continue
				pire = maxi(pire, _pixels_differents(references[cle], image))
		if references.size() > 0 and (v[0] != "avant" or temoin):
			bilan += "bords %s : au pire %d pixels différents du décor non découpé\n" % ["témoin" if temoin else v[0], pire]
	print(bilan)
	var fichier := FileAccess.open(_sortie + "/bords.txt", FileAccess.WRITE)
	fichier.store_string(bilan)


func _pixels_differents(a: Image, b: Image) -> int:
	var da := a.get_data()
	var db := b.get_data()
	if da == db:
		return 0
	@warning_ignore("integer_division")
	var canaux := da.size() / (a.get_width() * a.get_height())
	var n := 0
	for i in range(0, da.size(), canaux):
		if absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2]) > 24:
			n += 1
	return n


func _ecrire(resultats: Dictionary) -> void:
	var f := FileAccess.open(_sortie + "/mesures.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(resultats))
	f.close()
	var texte := "variante;lieu;appels moy;appels max;triangles min;triangles moy;triangles max;objets min;objets max;triangles ombres moy\n"
	for v in resultats:
		var tout := []
		for lieu in resultats[v].lieux:
			var vues: Array = resultats[v].lieux[lieu]
			tout.append_array(vues)
			texte += _ligne(v, lieu, vues)
		texte += _ligne(v, "TOUS", tout)
		texte += "%s : noeuds=%d memoire=%d video=%d\n" % [v, resultats[v].noeuds, resultats[v].memoire, resultats[v].memoire_video]
	var t := FileAccess.open(_sortie + "/tableaux.txt", FileAccess.WRITE)
	t.store_string(texte)


func _ligne(variante: String, lieu: String, vues: Array) -> String:
	var s := func(cle: String) -> Array:
		var valeurs := vues.map(func(x): return x[cle])
		return [valeurs.min(), valeurs.reduce(func(a, b): return a + b) / valeurs.size(), valeurs.max()]
	var a: Array = s.call("appels")
	var t: Array = s.call("triangles")
	var o: Array = s.call("objets")
	var to: Array = s.call("triangles_ombres")
	return "%s;%s;%d;%d;%d;%d;%d;%d;%d;%d\n" % [variante, lieu, a[1], a[2], t[0], t[1], t[2], o[0], o[2], to[1]]
