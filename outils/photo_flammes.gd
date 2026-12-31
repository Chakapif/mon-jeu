extends SceneTree
## =============================================================================
## photo_flammes.gd — Les flammes au sol des dragons, avant et après « flammes_legeres »
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_flammes.gd -- planche.jpg
## Une flaque de feu (le piqué), sur la carte d'essai, vue de près puis de loin : à gauche
## les flammes d'origine, à droite les légères, même place, même heure. Une seule image.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(960, 540)
const VUES := [[7.0, 3.0], [26.0, 9.0]]  # [recul, hauteur] en mètres
const DESSINEES := 8

var _sortie := "planche.jpg"
var _scene: Node
var _attaques: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_sortie = mots[0]
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("duel_dragons", false)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	await _images(60)
	for e in get_nodes_in_group("ennemis"):
		if not e.is_in_group("boss"):
			e.queue_free()
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	joueur.set_physics_process(false)
	_attaques = get_first_node_in_group("dragon_attaques")
	var boss: Node3D = get_first_node_in_group("boss")
	if boss != null:
		boss.set_physics_process(false)
		boss.set_process(false)
	# L'heure des flammes avance dans le _physics_process de dragon_attaques.gd : arrêtée, aucune
	# flamme ne naît (deux planches vides). On le laisse tourner, sans attaque (« suspendu »).
	_attaques.suspendu = true
	_attaques.set_physics_process(true)
	_attaques.process_mode = Node.PROCESS_MODE_ALWAYS
	var centre := Vector3.INF
	for k in 48:
		var p: Vector3 = _attaques._sol(joueur.global_position + Vector3.UP * 30.0 + Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4.0) * (20.0 + 15.0 * (k / 8)))
		if _attaques._peut_bruler(p) and not _attaques._sur_la_montee(p, 6.0, false):
			centre = p
			break
	if centre == Vector3.INF:
		push_error("photo_flammes : aucune place où brûler")
		quit(1)
		return
	var camera := Camera3D.new()
	_scene.add_child(camera)
	camera.current = true
	var images := {}
	for legeres: bool in [false, true]:
		Catalogue.forcer_systeme("flammes_legeres", legeres)
		for f in _attaques.flaques:
			f.retirer()
		_attaques.zone_centre = centre
		_attaques._allumer_la_flaque()
		await _images(90)  # le feu a pris
		for v in VUES.size():
			var vue: Array = VUES[v]
			camera.look_at_from_position(centre + Vector3(0.0, vue[1], vue[0]), centre + Vector3.UP * 1.2)
			await _images(DESSINEES)
			await RenderingServer.frame_post_draw
			images[[legeres, v]] = root.get_texture().get_image()
		var vues := 0
		for f in _attaques.flaques:
			vues += f.find_children("*", "GeometryInstance3D", true, false).filter(func(g: Node) -> bool: return g.is_visible_in_tree()).size()
		print("photo_flammes : flammes %s photographiées en %s, %d objets de feu visibles" % ["légères" if legeres else "d'origine", centre.snappedf(0.1), vues])
	var planche := Image.create(TAILLE.x * 2, TAILLE.y * VUES.size(), false, Image.FORMAT_RGB8)
	for cle: Array in images:
		var image: Image = images[cle]
		image.convert(Image.FORMAT_RGB8)
		planche.blit_rect(image, Rect2i(Vector2i.ZERO, TAILLE), Vector2i(TAILLE.x * int(cle[0]), TAILLE.y * int(cle[1])))
	var erreur := planche.save_jpg(_sortie, 0.9)
	print("photo_flammes : %s %s (gauche : d'origine ; droite : légères ; haut : de près, bas : de loin)" % [_sortie, "ok" if erreur == OK else "erreur %d" % erreur])
	quit(0 if erreur == OK else 1)


func _images(n: int) -> void:
	for i in n:
		await process_frame
