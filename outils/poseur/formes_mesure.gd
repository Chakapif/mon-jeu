extends SceneTree
## =============================================================================
## formes_mesure.gd — Le départ au sud et le grand chemin : photos et images par seconde
## =============================================================================
##   godot --fixed-fps 0 --path . -s res://outils/poseur/formes_mesure.gd -- dossier
## Mêmes cadrages avant et après un changement du décor (les formes de nature.gd) :
##   1-depart   du départ (-20 ; 184), vers le nord, à hauteur d'homme ;
##   2-chemin   plus haut sur le grand chemin, vers le nord ;
##   3-lisiere  de près, une lisière d'arbres et de rochers au bord du chemin.
## Pour chaque vue : une image, puis le temps moyen d'une image sur 300 (sans limite d'images),
## écrit en une ligne « MESURE <vue> : <ms> ms, <ips> images par seconde ». Ennemis retirés.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const IMAGES := 300
## [nom, x, z, cap en degrés (0 : vers -z, le nord), hauteur de l'œil, inclinaison]
const VUES := [
	["1-depart", -20.0, 184.0, 0.0, 1.7, -4.0],
	["2-chemin", -8.0, 120.0, 10.0, 1.7, -4.0],
	["3-lisiere", -20.0, 170.0, 70.0, 1.7, -8.0],
]

var _dossier := "photos"
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var scene := current_scene
	for i in 180:
		await physics_frame
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	var joueur: Node3D = scene.get_node("Player")
	joueur.get_node("CombatJoueur").intouchable = true
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var nature := scene.get_node_or_null("Essais/Nature")
	_camera = Camera3D.new()
	_camera.fov = 70.0
	scene.add_child(_camera)
	_camera.current = true
	for vue: Array in VUES:
		var x: float = vue[1]
		var z: float = vue[2]
		var sol: float = nature.hauteur_du_sol(x, z) if nature != null and nature.has_method("hauteur_du_sol") else 0.0
		joueur.global_position = Vector3(x, sol + 0.3, z)
		_camera.global_position = Vector3(x, sol + float(vue[4]), z)
		_camera.rotation_degrees = Vector3(float(vue[5]), -float(vue[3]), 0.0)
		for i in 90:
			await process_frame
		await RenderingServer.frame_post_draw
		var chemin := _dossier.path_join(str(vue[0]) + ".jpg")
		root.get_texture().get_image().save_jpg(chemin, 0.9)
		var debut := Time.get_ticks_usec()
		for i in IMAGES:
			await process_frame
		var ms := (Time.get_ticks_usec() - debut) / 1000.0 / IMAGES
		print("MESURE %s : %.2f ms, %.1f images par seconde (%s)" % [vue[0], ms, 1000.0 / ms, chemin])
	quit()
