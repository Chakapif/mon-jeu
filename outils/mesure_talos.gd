extends SceneTree
## =============================================================================
## mesure_talos.gd — Ce que Talos coûte à dessiner, dans le labyrinthe et ailleurs
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/mesure_talos.gd
## Pas en --headless : il faut un vrai rendu. Appels de dessin et triangles, sans et avec
## Talos, dans la même partie, du parvis puis du milieu du labyrinthe ; puis sur la carte
## d'essai, où il ne doit rien y avoir de lui.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const IMAGES := 40

var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	await _images(30)
	_heros = current_scene.get_node("Player")
	var carte := await _mesurer()
	print("MESURE carte d'essai, hors du labyrinthe : %d appels, %d triangles" % [carte.x, carte.y])
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde labyrinthe")
	while not passage.ailleurs() or passage._en_route:
		await process_frame
	await _images(60)
	var monde: Node3D = passage.monde
	var talos: Node3D = monde.combat
	for vue: Array in [["du parvis", Vector2(0.0, -70.0), PI], ["du milieu", Vector2(0.0, 22.0), PI]]:
		_heros.global_position = monde.to_global(Vector3(vue[1].x, monde.hauteur(vue[1].x, vue[1].y) + 0.1, vue[1].y))
		_heros.cap = vue[2]
		_heros.camera_rig.rotation.y = vue[2] + PI
		_heros.process_mode = Node.PROCESS_MODE_DISABLED
		if talos != null:
			talos.process_mode = Node.PROCESS_MODE_DISABLED  # il reste au repos, au même endroit
		await _images(30)
		var avec := await _mesurer()
		if talos != null:
			talos.visible = false
		var sans := await _mesurer()
		if talos != null:
			talos.visible = true
		print("MESURE labyrinthe %s : sans Talos %d appels, %d triangles ; avec %d appels, %d triangles" % [vue[0], sans.x, sans.y, avec.x, avec.y])
	quit(0)


func _images(combien: int) -> void:
	for i in combien:
		await process_frame


# La valeur du milieu sur IMAGES images.
func _mesurer() -> Vector2i:
	await _images(5)
	var appels := []
	var triangles := []
	for i in IMAGES:
		await process_frame
		appels.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		triangles.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	appels.sort()
	triangles.sort()
	return Vector2i(appels[IMAGES / 2], triangles[IMAGES / 2])
