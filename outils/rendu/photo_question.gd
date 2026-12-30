extends SceneTree
## La question du rendu, à l'accueil, pour le juge :
##   godot --path . --resolution 1280x720 -s res://outils/rendu/photo_question.gd -- <image.jpg> [options]
## « options » : la page Échap > Options de la carte d'essai, avec la rangée « Rendu de nos cartes ».

const Relance := preload("res://scripts/relance_rendu.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	Relance.chemin_choix = "user://photo_question.cfg"
	if mots.size() > 1 and mots[1] == "options":
		await _options(mots[0])
		return
	change_scene_to_file("res://scenes/accueil.tscn")
	for i in 30:
		await process_frame
	var demander := func() -> void: print("réponse : ", await Relance.demander(root))
	demander.call()
	await _prendre(mots[0])


func _options(chemin: String) -> void:
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	for i in 90:
		await process_frame
	var menu := root.find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool: return n.has_method("montrer_les_options"))
	if menu.is_empty():
		print("pas de menu de pause")
		quit(1)
		return
	menu[0].ouvrir()
	menu[0].montrer_les_options(true)
	await _prendre(chemin)


func _prendre(chemin: String) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var e := root.get_texture().get_image().save_jpg(chemin, 0.92)
	print("PHOTO ", chemin, " ", "ok" if e == OK else "erreur %d" % e)
	quit(0 if e == OK else 1)
