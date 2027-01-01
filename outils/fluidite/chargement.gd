extends SceneTree
## chargement.gd -- <dossier> : ouvre la carte d'essai comme un premier lancement et photographie l'écran de chargement toutes les huit secondes.
## Dit quand le jeu est rendu au joueur, et si tout y est : caméra, écran noir parti, héros qui avance.
func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var dossier := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var debut := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn" or not current_scene.is_node_ready():
		await process_frame
	await process_frame
	print("CHARGE carte posée en %.1f s" % ((Time.get_ticks_msec() - debut) / 1000.0))
	var n := 0
	var prochaine := 0
	var etapes := {}  # étape -> [images, somme ms, pire ms] : le temps entre deux images, donc où la fenêtre ne répond pas
	var avant := Time.get_ticks_usec()
	var mots := ""
	while true:
		var ecrans := get_nodes_in_group("prechauffage").filter(func(e: Node) -> bool: return e is CanvasLayer)
		if ecrans.is_empty():
			break
		var texte: Label = ecrans[0].get_node_or_null("Texte")
		var ici := texte.text.get_slice("\n", 0).rstrip("0123456789 ") if texte != null else ""
		var ms := (Time.get_ticks_usec() - avant) / 1000.0
		avant = Time.get_ticks_usec()
		var e: Array = etapes.get_or_add(mots, [0, 0.0, 0.0])
		e[0] += 1
		e[1] += ms
		e[2] = maxf(e[2], ms)
		if ici != mots or Time.get_ticks_msec() > prochaine:
			if ici != mots:
				print("CHARGE %.1f s : « %s »" % [(Time.get_ticks_msec() - debut) / 1000.0, texte.text.replace("\n", " / ") if texte != null else ""])
			mots = ici
			prochaine = Time.get_ticks_msec() + 8000
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/chargement-%02d.jpg" % [dossier, n], 0.8)
			n += 1
			avant = Time.get_ticks_usec()
		await process_frame
	var tout := [0, 0.0, 0.0]
	for e: String in etapes:
		print("CHARGE   étape « %s » : %d images, %.1f s, une toutes les %.0f ms, la pire %.0f ms" % [e, etapes[e][0], etapes[e][1] / 1000.0, etapes[e][1] / etapes[e][0], etapes[e][2]])
		tout = [tout[0] + etapes[e][0], tout[1] + etapes[e][1], maxf(tout[2], etapes[e][2])]
	print("CHARGE écran de chargement entier : %d images, %.1f s, une toutes les %.0f ms, la pire %.0f ms" % [tout[0], tout[1] / 1000.0, tout[1] / maxi(tout[0], 1), tout[2]])
	await process_frame
	var heros := current_scene.get_node("Player") as CharacterBody3D
	var cam := root.get_camera_3d()
	var depart := heros.global_position
	var rendu := (Time.get_ticks_msec() - debut) / 1000.0
	Input.action_press("avancer")
	for i in 30:
		await physics_frame
	Input.action_release("avancer")
	print("CHARGE jeu rendu en %.1f s ; caméra du héros : %s ; reste de la préparation : %s ; le héros avance de %.1f m" % [rendu,
		cam != null and heros.is_ancestor_of(cam), current_scene.has_node("PrechauffageMatieres"), heros.global_position.distance_to(depart)])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(dossier + "/jeu.jpg", 0.8)
	quit()
