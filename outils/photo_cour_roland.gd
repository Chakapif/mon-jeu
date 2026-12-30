extends SceneTree
## =============================================================================
## photo_cour_roland.gd — Roland et ses deux mannequins, dans la cour du château
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_cour_roland.gd -- dossier
## Sur la carte d'essai, deux secondes après l'arrivée du héros : on voit si les mannequins
## ont les pieds au sol. Deux vues : à hauteur d'homme, puis d'un peu plus haut.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const ROLAND := Vector3(88, 0, 6)
## [d'où, vers où] pour chaque vue.
const VUES := {"cour_roland_pres": [Vector3(87.4, 0.9, 1.4), Vector3(88.2, 0.5, 7.6)],
	"cour_roland_haut": [Vector3(84.0, 4.5, -1.0), Vector3(88.2, 0.3, 7.4)]}

var _dossier := "photos"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _attendre(1.0)
	var heros: CharacterBody3D = current_scene.get_node("Player")
	heros.global_position = ROLAND + Vector3(3.0, 0.1, -4.0)
	heros.velocity = Vector3.ZERO
	await _attendre(2.0)
	for cote: String in ["MannequinGauche", "MannequinDroit"]:
		print("%s : %s" % [cote, current_scene.get_node("Essais/MaitreDArmes/" + cote).global_position])
	var camera := Camera3D.new()
	camera.fov = 60.0
	current_scene.add_child(camera)
	for nom: String in VUES:
		camera.look_at_from_position(VUES[nom][0], VUES[nom][1])
		camera.make_current()
		await _prendre(nom)
	quit()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
