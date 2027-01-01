extends SceneTree
## =============================================================================
## photos.gd — Le vieux roi sur son trône, le héros debout à côté, dans la vraie carte d'essai
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/vieux_roi/photos.gd -- <dossier>
## Deux images : roi_face.jpg et roi_trois_quarts.jpg. À la sortie, la taille du roi et celle du
## héros. Il faut un écran (réel ou virtuel). Code 1 si le roi manque.

const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := OS.get_cmdline_user_args()
	var dossier: String = demandes[0] if not demandes.is_empty() else "/tmp"
	root.get_node("Sauvegarde").actif = false
	root.disable_3d = true  # rien n'est dessiné avant la photo : sans carte graphique, une image coûte des secondes
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _images(40)
	var roi := get_first_node_in_group(&"osric") as Node3D
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	if roi == null or heros == null:
		print("[ECHEC] pas de roi ou pas de héros")
		quit(1)
		return
	heros.get_node("CombatJoueur").intouchable = true
	for calque: CanvasLayer in current_scene.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var trone := current_scene.find_children("Trone", "StaticBody3D", true, false).filter(
		func(n: Node) -> bool: return n.get_node_or_null("Devant") != null)[0] as Node3D
	var devant: Vector3 = trone.get_node("Devant").global_position - Vector3.UP * 0.7
	var vers := (devant - roi.global_position).slide(Vector3.UP).normalized()  # du roi vers la porte
	var cote := vers.cross(Vector3.UP)
	# Le héros, debout au pied de l'estrade, un pas à côté, tourné comme lui vers la porte.
	OutilsJoueur.poser(heros, Transform3D(Basis.looking_at(-vers), devant + cote * 1.5))
	await _images(40)
	heros.knight.global_rotation = Vector3(0.0, atan2(vers.x, vers.z), 0.0)
	_dire_les_tailles(roi, heros)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	cam.fov = 50.0
	var but := roi.global_position + Vector3.UP * 0.25 + cote * 0.5
	await _photo(cam, dossier + "/roi_face.jpg", but + vers * 5.5 + Vector3.UP * 0.5, but)
	await _photo(cam, dossier + "/roi_trois_quarts.jpg", but + (vers - cote * 0.9).normalized() * 5.0 + Vector3.UP * 0.6, but)
	quit(0)


func _dire_les_tailles(roi: Node3D, heros: Node3D) -> void:
	for sujet: Array in [["le roi", roi], ["le héros", heros]]:
		for s: Skeleton3D in sujet[1].find_children("*", "Skeleton3D", true, false):
			for nom: String in ["head", "epee", "hand.r", "hand.l", "spine", "chest", "hips"]:
				var os := s.find_bone(nom)
				if os >= 0:
					print("OS %s, %s : %s à %s" % [sujet[0], s.get_parent().name, nom, (s.global_transform * s.get_bone_global_pose(os)).origin.snappedf(0.01)])
	print("SOL du héros : %s ; assise du roi : %s" % [heros.global_position.snappedf(0.01), roi.global_position.snappedf(0.01)])


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _photo(cam: Camera3D, chemin: String, oeil: Vector3, but: Vector3) -> void:
	cam.make_current()
	cam.look_at_from_position(oeil, but)
	root.disable_3d = false
	await _images(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(chemin, 0.9)
	root.disable_3d = true
	print("PHOTO ", chemin)
