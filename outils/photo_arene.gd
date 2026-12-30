extends SceneTree
## =============================================================================
## photo_arene.gd — Une image d'un sujet de l'arène du montreur, sur la carte d'essai
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_arene.gd -- <sujet> <vue> <image.jpg> [<sujet> <vue> <image.jpg>…]
## <sujet> : un « id » de comparer.json ou de montrer.json (« jeu-cethiel ») ; <vue> : heros,
## entier, pres ou cote (exposition.gd). Plusieurs images dans le même lancement : la carte ne
## s'ouvre qu'une fois. Il faut un écran, même virtuel. La galerie locale n'est pas demandée :
## seuls ce qui est dans le jeu et l'avant/après sont là.

const Liaison := preload("res://scripts/galerie/liaison.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or args.size() % 3 != 0:
		printerr("photo_arene.gd -- <sujet> <vue> <image.jpg> [<sujet> <vue> <image.jpg>…]")
		quit(2)
		return
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	Liaison.port = 1  # personne n'y écoute : la galerie est éteinte
	Liaison.en_attente = "user://photo_arene_en_attente.json"
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 120:
		await process_frame
	var arene: Node3D = current_scene.get_node_or_null("Galerie")
	if arene == null:
		printerr("pas d'arène sur la carte d'essai")
		quit(1)
		return
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	arene.aller_ou_revenir()
	for i in 30:
		await process_frame
	var expo: Node3D = arene.exposition
	await expo.relire()
	var ratees := 0
	for i in range(0, args.size() - 2, 3):
		if not await _photographier(expo, args[i], args[i + 1], args[i + 2]):
			ratees += 1
	quit(1 if ratees > 0 else 0)


func _photographier(expo: Node3D, sujet: String, vue: String, chemin: String) -> bool:
	if not expo.montrer_sujet(sujet):
		printerr("sujet inconnu : %s" % sujet)
		return false
	var fin := Time.get_ticks_msec() + 120000
	while not (expo.rang >= 0 and expo.sujets[expo.rang]["id"] == sujet and expo.examine >= 0) and Time.get_ticks_msec() < fin:
		await process_frame
	expo.voir(vue)
	for i in 90:
		await process_frame
	var image := root.get_texture().get_image()
	var sortie := chemin if chemin.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(chemin)
	print("photo : %s, %s, %dx%d -> %s" % [sujet, vue, image.get_width(), image.get_height(), sortie])
	return image.save_jpg(sortie, 0.9) == OK
