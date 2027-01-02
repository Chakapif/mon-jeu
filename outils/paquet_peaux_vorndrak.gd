extends SceneTree
## =============================================================================
## paquet_peaux_vorndrak.gd — Les quatre peaux de Vorndrak pour la galerie, deux images chacune
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/paquet_peaux_vorndrak.gd -- sortie
## Le même dragon dans la même pose pour chaque peau de data/peau_vorndrak.json, rendu par le jeu à
## 1200 points de large, sans agrandissement ni retouche :
##   <n>_<peau>_nuit_combat.jpg : de nuit, en vol au-dessus du joueur comme en combat (30 m plus
##       haut, 40 m plus loin, l'envergure du jeu), vu de la caméra du joueur, 5 m derrière lui ;
##   <n>_<peau>_pres.jpg : de près, au sol, de jour, un homme de 1,80 m à côté.
## Celle qui est en jeu aujourd'hui porte « en_jeu_aujourdhui » dans son nom.

const Peau := preload("res://scripts/peau_vorndrak.gd")
const Dragon := preload("res://scripts/dragon.gd")
const TAILLE := Vector2i(1200, 750)
const ENVERGURE := 28.0      # dragon.gd : envergure
const HAUTEUR := 30.0        # dragon.gd : hauteur au-dessus du joueur
const RAYON := 40.0          # dragon.gd : rayon du cercle
const INCLINAISON_DEG := 20.0
const BATTEMENT_S := 1.0     # dans le battement : ailes ouvertes
const EN_JEU := "charbon"    # le choix de l'utilisateur, aujourd'hui

var _dossier := "sortie"
var _camera: Camera3D
var _ciel: Environment
var _soleil: DirectionalLight3D
var _monde: Node3D
var _homme: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	_lieu()
	var peaux: Array = Peau.fiche()["peaux"].keys()
	for i in peaux.size():
		var peau: String = peaux[i]
		var nom := "%d_%s%s" % [i + 1, peau, "_en_jeu_aujourdhui" if peau == EN_JEU else ""]
		var corps: Node3D = load(Dragon.MODELES["vorndrak"]["scene"]).instantiate()
		corps.scale = Vector3.ONE * Dragon.echelle_du_corps("vorndrak", ENVERGURE)
		_monde.add_child(corps)
		Peau.habiller(corps, peau, "paquet galerie")
		var lecteur: AnimationPlayer = corps.find_children("*", "AnimationPlayer", true, false)[0]
		for vue in ["nuit_combat", "pres"]:
			var image := await _photo(corps, lecteur, vue)
			var erreur := image.save_jpg(_dossier.path_join("%s_%s.jpg" % [nom, vue]), 0.92)
			print("paquet : %s_%s %dx%d %s" % [nom, vue, image.get_width(), image.get_height(), "ok" if erreur == OK else "erreur %d" % erreur])
		corps.free()
	quit()


func _photo(corps: Node3D, lecteur: AnimationPlayer, vue: String) -> Image:
	var nuit := vue == "nuit_combat"
	_eclairer(nuit)
	if nuit:
		lecteur.play("vol")
		lecteur.seek(BATTEMENT_S, true)
		corps.position = Vector3(0.0, HAUTEUR, -RAYON)
		corps.rotation = Vector3(0.0, PI / 2.0, deg_to_rad(INCLINAISON_DEG))  # il tourne autour du joueur
		_homme.position = Vector3(0.0, 0.9, 0.0)
		_camera.fov = 75.0
		_camera.look_at_from_position(Vector3(0.6, 2.4, 5.0), Vector3(0.0, HAUTEUR * 0.4, -RAYON))  # le joueur en bas
	else:
		lecteur.play("sol")
		lecteur.seek(0.3, true)
		corps.position = Vector3.ZERO
		corps.rotation = Vector3.ZERO
		_homme.position = Vector3(5.5, 0.9, 6.0)
		_camera.fov = 42.0
		_camera.look_at_from_position(Vector3(11.0, 3.2, 14.0), Vector3(1.0, 3.2, 0.0))
	lecteur.pause()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


# Les lumières « jour » et « nuit » de l'arène (data/galerie.json), comme photo_peaux_vorndrak.gd.
func _eclairer(nuit: bool) -> void:
	var ciel := _ciel.sky.sky_material as ProceduralSkyMaterial
	ciel.sky_top_color = Color("#070b16") if nuit else Color("#5f7f9f")
	ciel.sky_horizon_color = Color("#141b2a") if nuit else Color("#b9c2c6")
	ciel.ground_horizon_color = ciel.sky_horizon_color
	ciel.ground_bottom_color = Color("#05070c") if nuit else Color("#4a4f4a")
	ciel.sun_angle_max = 8.0 if nuit else 30.0
	_ciel.ambient_light_energy = 0.45 if nuit else 0.7
	_ciel.ambient_light_color = Color("#3c4a6b") if nuit else Color("#aebccb")
	_soleil.light_color = Color("#9db4e0") if nuit else Color("#fff1dc")
	_soleil.light_energy = 0.35 if nuit else 1.5
	_soleil.rotation_degrees = Vector3(-50.0, -40.0, 0.0) if nuit else Vector3(-42.0, 35.0, 0.0)


func _lieu() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	_ciel = Environment.new()
	_ciel.background_mode = Environment.BG_SKY
	_ciel.sky = Sky.new()
	_ciel.sky.sky_material = ProceduralSkyMaterial.new()
	_ciel.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_ciel.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_ciel.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var fond := WorldEnvironment.new()
	fond.environment = _ciel
	_monde.add_child(fond)
	_soleil = DirectionalLight3D.new()
	_soleil.shadow_enabled = true
	_monde.add_child(_soleil)
	var sol := MeshInstance3D.new()
	sol.mesh = PlaneMesh.new()
	sol.mesh.size = Vector2(400.0, 400.0)
	var terre := StandardMaterial3D.new()
	terre.albedo_color = Color(0.32, 0.29, 0.25)
	terre.roughness = 0.95
	sol.material_override = terre
	_monde.add_child(sol)
	var capsule := MeshInstance3D.new()
	capsule.mesh = CapsuleMesh.new()
	capsule.mesh.radius = 0.25
	capsule.mesh.height = 1.8
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.55, 0.55, 0.55)
	capsule.material_override = gris
	_homme = capsule
	_monde.add_child(_homme)
	_camera = Camera3D.new()
	_camera.far = 1000.0
	_monde.add_child(_camera)
	_camera.make_current()
