extends SceneTree
## apercu_autels.gd — Photographie les autels du combat final, éteints puis allumés.
##   godot --path . --rendering-method gl_compatibility --resolution 1280x720 \
##     -s outils/mondes/apercu_autels.gd -- <dossier de sortie>
## De gauche à droite : l'autel commun, celui de l'eau, celui de l'air. La borne grise
## fait 1,80 m, la taille du héros.

const COULEURS := [Color("7fb8ff"), Color("58c8d8")]


func _init() -> void:
	_photographier.call_deferred()


func _photographier() -> void:
	await process_frame
	var sortie: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(sortie)
	var monde := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.09, 0.11, 0.14)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.57, 0.68)
	e.ambient_light_energy = 0.6
	e.fog_enabled = true
	e.fog_light_color = Color(0.09, 0.11, 0.14)
	e.fog_density = 0.012
	monde.environment = e
	root.add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-28.0, 40.0, 0.0)
	soleil.light_color = Color(0.9, 0.94, 1.0)
	soleil.light_energy = 1.1
	soleil.shadow_enabled = true
	root.add_child(soleil)
	var commun: GDScript = load("res://scripts/boss_final/ossature/autel.gd")
	var sol := MeshInstance3D.new()
	sol.mesh = PlaneMesh.new()
	sol.mesh.size = Vector2(60.0, 60.0)
	sol.material_override = commun.vieille_pierre()
	sol.material_override.set_shader_parameter("taille_m", 4.0)
	root.add_child(sol)
	var autels: Array[Node3D] = []
	for n in 2:
		var autel: Node3D = commun.new() if n == 0 else load("res://scripts/boss_final/eau/autel_eau.gd").new()
		autel.couleur = COULEURS[n]
		autels.append(autel)
	var air: Node3D = load("res://scripts/boss_final/air/autel_air.gd").new()
	air.fiche = ReglagesBossFinal.lire("air")["autel"]
	autels.append(air)
	for n in 3:
		autels[n].position.x = (n - 1) * 5.0
		root.add_child(autels[n])
	var borne := MeshInstance3D.new()
	borne.mesh = CapsuleMesh.new()
	borne.mesh.radius = 0.25
	borne.mesh.height = 1.8
	borne.position = Vector3(-2.5, 0.9, 0.4)
	root.add_child(borne)
	var camera := Camera3D.new()
	camera.fov = 60.0
	root.add_child(camera)
	camera.make_current()
	for etat in ["eteints", "allumes"]:
		if etat == "allumes":
			autels[0].ouvrir()
			autels[1].ouvrir()
			air.allumer()
		for vue: Array in [["rang", Vector3(0.0, 2.6, 10.5), Vector3(0.0, 1.5, 0.0)], ["loin", Vector3(6.0, 3.2, 30.0), Vector3(0.0, 3.0, 0.0)],
				["commun", Vector3(-3.6, 1.9, 3.0), Vector3(-5.0, 0.9, 0.0)], ["air", Vector3(6.4, 1.9, 3.0), Vector3(5.0, 1.0, 0.0)]]:
			camera.look_at_from_position(vue[1], vue[2])
			for i in 20:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/autels-%s-%s.jpg" % [sortie, vue[0], etat], 0.9)
			print("VUE ", vue[0], " ", etat)
	quit()
