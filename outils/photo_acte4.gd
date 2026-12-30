extends SceneTree
## =============================================================================
## photo_acte4.gd — L'histoire, quêtes 16 à 18 : la scène la plus forte de chacune
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_acte4.gd -- dossier
## Trois images, rien d'autre n'est écrit :
##   16-nuits.jpg   les cinq morceaux de la nuit, en planche (nuit_des_esprits.gd)
##   17-morvan.jpg  Morvan, à taille d'homme, devant le héros, le Néant ouvert (morvan_devant.gd)
##   18-lac.jpg     Maëlle au bord de l'eau noire, le ciel qui descend (le_nord_s_endort.gd),
##                  par le vrai chemin : /histoire 18, le héros au lac, il lui parle.

const Nuit := preload("res://scripts/histoire/acte4/nuit_des_esprits.gd")
const Morvan := preload("res://scripts/histoire/acte4/morvan_devant.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 6
const AVANCE := {"air": 0.7, "eau": 0.6, "feu": 0.62, "terre": 0.7, "foudre": 0.85}

var _dossier := "photos"
var _scene: Node
var _joueur: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _les_nuits()
	RenderingServer.render_loop_enabled = false
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	await _morvan()
	await _le_lac()
	quit(0)


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _image() -> Image:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _ecrire(image: Image, nom: String) -> void:
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := image.save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])


# Chacune à son instant, puis les cinq sur une planche (trois en haut, deux en bas).
func _les_nuits() -> void:
	var planche := Image.create(TAILLE.x, TAILLE.y, false, Image.FORMAT_RGB8)
	planche.fill(Color.BLACK)
	var case := Vector2i(TAILLE.x / 3, TAILLE.y / 2)
	var rang := 0
	for element: String in AVANCE:
		var nuit = Nuit.new()
		root.add_child(nuit)
		nuit.commencer(null, {"id": "photo", "esprit": element, "reglages": {"duree_s": 10.0}})
		nuit._dresser()
		nuit._temps = AVANCE[element] * 10.0
		nuit._animer.call(AVANCE[element])
		for i in 3:
			await process_frame
		var vue: Image = await _image()
		vue.resize(case.x, case.y, Image.INTERPOLATE_LANCZOS)
		var x := (rang % 3) * case.x + (case.x / 2 if rang >= 3 else 0)
		planche.blit_rect(vue, Rect2i(Vector2i.ZERO, case), Vector2i(x, (rang / 3) * case.y))
		print("nuit %s dans la planche" % element)
		nuit.queue_free()
		rang += 1
		await process_frame
	_ecrire(planche, "16-nuits")


func _camera(depuis: Vector3, vers: Vector3, fov := 50.0) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = fov
	_scene.add_child(camera)
	camera.look_at_from_position(depuis, vers)
	camera.current = true
	return camera


func _morvan() -> void:
	var lieu := Vector3(40.0, 0.0, -60.0)
	_joueur.global_position = lieu + Vector3.UP * 2.0
	await _attendre(1.0)
	var morvan = Morvan.new()
	root.add_child(morvan)
	morvan.commencer(null, {"id": "photo", "reglages": {"apres_s": 999.0, "neant_haut_m": 45.0, "neant_loin_m": 150.0, "patience_s": 999.0}})
	morvan.apparaitre()
	await _attendre(2.0)
	var la: Node3D = _scene.get_node("MorvanDevant")
	var heros := _joueur.global_position
	var axe := (la.global_position - heros).normalized()
	var cote := axe.cross(Vector3.UP).normalized()
	var camera := _camera(heros - axe * 2.6 + cote * 1.1 + Vector3.UP * 1.7, la.global_position + Vector3.UP * 1.4 + axe * 3.0)
	_ecrire(await _image(), "17-morvan")
	RenderingServer.render_loop_enabled = false
	camera.queue_free()
	morvan.queue_free()
	la.queue_free()
	var neant := _scene.get_node_or_null("NeantOuvert")
	if neant != null:
		neant.queue_free()


func _le_lac() -> void:
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	print("à tester : %s" % [commandes.executer("/histoire 18")])
	await _attendre(1.0)
	var histoire := root.get_node_or_null("Histoire")
	var maelle: Node3D = null
	for pnj in _scene.find_children("*", "Node3D", true, false):
		if str(pnj.get("id_pnj")) == "pnj_villageoise":
			maelle = pnj
	if histoire == null or maelle == null:
		print("ECHEC : ni l'histoire ni Maëlle (%s, %s)" % [histoire, maelle])
		return
	var lac := Vector3(100.0, maelle.global_position.y, -105.0)
	var vers := (lac - maelle.global_position).normalized()
	_joueur.global_position = maelle.global_position - vers * 4.0 + Vector3.UP * 2.0
	await _attendre(2.0)
	print("Maëlle : %s" % histoire.replique("pnj_villageoise"))
	await _attendre(1.0)
	for fin in histoire.get_children():
		if fin.get("_vide_depuis") != null and float(fin.get("_vide_depuis")) >= 0.0:
			fin.set("_vide_depuis", 0.55 * 300.0)
	await _attendre(0.5)
	var ici := maelle.global_position
	var cote := vers.cross(Vector3.UP).normalized()
	var camera := _camera(ici - vers * 7.5 + cote * 2.0 + Vector3.UP * 2.4, ici + vers * 25.0 + Vector3.UP * 6.0, 55.0)
	_ecrire(await _image(), "18-lac")
	RenderingServer.render_loop_enabled = false
	camera.queue_free()
