extends SceneTree
## =============================================================================
## photographier_carte.gd — Images d'une carte faite d'un monde, comme en jouant
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/mondes/photographier_carte.gd -- \
##     <monde> <dossier> <vue>…
## Une vue : nom:x,h,z:vers_x,vers_y,vers_z ; h est la hauteur au-dessus du sol (ou de l'eau),
## vers_y une hauteur depuis zéro. La vue « jeu » est celle du héros au départ, interface comprise.
## Il faut un écran (le PC, ou l'écran virtuel du serveur). Rien n'est mesuré : pas de vraie
## carte graphique sur le serveur.

const Monde := preload("res://scripts/monde/monde.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var recus := OS.get_cmdline_user_args()
	var monde: String = recus[0]
	var dossier: String = recus[1]
	DirAccess.make_dir_recursive_absolute(dossier)
	Catalogue.choisir_reglages("essai+mondes/" + monde)
	for nom in ["vagues", "terminal", "tout_perdu_a_la_mort", "quete_refaite_a_la_mort"]:
		Catalogue.forcer_systeme(nom, false)
	var scene := "res://scenes/mondes/%s.tscn" % monde
	change_scene_to_file(scene)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	for i in 60:
		await physics_frame
	var joueur := get_first_node_in_group("joueur") as Node3D
	joueur.get_node("CombatJoueur").intouchable = true
	var camera := Camera3D.new()
	camera.fov = 70.0
	current_scene.add_child(camera)
	var niveau_eau := float(Monde.reglages(monde)["terrain"].get("niveau_eau", -INF))
	for vue: String in recus.slice(2):
		if vue == "jeu":
			for i in 10:
				await process_frame
			await _photo(dossier, "jeu")
			continue
		var bouts := vue.split(":")
		var de := bouts[1].split_floats(",")
		var vers := bouts[2].split_floats(",")
		for c in root.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		camera.make_current()
		camera.global_position = Vector3(de[0], maxf(Monde.hauteur(monde, de[0], de[2]), niveau_eau) + de[1], de[2])
		camera.look_at(Vector3(vers[0], vers[1], vers[2]))
		for i in 8:
			await process_frame
		await _photo(dossier, bouts[0])
	quit()


func _photo(dossier: String, nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(dossier.path_join(nom + ".jpg"), 0.9)
	print("PHOTO ", nom)
