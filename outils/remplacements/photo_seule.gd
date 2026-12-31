extends SceneTree
## =============================================================================
## photo_seule.gd — Un ancien modèle et son remplaçant, seuls dans une petite scène, avec leur mesure
## =============================================================================
##   godot --path . --resolution 800x450 -s res://outils/remplacements/photo_seule.gd -- <dossier> <nom> <avant> <apres> [sol_m]
## <avant> et <apres> : « glb:res://…glb » (« *1.5 » au bout pour l'agrandir), « nature:<modèle> » (tel que la
## lande le dessine, matière comprise) ou « maison:<modèle> » (la lanterne des portes, habillée par habits_maison.gd).
## « avant » se dessine remplacements coupés. Même lumière, même vue pour les deux, cadrée sur les deux :
## <nom>_avant.jpg, <nom>_apres.jpg, et <nom>_mesure.json (taille, triangles, surfaces, images, appels de dessin).
## Le sol est à [sol_m] (0 sans rien dire). Finit en rouge en 120 s si quelque chose a planté.

const Remplacements := preload("res://scripts/remplacements.gd")
const Nature := preload("res://scripts/nature.gd")
const Habits := preload("res://scripts/habits_maison.gd")


func _initialize() -> void:
	_lancer.call_deferred()
	create_timer(120.0).timeout.connect(func() -> void:
		print("ECHEC : photo pas finie en 120 s")
		quit(1))


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	var dossier: String = a[0]
	var nom: String = a[1]
	var specs := {"avant": a[2], "apres": a[3]}
	var sol := float(a[4]) if a.size() > 4 else 0.0
	DirAccess.make_dir_recursive_absolute(dossier)
	Catalogue.choisir_reglages("essai")
	var scene := Node3D.new()
	root.add_child(scene)
	_eclairer(scene, sol)
	# Les deux boîtes d'abord : une seule vue pour les deux.
	var boites := {}
	var mesure := {}
	for temps: String in specs:
		Remplacements.coupe = temps == "avant"
		var modele := _poser(specs[temps])
		scene.add_child(modele)
		boites[temps] = _boite(modele)
		mesure[temps] = _compter(modele, boites[temps])
		modele.free()
	var tout: AABB = boites["avant"].merge(boites["apres"])
	var cam := Camera3D.new()
	cam.fov = 40.0
	scene.add_child(cam)
	var centre := tout.get_center()
	var loin := tout.size.length() * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) * 1.1
	cam.look_at_from_position(centre + Vector3(0.75, 0.42, 1.0).normalized() * maxf(loin, 0.6), centre)
	cam.make_current()
	for temps: String in specs:
		Remplacements.coupe = temps == "avant"
		var modele := _poser(specs[temps])
		scene.add_child(modele)
		for i in 8:
			await process_frame
		var appels := 0
		var dessines := 0
		for i in 6:
			await process_frame
			appels += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			dessines += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		@warning_ignore("integer_division")
		mesure[temps]["appels_image"] = appels / 6
		@warning_ignore("integer_division")
		mesure[temps]["triangles_image"] = dessines / 6
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(dossier.path_join("%s_%s.jpg" % [nom, temps]), 0.9)
		print("MESURE %s %s %s %s" % [nom, temps, specs[temps], JSON.stringify(mesure[temps])])
		modele.free()
	Remplacements.coupe = false
	var f := FileAccess.open(dossier.path_join(nom + "_mesure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(mesure, "\t"))
	f.close()
	print("MESURE finie")
	quit(0)


func _poser(spec: String) -> Node3D:
	var genre := spec.get_slice(":", 0)
	var quoi := spec.substr(genre.length() + 1)
	if genre == "nature":
		var nature := Nature.new()
		var vue := MeshInstance3D.new()
		vue.mesh = nature.maillage(quoi)
		nature.free()
		return vue
	if genre == "maison":
		var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Habits.REGLAGES))
		reglages["lanterne"]["modele"] = quoi
		var lanterne: Node3D = Habits.new(reglages, reglages["ensemble"]).lanterne()
		lanterne.position = Vector3.ZERO
		return lanterne
	var echelle := float(quoi.get_slice("*", 1)) if "*" in quoi else 1.0
	var modele := (load(Remplacements.chemin(quoi.get_slice("*", 0))) as PackedScene).instantiate() as Node3D
	modele.scale = Vector3.ONE * echelle
	return modele


func _eclairer(scene: Node3D, sol: float) -> void:
	var ciel := ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ciel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var monde := WorldEnvironment.new()
	monde.environment = env
	scene.add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-48, 35, 0)
	soleil.shadow_enabled = true
	scene.add_child(soleil)
	var terre := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(60, 60)
	terre.mesh = plan
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.36, 0.34, 0.3)
	matiere.roughness = 1.0
	terre.material_override = matiere
	terre.position.y = sol
	scene.add_child(terre)


func _boite(racine: Node3D) -> AABB:
	var boite := AABB()
	var premier := true
	for d: MeshInstance3D in ([racine] + racine.find_children("*", "MeshInstance3D", true, false)).filter(
			func(n: Node) -> bool: return n is MeshInstance3D):
		var ici: AABB = d.global_transform * d.get_aabb()
		boite = ici if premier else boite.merge(ici)
		premier = false
	return boite


func _compter(racine: Node3D, boite: AABB) -> Dictionary:
	var triangles := 0
	var surfaces := 0
	var images := {}
	for d: MeshInstance3D in ([racine] + racine.find_children("*", "MeshInstance3D", true, false)).filter(
			func(n: Node) -> bool: return n is MeshInstance3D):
		for s in d.mesh.get_surface_count():
			surfaces += 1
			var indices: PackedInt32Array = d.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			@warning_ignore("integer_division")
			triangles += indices.size() / 3 if not indices.is_empty() else d.mesh.surface_get_array_len(s) / 3
			var m: Material = d.get_surface_override_material(s)
			if m == null:
				m = d.mesh.surface_get_material(s)
			if d.material_override != null:
				m = d.material_override
			for t: Texture2D in _images(m):
				images[t.resource_path if t.resource_path != "" else str(t.get_rid())] = [t.get_width(), t.get_height()]
	return {"taille_m": [snappedf(boite.size.x, 0.01), snappedf(boite.size.y, 0.01), snappedf(boite.size.z, 0.01)],
		"triangles": triangles, "surfaces": surfaces, "images": images.values()}


func _images(m: Material) -> Array[Texture2D]:
	var liste: Array[Texture2D] = []
	if m is BaseMaterial3D:
		for t: Texture2D in [m.albedo_texture, m.normal_texture, m.roughness_texture, m.metallic_texture, m.orm_texture if m is ORMMaterial3D else null]:
			if t != null:
				liste.append(t)
	elif m is ShaderMaterial and m.shader != null:
		for p: Dictionary in RenderingServer.get_shader_parameter_list(m.shader.get_rid()):
			var v: Variant = m.get_shader_parameter(p["name"])
			if v is Texture2D:
				liste.append(v)
	return liste
