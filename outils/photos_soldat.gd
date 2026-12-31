extends SceneTree
## Hors liste.
## La planche du Soldat du futur : son arme à la hanche, au tir, quatre moments de la recharge,
## la lunette de près et la lunette trop loin, puis le fusil de précision. Pour juger le modèle et sa place à l'écran.
## Il faut un écran (réel ou virtuel), pas « --headless » :
##   godot --path . --display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3 --windowed \
##         --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy -s res://outils/photos_soldat.gd -- <dossier existant>

## La plaine dégagée de outils/beaux_sorts/photos.gd.
const LIEU := Vector3(-96, 0, -48)
const CASE := Vector2i(640, 360)
const COLONNES := 3

var _carte: Node3D
var _joueur: CharacterBody3D
var _soldat: Node
var _dossier := ""
var _photos: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	_dossier = OS.get_cmdline_user_args()[0]
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "meteores_boss", "terminal"]:
		Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	root.get_node("Sauvegarde").actif = false
	_carte = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_carte)
	current_scene = _carte
	_joueur = _carte.get_node("Player")
	await _attendre(30)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()  # free() tout de suite fait tomber le jeu (signal 11)
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
	_carte.get_node("BulleEnnemis").set_physics_process(false)
	var ici := _sol(LIEU)
	_joueur.global_position = ici
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	var facons := _carte.get_node("FaconsDeJouer")
	facons.prendre("soldat")
	_soldat = facons.get_node("SoldatDuFutur")
	_soldat._fenetre_active = true
	var rig: Node3D = _joueur.camera_rig
	rig.rotation.y = PI  # vers -Z
	rig.pitch_pivot.rotation.x = deg_to_rad(-3.0)
	rig.aligner_le_heros()
	for loin: float in [9.0, 75.0]:
		var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = "squelette_guerrier"
		_carte.add_child(e)
		e.set_physics_process(false)
		e.global_position = _sol(ici + Vector3(0.6 if loin < 20.0 else -1.5, 0, -loin))
		e.look_at(Vector3(ici.x, e.global_position.y, ici.z))
	await _attendre(12)
	await _photo("1_sortie")
	await _attendre(50)
	await _photo("2_hanche")
	_soldat.presser_la_gachette(true)
	await _attendre(4)
	await _photo("3_tir")
	_soldat.presser_la_gachette(false)
	await _attendre(30)
	_soldat.recharger()
	var fait := 0
	for image: int in [14, 30, 30, 30]:
		await _attendre(image)
		fait += 1
		await _photo("4_recharge_%d" % fait)
	await _attendre(60)
	_soldat.viser(true)
	await _attendre(30)
	await _photo("5_lunette_9m")
	rig.rotation.y = PI + deg_to_rad(1.15)
	rig.pitch_pivot.rotation.x = deg_to_rad(-0.4)
	await _attendre(30)
	await _photo("6_lunette_75m")
	_soldat.viser(false)
	await _attendre(20)
	_soldat.changer_d_arme()
	await _attendre(50)
	await _photo("7_precision_hanche")
	_soldat.viser(true)
	await _attendre(30)
	await _photo("8_precision_lunette_75m")
	_reunir()
	print("PHOTOS FINIES")
	quit()


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(lieu + Vector3.UP * 30, lieu + Vector3.DOWN * 40, 1, [_joueur.get_rid()])
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _photo(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dossier.path_join(nom + ".png"))
	_photos.append(nom)
	print("PHOTO ", nom, " : au viseur %.1f m" % _soldat.au_viseur)


func _reunir() -> void:
	var lignes := ceili(_photos.size() / float(COLONNES))
	var planche := Image.create_empty(CASE.x * COLONNES, CASE.y * lignes, false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var case := Image.load_from_file(_dossier.path_join(_photos[i] + ".png"))
		case.convert(Image.FORMAT_RGB8)
		case.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(case, Rect2i(Vector2i.ZERO, CASE), Vector2i(i % COLONNES, i / COLONNES) * CASE)
	planche.save_jpg(_dossier.path_join("planche.jpg"), 0.88)
