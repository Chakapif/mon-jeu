extends SceneTree
## =============================================================================
## photo_plongeon_choc.gd — Le genou à terre au choc du plongeon (carte d'essai)
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_plongeon_choc.gd -- planche.jpg
## Sur la plate-forme de test_plongeon.gd : vol plané à 16 m, plongeon (ce que fait la
## touche 1), puis trois vues juste après le choc, l'une sous l'autre, réduites de moitié :
## la caméra du jeu, de côté au ras du sol, de face. Écrit aussi, pour chaque vue, la
## hauteur du point le plus bas du corps visible au-dessus du sol. N'écrit que l'image.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const ARENE := Vector3(-180.0, 60.0, -180.0)

var _joueur: CharacterBody3D
var _choc := false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "plongeon_choc.jpg"
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	await _attendre(2.0)
	var plongeon: Node3D = get_first_node_in_group("plongeon")
	var vol: Node3D = _joueur.get_node("VolPlane")
	plongeon.choc.connect(func(_p: Vector3, _n: Vector3, _f: float, _t: Array) -> void: _choc = true)
	_joueur.global_position = ARENE + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	await _attendre(1.0)
	vol.decoller({"hauteur_saut": 8.0}, false, "photo")
	for i in 240:
		await physics_frame
		if vol.etat == vol.Etat.PLANE:
			break
	_joueur.global_position = ARENE + Vector3.UP * 16.0
	vol._derniere_position = _joueur.global_position
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-55.0)
	await physics_frame
	plongeon.plonger()
	for i in 300:
		if _choc:
			break
		await physics_frame
	if not _choc:
		push_error("pas de choc")
		quit(1)
		return
	await _attendre(0.25)  # le genou est posé
	print("clip : ", _joueur.animation_player.current_animation, " à ", _joueur.animation_player.current_animation_position)
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	var vues := []
	vues.append(await _photo("caméra du jeu"))
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	var heros := _joueur.global_position
	var cote := _joueur.knight.global_basis.x.normalized()
	camera.global_position = heros + cote * 3.2 + Vector3.UP * 0.5
	camera.look_at(heros + Vector3.UP * 0.6)
	camera.make_current()
	vues.append(await _photo("de côté, au ras du sol"))
	var devant := -_joueur.knight.global_basis.z.normalized()
	camera.global_position = heros + devant * 3.2 + Vector3.UP * 1.0
	camera.look_at(heros + Vector3.UP * 0.6)
	vues.append(await _photo("de face"))
	var planche := Image.create(TAILLE.x / 2, TAILLE.y / 2 * vues.size(), false, Image.FORMAT_RGB8)
	for i in vues.size():
		var image: Image = vues[i]
		image.resize(TAILLE.x / 2, TAILLE.y / 2, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(image, Rect2i(Vector2i.ZERO, TAILLE / 2), Vector2i(0, TAILLE.y / 2 * i))
	planche.save_jpg(sortie, 0.88)
	print("planche : ", sortie)
	quit()


# Le point le plus bas des squelettes sous le chevalier, au-dessus du sol sous le héros.
func _au_dessus_du_sol() -> String:
	var requete := PhysicsRayQueryParameters3D.create(_joueur.global_position + Vector3.UP * 2.0,
		_joueur.global_position + Vector3.DOWN * 3.0, 1, [_joueur.get_rid()])
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(requete)
	if touche.is_empty():
		return "pas de sol"
	var mots := []
	for squelette: Skeleton3D in _joueur.knight.find_children("*", "Skeleton3D", true, false):
		var bas := INF
		for os in squelette.get_bone_count():
			bas = minf(bas, (squelette.global_transform * squelette.get_bone_global_pose(os)).origin.y)
		mots.append("%s %+.2f m" % [squelette.get_parent().name, bas - touche["position"].y])
	return ", ".join(mots)


func _photo(quoi: String) -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	print("vue : ", quoi, " ; le plus bas au-dessus du sol : ", _au_dessus_du_sol())
	return image


func _attendre(secondes: float) -> void:
	var fin := Time.get_ticks_msec() + int(secondes * 1000.0)
	while Time.get_ticks_msec() < fin:
		await process_frame
