extends SceneTree
## =============================================================================
## photos.gd — Le vieux roi sur son trône, le héros debout à côté, dans la vraie carte d'essai
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/vieux_roi/photos.gd -- <dossier>
## Trois essais d'allure (aujourd'hui ; agrandi d'un cinquième ; et un trône plus étroit), de face, de
## trois quarts et de côté, à hauteur d'homme, pour choisir : rien n'est changé dans le jeu. À la sortie, la taille du roi et celle du
## héros. Il faut un écran (réel ou virtuel). Code 1 si le roi manque.

const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := OS.get_cmdline_user_args()
	var dossier: String = demandes[0] if not demandes.is_empty() else "/tmp"
	DirAccess.make_dir_recursive_absolute(dossier)  # sans lui, save_jpg n'écrit rien et ne le dit pas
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
	var vers: Vector3 = (trone.get_node("Devant").global_position - roi.global_position).slide(Vector3.UP).normalized()  # du roi vers la porte
	var cote: Vector3 = vers.cross(Vector3.UP)
	# Le héros debout sur l'estrade, à côté du trône, tourné comme lui vers la porte.
	var ici: Vector3 = roi.global_position + cote * 2.1 + vers * 0.3 + Vector3.DOWN * 0.56
	OutilsJoueur.poser(heros, Transform3D(Basis.IDENTITY, ici))
	await _images(40)
	heros.set_physics_process(false)
	heros.global_position = ici
	heros.knight.global_rotation = Vector3(0.0, atan2(vers.x, vers.z), 0.0)
	_dire_les_tailles(roi, heros)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	cam.fov = 45.0
	# À hauteur d'homme, depuis la salle.
	var but: Vector3 = roi.global_position + Vector3.UP * 0.35 + cote * 0.7
	var oeil := roi.global_position.y - 0.56 + 1.65
	for variante: Array in [["aujourd_hui", 1.0, Vector3.ONE], ["roi_plus_grand", 1.2, Vector3.ONE], ["roi_et_trone", 1.2, Vector3(0.78, 1.0, 1.0)]]:
		roi.scale = Vector3.ONE * float(variante[1])
		trone.scale = variante[2]
		for sens: Array in [["face", 0.0], ["trois_quarts", -0.8], ["cote", -2.6]]:
			var d: Vector3 = (vers + cote * float(sens[1])).normalized() * 5.2
			await _photo(cam, "%s/%s_%s.jpg" % [dossier, variante[0], sens[0]], Vector3(but.x + d.x, oeil, but.z + d.z), but)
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
	for quoi: Node in root.find_children("*", "CanvasLayer", true, false) + current_scene.find_children("*", "Label3D", true, false):
		quoi.set("visible", false)  # ni textes ni signes : on regarde le roi
	cam.make_current()
	cam.look_at_from_position(oeil, but)
	root.disable_3d = false
	await _images(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(chemin, 0.9)
	root.disable_3d = true
	print("PHOTO ", chemin)
