extends SceneTree
## =============================================================================
## photo_loup_nourri.gd — Le loup sauvé, avant et pendant qu'on le nourrit
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_loup_nourri.gd -- planche.jpg
## Carte d'essai, par la caméra du jeu : l'invite au-dessus du loup, puis le message du
## repas, enfin le loup et le héros de près. N'écrit que l'image demandée.

const CARTE := "res://scenes/essai.tscn"
const CASE := Vector2i(640, 360)
const PLACE := Vector2(40.0, 140.0)

var _joueur: CharacterBody3D
var _oeil := Camera3D.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie: String = OS.get_cmdline_user_args()[0]
	root.size = CASE * 2
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_joueur = current_scene.get_node("Player")
	await _attendre(2.0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(PLACE.x, 200.0, PLACE.y), Vector3(PLACE.x, -30.0, PLACE.y), 1))
	_joueur.global_position = touche.get("position", Vector3(PLACE.x, 2.0, PLACE.y)) + Vector3.UP * 0.1
	var carte := get_first_node_in_group("loup_de_la_carte")
	for i in 1200:
		if carte == null or carte.loup != null:
			break
		await physics_frame
	carte._commande(PackedStringArray())
	root.get_node("Joueur").inventaire.ajouter("pain", 2)
	await _attendre(2.0)
	var loup: Node3D = carte.loup
	loup.vie = 0.4
	var planche := Image.create(CASE.x * 3, CASE.y, false, Image.FORMAT_RGB8)
	_coller(await _image(), planche, 0)
	loup.clic_droit()
	await _attendre(0.3)
	_coller(await _image(), planche, 1)
	current_scene.add_child(_oeil)
	_oeil.fov = 45.0
	_oeil.make_current()
	var milieu := (loup.global_position + _joueur.global_position) / 2.0 + Vector3.UP * 0.6
	var cote := (loup.global_position - _joueur.global_position).cross(Vector3.UP).normalized()
	_oeil.look_at_from_position(milieu + cote * 3.2 + Vector3.UP * 1.0, milieu)
	_coller(await _image(), planche, 2)
	planche.save_jpg(sortie, 0.85)
	print("planche : ", sortie, " ", planche.get_size())
	quit()


func _coller(image: Image, planche: Image, rang: int) -> void:
	image.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
	planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), Vector2i(rang * CASE.x, 0))


func _image() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
