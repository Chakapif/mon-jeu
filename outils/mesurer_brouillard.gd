extends SceneTree
## =============================================================================
## mesurer_brouillard.gd — temps d'image sans puis avec le brouillard
## =============================================================================
## À lancer sur la VRAIE carte graphique (Godot Windows), jeu fermé, depuis une
## copie de la branche déjà importée (--headless --import) :
##   Godot_v4.8-stable_win64_console.exe --path . --rendering-method gl_compatibility
##       --rendering-driver opengl3 --resolution 1280x720
##       --script res://outils/mesurer_brouillard.gd
## Une fenêtre s'ouvre environ une minute puis se ferme. Résultats affichés et
## écrits, avec des captures, dans user://mesure_brouillard/.
##
## Les deux réglages sont alternés plusieurs fois dans le même lancement, pour
## que la chauffe ou une autre tâche de la machine pèsent autant sur l'un que
## sur l'autre. On compare les temps d'image MÉDIANS.

const LIEUX := {"depart": Vector2(0, 0), "foret": Vector2(-36, 32), "chateau": Vector2(47, -9)}
const DIRECTIONS := [0.0, 90.0, 180.0, 270.0]
const TOURS := 4
const CHAUFFE := 20
const IMAGES := 90
const DOSSIER := "user://mesure_brouillard"


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_mesurer()


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _mesurer() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var joueur: Node3D = main.get_node("Player")
	joueur.set_physics_process(false)
	# Ennemis figés : ils ne doivent pas changer d'une mesure à l'autre.
	for nom in ["Ennemis", "BulleEnnemis"]:
		var noeud := main.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	var pivot: Node3D = joueur.get_node("CameraPivot")
	var env: Environment = main.get_node("WorldEnvironment").environment
	await _images(300)  # compilation des shaders
	env.fog_enabled = true
	await _images(60)

	var lignes := ["carte : " + RenderingServer.get_video_adapter_name(),
		"lieu;sans (ms);avec (ms);écart"]
	for lieu in LIEUX:
		var p: Vector2 = LIEUX[lieu]
		await physics_frame
		joueur.global_position = Vector3(p.x, _sol(main, p), p.y)
		var temps := {false: [], true: []}
		for tour in TOURS:
			for brouillard in [false, true] if tour % 2 == 0 else [true, false]:
				env.fog_enabled = brouillard
				for angle in DIRECTIONS:
					pivot.rotation.y = deg_to_rad(angle)
					await _images(CHAUFFE)
					var avant := Time.get_ticks_usec()
					for i in IMAGES:
						await process_frame
						var maintenant := Time.get_ticks_usec()
						temps[brouillard].append((maintenant - avant) / 1000.0)
						avant = maintenant
		var sans := _mediane(temps[false])
		var avec := _mediane(temps[true])
		lignes.append("%s;%.2f;%.2f;%+.1f %%" % [lieu, sans, avec, (avec / sans - 1.0) * 100.0])
		for brouillard in [false, true]:
			env.fog_enabled = brouillard
			pivot.rotation.y = deg_to_rad(270.0)
			await _images(CHAUFFE)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(
				"%s/%s_%s.png" % [DOSSIER, lieu, "avec" if brouillard else "sans"])

	var texte := "\n".join(lignes)
	print(texte)
	print("résultats dans ", ProjectSettings.globalize_path(DOSSIER))
	FileAccess.open(DOSSIER + "/resultats.txt", FileAccess.WRITE).store_string(texte)
	quit()


## Hauteur du terrain (les troncs et les murs sont ignorés).
func _sol(main: Node, p: Vector2) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.y), Vector3(p.x, -50, p.y), 1)
	var exclus: Array[RID] = []
	for i in 30:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if touche.collider == main.get_node("Terrain/Sol"):
			return touche.position.y
		exclus.append(touche.rid)
	return 0.0


func _mediane(valeurs: Array) -> float:
	valeurs.sort()
	return valeurs[valeurs.size() / 2]
