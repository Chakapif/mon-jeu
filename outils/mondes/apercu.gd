extends SceneTree
## apercu.gd — Photographie le monde d'un esprit, sans combat ni joueur.
##   godot --path . --rendering-method gl_compatibility --resolution 1280x720 \
##     -s outils/mondes/apercu.gd -- <feu|air|eau> <dossier de sortie> [vue…]
## Le ciel et la lumière sont ceux de la carte d'essai. Écrit <monde>-<vue>.jpg.

const VUES := {
	"feu": {
		"combat": [Vector3(3.0, 7.5, 15.0), Vector3(0.0, 0.0, -4.0)],
		"heros": [Vector3(-17.0, 2.4, 13.0), Vector3(12.0, 2.5, -14.0)],
		"rive": [Vector3(-29.5, 2.0, 10.0), Vector3(-6.0, 0.2, -22.0)],
		"sol": [Vector3(4.0, 2.6, 6.0), Vector3(1.0, 0.0, 0.0)],
		"large": [Vector3(20.0, 24.0, 40.0), Vector3(-4.0, -3.0, -10.0)],
	},
	"eau": {
		"courant": [Vector3(46.0, 5.5, -22.0), Vector3(50.0, 0.0, 12.0)],
		"kraken": [Vector3(44.0, 10.0, 18.0), Vector3(0.0, 2.0, 0.0)],
		"fond": [Vector3(20.0, 2.0, 38.0), Vector3(-6.0, -46.0, -14.0)],
		"haut": [Vector3(-10.0, -30.0, 20.0), Vector3(10.0, 40.0, -14.0)],
		"dehors": [Vector3(130.0, 45.0, 120.0), Vector3.ZERO],
	},
	"air": {
		"heros": [Vector3(26.0, 3.2, 19.5), Vector3(0.0, 2.5, -6.0)],
		"ruines": [Vector3(27.0, 2.2, 3.0), Vector3(17.0, 2.0, 12.0)],
		"nid": [Vector3(-9.0, 5.5, 4.0), Vector3(-19.0, 0.5, 11.0)],
		"roc": [Vector3(9.0, 4.5, -10.0), Vector3(-1.0, 0.0, -23.0)],
		"large": [Vector3(46.0, 17.0, 42.0), Vector3(0.0, -6.0, -4.0)],
		"dessous": [Vector3(34.0, -14.0, 38.0), Vector3(-4.0, -6.0, 0.0)],
	},
}


func _init() -> void:
	_photographier.call_deferred()


func _photographier() -> void:
	await process_frame
	var mots := OS.get_cmdline_user_args()
	var monde: String = mots[0]
	DirAccess.make_dir_recursive_absolute(mots[1])
	var carte := WorldEnvironment.new()
	carte.name = "Carte"
	carte.environment = Environment.new()
	carte.environment.background_mode = Environment.BG_SKY
	root.add_child(carte)
	var soleil := DirectionalLight3D.new()
	soleil.name = "Soleil"
	root.add_child(soleil)
	var ambiance := GDScript.new()
	ambiance.source_code = "extends \"res://scripts/ambiance.gd\"
func _ready() -> void:
	_eclairer(get_node(environnement).environment, reglages[\"lumiere\"])
	_poser_le_ciel(get_node(environnement).environment, reglages[\"ciel\"])
"
	ambiance.reload()
	var ciel: Node3D = ambiance.new()
	ciel.environnement = ^"/root/Carte"
	ciel.soleil = ^"/root/Soleil"
	root.add_child(ciel)
	var plateforme: Node3D = (load("res://scenes/boss_final/%s/plateforme.tscn" % monde) as PackedScene).instantiate()
	root.add_child(plateforme)
	await process_frame
	if monde == "eau":
		plateforme.monde.arriver()
	else:
		plateforme.monde.arriver([])
	if has_method("_peupler_" + monde):
		call("_peupler_" + monde, plateforme)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 900.0
	var dedans: Environment = plateforme._boule.ambiance if monde == "eau" else plateforme.monde.environnement
	root.add_child(camera)
	camera.make_current()
	for i in 80:
		await process_frame
	var vues: Dictionary = VUES[monde]
	for vue: String in vues:
		if mots.size() > 2 and not vue in mots.slice(2):
			continue
		camera.environment = null if vue == "dehors" else dedans
		camera.look_at_from_position(vues[vue][0], vues[vue][1])
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s-%s.jpg" % [mots[1], monde, vue], 0.9)
		print("VUE ", vue)
	quit()


# Un chemin de pierres de tous les âges, et une île déjà chaude.
func _peupler_feu(plateforme: Node3D) -> void:
	var lac: Node3D = plateforme.lac
	lac.changer_dalles(plateforme.fiche["vies"][0]["dalles"])
	var nombre := 26
	lac._nuage.visible_instance_count = nombre
	for i in nombre:
		var part := float(i) / nombre
		var ou := Vector3(9.0 * cos(part * 4.4), 0.0, 3.0 + 7.0 * sin(part * 4.4))
		lac._nuage.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3(1.15, 1.0, 1.15)), ou))
		lac._nuage.set_instance_color(i, Color(1.0, smoothstep(0.55, 1.0, 1.0 - part), 0.0))
	for sorte: Array in [[Vector2(-9.0, -9.0), 3.6, 0.0], [Vector2(12.0, -12.0), 3.0, 0.7]]:
		var ile: RefCounted = lac.Ile.new()
		var contour := PackedVector2Array()
		for k in 18:
			contour.append(sorte[0] + Vector2.from_angle(TAU * k / 18.0) * sorte[1] * (1.0 + 0.16 * sin(k * 2.3)))
		ile.polygone = contour
		lac._dessiner_ile(ile)
		ile.matiere.set_shader_parameter("chaleur", sorte[2])
