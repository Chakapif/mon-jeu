extends SceneTree
## =============================================================================
## photo_dans_la_carte.gd — Images d'un coin d'une carte, vues depuis un de ses nœuds
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_dans_la_carte.gd -- \
##     <carte> <dossier> <nœud> <vue>…
## <carte> : un nom de cartes.gd (essai, jeu…). <nœud> : chemin depuis la carte, par exemple
## Chateau/Donjon. Une vue : nom:x,y,z:vers_x,vers_y,vers_z[:angle], dans le repère du nœud.
## Sans interface, ennemis arrêtés. Il faut un écran (le PC, ou l'écran virtuel du serveur) ;
## rien n'est mesuré.

const Cartes := preload("res://scripts/cartes.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var recus := OS.get_cmdline_user_args()
	var fiche: Dictionary = Cartes.CARTES[recus[0]]
	Catalogue.choisir_reglages(fiche["reglages"])
	for nom in ["vagues", "terminal"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(fiche["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == fiche["scene"] and i > 10:
			break
	for i in 90:
		await physics_frame
	DirAccess.make_dir_recursive_absolute(recus[1])
	var repere := current_scene.get_node(recus[2]) as Node3D
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.make_current()
	for vue: String in recus.slice(3):
		var bouts := vue.split(":")
		var de := bouts[1].split_floats(",")
		var vers := bouts[2].split_floats(",")
		camera.fov = float(bouts[3]) if bouts.size() > 3 else 70.0
		camera.look_at_from_position(repere.to_global(Vector3(de[0], de[1], de[2])), repere.to_global(Vector3(vers[0], vers[1], vers[2])))
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(recus[1].path_join(bouts[0] + ".jpg"), 0.9)
		print("PHOTO ", bouts[0])
	quit()
