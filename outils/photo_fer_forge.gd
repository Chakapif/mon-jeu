extends SceneTree
## =============================================================================
## photo_fer_forge.gd — Le fer forgé posé : la herse, les ferrures, les portes du château
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_fer_forge.gd -- dossier
## De jour. Le grand siège seul (banc.gd), le jour levé : la herse baissée (herse.jpg), les
## ferrures de la grande porte vues de dehors (porte_siege.jpg). Puis une porte du château,
## seule, de face (porte_chateau.jpg). N'écrit que ces images ; le reste au journal.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const TAILLE := Vector2i(1280, 720)

var _dossier := "photos"


func _initialize() -> void:
	_lancer.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _photo(nom: String) -> void:
	await _images(30)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_dossier.path_join(nom + ".jpg"), 0.9)
	root.get_node("Debug").noter("photo", "fer forgé : %s.jpg" % nom)
	print("photo : ", nom)


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	root.add_child(banc)
	current_scene = banc
	var nuit: Node3D = banc.nuit
	await _images(120)
	nuit.set_physics_process(false)
	banc.heros.set_physics_process(false)
	banc.heros.global_position = Vector3(-30.0, 0.1, 30.0)  # hors de l'image
	if nuit.ciel != null:  # le jour levé
		nuit.ciel.palir(1.0)
		nuit.ciel.aube(1.0)
	var herse: Node3D = nuit.suite.herse
	herse.lacher()
	await _images(60)
	var oeil := Camera3D.new()
	banc.add_child(oeil)
	oeil.fov = 55.0
	oeil.make_current()
	oeil.global_position = Vector3(-9.8, 2.2, 41.0)
	oeil.look_at(Vector3(-12.0, 1.8, 45.6))
	await _photo("herse")
	oeil.global_position = Vector3(14.5, 2.0, -9.5)
	oeil.look_at(Vector3(12.0, 2.2, -4.7))
	await _photo("porte_siege")
	banc.queue_free()
	await _images(5)
	# Une porte du château, seule : la carte d'essai entière ne se charge pas à temps.
	var atelier := Node3D.new()
	root.add_child(atelier)
	current_scene = atelier
	var monde := WorldEnvironment.new()
	monde.environment = Environment.new()
	monde.environment.background_mode = Environment.BG_SKY
	monde.environment.sky = Sky.new()
	monde.environment.sky.sky_material = ProceduralSkyMaterial.new()
	monde.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	atelier.add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	soleil.shadow_enabled = true
	atelier.add_child(soleil)
	var sol := MeshInstance3D.new()
	sol.mesh = PlaneMesh.new()
	(sol.mesh as PlaneMesh).size = Vector2(30, 30)
	atelier.add_child(sol)
	var fiches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/chateau_cassable.json"))["portes"]
	var porte: Node3D = (load("res://scenes/porte_du_chateau.tscn") as PackedScene).instantiate()
	porte.reglages = fiches.values()[0]
	porte.demi_pan = 3.0
	atelier.add_child(porte)
	await _images(10)
	if porte.ouverte:
		porte.basculer()  # fermée : ses battants et leurs ferrures de face
	await _images(150)
	var camera := Camera3D.new()
	atelier.add_child(camera)
	camera.fov = 50.0
	camera.make_current()
	var haut: float = porte.ouverture.y
	camera.global_position = porte.to_global(Vector3(1.0, haut * 0.5, haut * 1.4))
	camera.look_at(porte.to_global(Vector3(0.0, haut * 0.45, -float(porte.reglages["recul_m"]))))
	await _photo("porte_chateau")
	quit(0)
