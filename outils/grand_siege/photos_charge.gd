extends SceneTree
## =============================================================================
## photos_charge.gd — La dernière charge, moment par moment, comme le joueur la voit
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/grand_siege/photos_charge.gd -- <dossier>
## Sur la vraie carte du siège : /nuit derniere_charge, puis une image à chaque moment, par la caméra du
## joueur (« vue_… ») et par une caméra de côté (« cote_… »). Le journal [siege], [vol] et les
## erreurs sont écrits à la sortie avec l'heure. Il faut un écran (réel ou virtuel).

const Cartes := preload("res://scripts/cartes.gd")

var _dossier := "photos"
var _nuit: Node3D
var _d: Node3D
var _lignes: Array[String] = []
var _cam: Camera3D
var _t := 0.0


func _initialize() -> void:
	_tout.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _tout() -> void:
	var demandes := OS.get_cmdline_user_args()
	if not demandes.is_empty():
		_dossier = demandes[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	root.disable_3d = true
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		_lignes.append(l)
		if "[siege]" in l or "[vol]" in l or "[mort]" in l:
			print("   %6.1f  %s" % [_t, l]))
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	for i in 60 * 60:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	await _images(90)
	_nuit = current_scene.nuit
	_d = _nuit.get_node("DerniereCharge")
	_cam = Camera3D.new()
	current_scene.add_child(_cam)
	root.get_node("Joueur").personnage.immortel = true
	physics_frame.connect(func() -> void: _t += 1.0 / Engine.physics_ticks_per_second)
	# La cour se remplit, vue de devant la grande salle, pendant le duel.
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	_nuit.heros().global_position = Vector3(0.0, 7.1, 51.0)
	_nuit.heros().cap = PI
	await _attendre("l'armée entre dans la cour", 60.0)
	_nuit.heros().global_position = Vector3(0.0, 7.1, 51.0)
	await _images(30 * 28)
	_nuit.heros().global_position = Vector3(0.0, 7.1, 51.0)
	await _images(20)
	await _photo("00_la_cour_se_remplit")
	_lignes.clear()
	print("/nuit derniere_charge -> ", _nuit.aller_au_moment(PackedStringArray(["derniere_charge"])))
	await _attendre("le roi appelle son cheval", 40.0)
	await _photo("01_mon_cheval")
	await _attendre("se rangent devant", 20.0)
	_nuit.heros().global_position = _d.cheval.global_position + Vector3(1.5, 0.1, 0.0)
	await _images(40)
	await _photo("02_en_selle")
	await _attendre("le héros en selle derrière lui", 40.0)
	await _images(60)
	await _photo("03_la_rampe")
	await _images(50)
	await _photo("04_dans_la_foule")
	_nuit.heros().get_node("CombatJoueur").lancer_case(0)
	await _images(12)
	await _photo("05_il_frappe")
	await _images(75)
	await _photo("06_la_traversee")
	if "court" in demandes:  # seulement jusqu'ici, pour juger la foule de près
		quit(0)
		return
	await _attendre("encerclés,", 40.0)
	await _images(20)
	await _photo("07_encercles")
	await _images(30 * 12)
	await _photo("08_tenir")
	await _attendre("le cor sonne", 70.0)
	await _images(30 * 4)
	await _photo("09_le_cor_la_crete")
	await _attendre("se cabre sur la crête", 20.0)
	await _images(10)
	await _photo("10_le_cavalier_seul")
	await _attendre("la charge descend", 20.0)
	await _images(10)
	await _photo("11_toute_la_ligne")
	await _attendre("la nuit est tenue", 30.0)
	await _images(150)
	await _photo("12_l_aube")
	print("PHOTOS FINIES, au bout de %.0f s" % _t)
	quit(0)


func _attendre(morceau: String, au_plus_s: float) -> void:
	for i in int(au_plus_s * 30.0):
		if _lignes.any(func(l: String) -> bool: return "[siege]" in l and morceau in l):
			return
		await process_frame
	print("[ECHEC] jamais vu en %.0f s : %s" % [au_plus_s, morceau])


## La vue du joueur, puis la même scène de côté, à 12 m.
func _photo(nom: String) -> void:
	var lui: CharacterBody3D = _nuit.heros()
	var sienne := lui.get_viewport().get_camera_3d()
	root.disable_3d = false
	await _images(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/vue_%s.jpg" % [_dossier, nom], 0.85)
	var devant: Vector3 = lui.knight.global_basis.z.slide(Vector3.UP).normalized()
	_cam.make_current()
	var cote := devant.cross(Vector3.UP)
	_cam.look_at_from_position(lui.global_position + cote * 11.0 - devant * 3.0 + Vector3.UP * 4.5, lui.global_position + Vector3.UP * 1.2 + devant * 1.5)
	await _images(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/cote_%s.jpg" % [_dossier, nom], 0.85)
	if nom.begins_with("00"):
		_cam.look_at_from_position(Vector3(4.0, 11.0, 53.0), Vector3(0.0, 0.0, 22.0))
		await _images(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/cour_%s.jpg" % [_dossier, nom], 0.85)
	if nom.begins_with("1") or nom.begins_with("09"):  # la crête, vue du milieu de la cour
		_cam.look_at_from_position(_d.centre() + Vector3(-6.0, 4.0, 4.0), Vector3(88.0, 27.0, -50.0))
		await _images(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/crete_%s.jpg" % [_dossier, nom], 0.85)
	if nom.begins_with("02") or nom.begins_with("06"):  # le roi, de face
		var roi: Node3D = _d._roi
		_cam.look_at_from_position(roi.global_position + roi.global_basis.z * 7.0 + roi.global_basis.x * 2.5 + Vector3.UP * 2.2, roi.global_position + Vector3.UP * 1.9)
		await _images(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/roi_%s.jpg" % [_dossier, nom], 0.85)
	if is_instance_valid(sienne):
		sienne.make_current()
	root.disable_3d = true
	print("PHOTO %s à %.1f s : le héros en %s, phase %d, %d ennemis debout" % [nom, _t, lui.global_position.snappedf(0.1), _d.phase, _nuit.vivants().size()])
