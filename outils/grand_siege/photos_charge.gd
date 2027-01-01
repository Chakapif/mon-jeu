extends SceneTree
## =============================================================================
## photos_charge.gd — La dernière charge, moment par moment, comme le joueur la voit
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/grand_siege/photos_charge.gd -- <dossier>
## Sur la vraie carte du siège : /derniere_charge, puis une image à chaque moment, par la caméra du
## joueur (« vue_… ») et par une caméra de côté (« cote_… »). Le journal [siege], [vol] et les
## erreurs sont écrits à la sortie avec l'heure. Il faut un écran (réel ou virtuel).

const Cartes := preload("res://scripts/cartes.gd")
const DerniereCharge := preload("res://scripts/grand_siege/derniere_charge.gd")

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
	print("/derniere_charge -> ", _d.aller())
	await _images(20)
	await _photo("01_avant")
	await _attendre_phase(DerniereCharge.Phase.TRAVERSE, 20.0)
	await _images(15)
	await _photo("02_depart")
	await _images(60)
	await _photo("03_traverse")
	await _images(45)
	await _photo("04_dans_l_armee")
	await _attendre_phase(DerniereCharge.Phase.ENCERCLES, 30.0)
	await _images(30)
	await _photo("05_encercles")
	await _images(30 * 12)
	await _photo("06_tenir")
	await _attendre("la charge de la crête part", 90.0)
	await _photo("07_au_pire")
	await _attendre("un cavalier seul", 30.0)
	await _images(15)
	await _photo("08_cavalier_seul")
	await _attendre("la charge descend", 30.0)
	await _photo("09_toute_la_ligne")
	await _attendre("la charge brise l'armée", 30.0)
	await _images(20)
	await _photo("10_le_choc")
	await _attendre("la nuit est tenue", 30.0)
	await _images(90)
	await _photo("11_l_aube")
	print("PHOTOS FINIES, au bout de %.0f s" % _t)
	quit(0)


func _attendre(morceau: String, au_plus_s: float) -> void:
	for i in int(au_plus_s * 30.0):
		if _lignes.any(func(l: String) -> bool: return "[siege]" in l and morceau in l):
			return
		await process_frame
	print("[ECHEC] jamais vu en %.0f s : %s" % [au_plus_s, morceau])


func _attendre_phase(voulue: int, au_plus_s: float) -> void:
	for i in int(au_plus_s * 30.0):
		if _d.phase >= voulue:
			return
		await process_frame
	print("[ECHEC] phase %d jamais atteinte en %.0f s" % [voulue, au_plus_s])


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
	if is_instance_valid(sienne):
		sienne.make_current()
	root.disable_3d = true
	print("PHOTO %s à %.1f s : le héros en %s, phase %d, %d ennemis debout" % [nom, _t, lui.global_position.snappedf(0.1), _d.phase, _nuit.vivants().size()])
