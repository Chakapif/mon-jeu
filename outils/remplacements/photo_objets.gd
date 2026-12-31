extends SceneTree
## =============================================================================
## photo_objets.gd — Un objet posé par terre sur la carte d'essai, avec son ancien modèle puis le nouveau
## =============================================================================
##   godot --path . --resolution 960x540 -s res://outils/remplacements/photo_objets.gd -- <dossier> <objet> <ancien> <nouveau>
## Ouvre la carte d'essai une fois, pose l'objet par terre devant le héros avec l'ancien modèle (« avant »),
## puis à la même place et à la même heure avec le nouveau (« apres ») : <objet>_avant.jpg, <objet>_apres.jpg,
## et les comptes (appels de dessin, triangles, ombres comprises) dans <dossier>/<objet>_mesure.json.

const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const ObjetAuSol := preload("res://scripts/objet_au_sol.gd")
const CARTE := "res://scenes/essai.tscn"

var _resultat := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	var dossier: String = a[0]
	var id: String = a[1]
	DirAccess.make_dir_recursive_absolute(dossier)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == CARTE and current_scene.is_node_ready():
			break
	for i in 120:
		await process_frame
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var joueur := get_first_node_in_group("joueur") as Node3D
	var ici := joueur.global_position + Vector3(0, 0, -2.0)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	cam.look_at_from_position(ici + Vector3(0.75, 0.5, 0.75), ici + Vector3(0, 0.08, 0))
	cam.make_current()
	var pose: Dictionary = ObjetsRealistes.fiche()["au_sol"][id]
	for temps: String in ["avant", "apres"]:
		pose["modele"] = a[2] if temps == "avant" else a[3]
		var objet := ObjetAuSol.new({"cle": id, "quantite": 1, "position": ici},
			{"nom": id, "icone": Catalogue.obtenir_objet(id)["icone"], "couleur": "#ffffff"})
		current_scene.add_child(objet)
		objet.global_position = ici
		for i in 30:
			await process_frame
		var m := await _mesurer(20)
		_resultat[temps] = m
		print("MESURE %s %s %s" % [temps, pose["modele"].get_file(), JSON.stringify(m)])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(dossier.path_join("%s_%s.jpg" % [id, temps]), 0.9)
		objet.queue_free()
		await process_frame
	var f := FileAccess.open(dossier.path_join(id + "_mesure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_resultat, "\t"))
	f.close()
	print("MESURE finie")
	quit()


func _mesurer(n: int) -> Dictionary:
	var somme := {}
	var cles := {
		"appels": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles": [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
		"appels_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME],
		"triangles_ombres": [Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME],
	}
	for i in n:
		await process_frame
		for k: String in cles:
			somme[k] = somme.get(k, 0.0) + root.get_render_info(cles[k][0], cles[k][1])
	var m := {}
	for k: String in somme:
		m[k] = roundi(somme[k] / n)
	return m
