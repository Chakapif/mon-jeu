extends SceneTree
## =============================================================================
## photo_repas.gd — Le héros assis qui mange : de près, et à distance de jeu
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_repas.gd -- planche.jpg ecran.jpg pain ragout
## Carte d'essai. Pour chaque portion, une ligne : de face et de trois quarts, de près,
## la main à la bouche, puis la vue du jeu (sa caméra, l'interface). ecran.jpg : la
## vue du jeu en grand, pour juger la réglette. N'écrit que les images demandées.

const Repas := preload("res://scripts/nourriture/repas.gd")
const CARTE := "res://scenes/essai.tscn"
const CASE := Vector2i(400, 400)
const ECRAN := Vector2i(1280, 720)
## [d'où (degrés autour de lui, 0 : de face), distance, hauteur visée]
const VUES := [[20.0, 1.6, 0.6], [70.0, 1.5, 0.6]]
const PLACE := Vector2(40.0, 140.0)

var _joueur: CharacterBody3D
var _donnees: Node
var _oeil := Camera3D.new()
var _lampe := OmniLight3D.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	root.size = ECRAN
	RenderingServer.render_loop_enabled = false  # rien ne se dessine entre deux photos
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_joueur = current_scene.get_node("Player")
	_donnees = root.get_node("Joueur")
	await _attendre(2.0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(PLACE.x, 200.0, PLACE.y), Vector3(PLACE.x, -30.0, PLACE.y), 1))
	_joueur.global_position = touche.get("position", Vector3(PLACE.x, 2.0, PLACE.y)) + Vector3.UP * 0.1
	await _attendre(1.0)
	_oeil.fov = 45.0
	current_scene.add_child(_oeil)
	_lampe.omni_range = 6.0
	_lampe.light_energy = 2.0
	_lampe.light_specular = 0.2
	_oeil.add_child(_lampe)
	var portions := mots.slice(2)
	var planche := Image.create(CASE.x * (VUES.size() + 1), CASE.y * portions.size(), false, Image.FORMAT_RGB8)
	var ecran: Image = null
	for rang in portions.size():
		ecran = await _photographier(portions[rang], planche, rang)
	planche.save_jpg(mots[0], 0.85)
	if ecran != null:
		ecran.save_jpg(mots[1], 0.88)
	print("planche : ", mots[0], " ", planche.get_size(), " ; écran : ", mots[1])
	quit()


func _photographier(cle: String, planche: Image, rang: int) -> Image:
	var repas := root.find_child("Repas", true, false)
	var p: Personnage = _donnees.personnage
	p.definir_pv(p.obtenir_pv_max() / 5)
	p.definir_mana(0)
	_joueur.get_node("Regeneration")._temps_calme = 100.0
	_donnees.inventaire.ajouter(cle, 2)
	_donnees.poser_dans_barre(0, cle)
	root.find_child("BarreObjets", true, false).utiliser(0)
	# Assis, puis la première bouchée : la main monte à la bouche.
	var debut: float = repas._duree("Sit_Floor_Down")
	while repas.etat == Repas.Etat.ASSIS and repas.temps < debut + 0.9:
		await physics_frame
	print("%s : assis depuis %.1f s, force du bras %.2f" % [cle, repas.temps,
		repas._bras.influence if is_instance_valid(repas._bras) else -1.0])
	var toiles := root.find_children("*", "CanvasLayer", true, false)
	for toile in toiles:
		toile.visible = false
	for i in VUES.size():
		await _declencher(VUES[i], planche, Vector2i(i, rang) * CASE)
	for toile in toiles:
		toile.visible = true
	var jeu := await _vue_du_jeu()
	var petite := jeu.duplicate() as Image
	petite.resize(CASE.y * ECRAN.x / ECRAN.y, CASE.y, Image.INTERPOLATE_LANCZOS)
	planche.blit_rect(petite, Rect2i((petite.get_width() - CASE.x) / 2, 0, CASE.x, CASE.y), Vector2i(VUES.size(), rang) * CASE)
	Input.action_press("avancer")
	await _attendre(0.2)
	Input.action_release("avancer")
	await _attendre(1.0)
	return jeu


func _declencher(vue: Array, planche: Image, coin: Vector2i) -> void:
	var corps: Node3D = _joueur.get_node("Knight")
	var devant := corps.global_basis.z.slide(Vector3.UP).normalized().rotated(Vector3.UP, deg_to_rad(vue[0]))
	var vise: Vector3 = _joueur.global_position + Vector3.UP * float(vue[2])
	_oeil.make_current()
	_oeil.look_at_from_position(vise + devant * float(vue[1]) + Vector3.UP * 0.35, vise)
	var image := await _image()
	image.resize(CASE.x * ECRAN.x / ECRAN.y, CASE.y, Image.INTERPOLATE_LANCZOS)
	planche.blit_rect(image, Rect2i((image.get_width() - CASE.x) / 2, 0, CASE.x, CASE.y), coin)


# Par la caméra du jeu, avec l'interface : comme le joueur le voit.
func _vue_du_jeu() -> Image:
	var camera := _joueur.find_children("*", "Camera3D", true, false)
	if not camera.is_empty():
		(camera[0] as Camera3D).make_current()
	return await _image()


func _image() -> Image:
	Engine.time_scale = 0.001  # il garde sa pose le temps de la photo
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	Engine.time_scale = 1.0
	RenderingServer.render_loop_enabled = false
	image.convert(Image.FORMAT_RGB8)
	return image


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
