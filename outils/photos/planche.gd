extends SceneTree
## =============================================================================
## planche.gd — Plusieurs sujets, plusieurs vues chacun, dans un seul Godot
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/photos/planche.gd -- <liste.json> <dossier> [premier sujet]
## Ne se lance pas à la main : photographier.py le fait, et relance après le sujet qui a fait tomber Godot.
## La liste : {"sujets": [{"nom": "camp", "scene": "scenes/essai.tscn", "images": 60, "vues": ["haut:0,40,0:0,0,10:50", …]}, …]}
##   scene   la scène ouverte (comme jeu-image) ; images : celles qu'on laisse passer avant la première vue (60).
##   vues    « nom:x,y,z:vers_x,vers_y,vers_z[:angle] », en mètres dans la scène ; sans vues : la caméra de la scène.
## Chaque vue : <dossier>/<sujet>-<vue>.jpg. Marques : « @@PHOTO DEBUT <i> », « @@PHOTO VUE <fichier> », « @@PHOTO FIN <i> <code> ».

const ATTENTE_VUE := 4   # images entre le déplacement de la caméra et la photo : ombres et brume se posent

var _liste: Array = []
var _dossier := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	var donnees: Variant = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	if not donnees is Dictionary or not donnees.get("sujets") is Array:
		print("@@PHOTO LISTE ILLISIBLE ", a[0])
		quit(2)
		return
	_liste = donnees["sujets"]
	_dossier = a[1]
	DirAccess.make_dir_recursive_absolute(_dossier)
	var premier := int(a[2]) if a.size() > 2 else 0
	var pire := 0
	for i in range(premier, _liste.size()):
		var code: int = await _sujet(i, _liste[i])
		print("@@PHOTO FIN %d %d" % [i, code])
		pire = maxi(pire, code)
	quit(pire)


func _sujet(i: int, s: Dictionary) -> int:
	print("@@PHOTO DEBUT %d" % i)
	var t := Time.get_ticks_msec()
	var scene: String = s.get("scene", "")
	if not scene.begins_with("res://"):
		scene = "res://" + scene
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
		await process_frame
	if change_scene_to_file(scene) != OK:
		printerr("planche : scène introuvable ", scene)
		return 2
	for n in int(s.get("images", 60)):
		await process_frame
	print("planche : %s ouverte en %.1f s" % [scene, (Time.get_ticks_msec() - t) / 1000.0])
	if s.get("lumiere", true):
		_eclairer(current_scene)
	var nom := String(s.get("nom", "sujet%d" % i)).validate_filename()
	var vues: Array = s.get("vues", [])
	if vues.is_empty():
		return _photo("%s/%s.jpg" % [_dossier, nom])
	var camera := Camera3D.new()
	camera.far = 2000.0
	current_scene.add_child(camera)
	var avant := root.get_viewport().get_camera_3d()
	if avant != null and avant != camera:
		camera.environment = avant.environment
		camera.attributes = avant.attributes
	camera.make_current()
	var pire := 0
	for v: String in vues:
		var p := v.split(":")
		if p.size() < 3:
			printerr("planche : vue illisible « %s »" % v)
			pire = 2
			continue
		camera.position = _vecteur(p[1])
		camera.fov = float(p[3]) if p.size() > 3 else 60.0
		var cible := _vecteur(p[2])
		if not camera.position.is_equal_approx(cible):
			camera.look_at(cible, Vector3.UP if absf((cible - camera.position).normalized().y) < 0.99 else Vector3.FORWARD)
		for n in ATTENTE_VUE:
			await process_frame
		pire = maxi(pire, _photo("%s/%s-%s.jpg" % [_dossier, nom, p[0].validate_filename()]))
	return pire


## Une scène seule (un coffre, un décor) n'a souvent ni soleil ni ciel : la photo n'en montrerait que l'ombre.
## Un soleil et une lumière ambiante neutres, seulement s'il n'y en a aucun (« lumiere »: false pour s'en passer).
func _eclairer(scene: Node) -> void:
	if not scene is Node3D or not scene.find_children("*", "DirectionalLight3D", true, false).is_empty():
		return
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50, 35, 0)
	soleil.shadow_enabled = true
	scene.add_child(soleil)
	if scene.find_children("*", "WorldEnvironment", true, false).is_empty():
		var monde := WorldEnvironment.new()
		monde.environment = Environment.new()
		monde.environment.background_mode = Environment.BG_COLOR
		monde.environment.background_color = Color(0.32, 0.36, 0.42)
		monde.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		monde.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
		monde.environment.ambient_light_energy = 0.6
		scene.add_child(monde)


func _vecteur(t: String) -> Vector3:
	var x := t.split(",")
	return Vector3(float(x[0]), float(x[1]), float(x[2])) if x.size() == 3 else Vector3.ZERO


func _photo(fichier: String) -> int:
	var image := root.get_texture().get_image()
	var e := image.save_jpg(fichier, 0.92)
	print("@@PHOTO VUE %s %s" % [fichier, image.get_size()])
	return 0 if e == OK else 1
