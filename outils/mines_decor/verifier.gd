extends SceneTree
## Charge tout le décor et tous les sons des mines, et contrôle qu'ils sont prêts à poser.
## godot --headless --path . -s res://outils/mines_decor/verifier.gd

const SCENES := "res://scenes/mines/decor/"
const DECOR := "res://assets/mines/decor/"
const SONS: Array[String] = ["res://assets/sons/mines/", "res://assets/musiques/mines/"]
## Enfoncés exprès, pour ne pas flotter : leur base est sous le sol.
const ENFONCES := {"pierre_dressee": 0.4, "roche_1": 0.12, "roche_2": 0.12, "roche_3": 0.12, "tas_d_os": 0.04, "salle_des_rois": 0.11, "cadre_de_mine": 0.26}
## Le milieu du passage reste libre : largeur et hauteur (m).
const PASSAGES := {"arche": Vector2(3.8, 4.0), "arche_de_galerie": Vector2(15.8, 9.5), "arche_de_boyau": Vector2(8.9, 5.3), "cadre_de_mine": Vector2(13.0, 5.6)}

var _ratees := 0


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	for nom in _fichiers(DECOR, ".glb"):
		_modele(nom)
	for nom in _fichiers(SCENES, ".tscn"):
		await _scene(nom)
	await _porte()
	await _feux()
	_wagonnet()
	for dossier in SONS:
		for nom in _fichiers(dossier, ".ogg"):
			var son: AudioStreamOggVorbis = load(dossier + nom + ".ogg")
			_verifier(son != null and son.get_length() > 0.3, "%s se lit" % nom)
			_verifier(son.loop == nom.ends_with("_boucle"), "%s : boucle bien réglée" % nom)
			print("SON %s %.2f" % [nom, son.get_length()])
	print("%s : %d ratée(s)" % ["REUSSI" if _ratees == 0 else "ECHEC", _ratees])
	quit(1 if _ratees > 0 else 0)


func _fichiers(dossier: String, fin: String) -> Array[String]:
	var noms: Array[String] = []
	for fichier in DirAccess.get_files_at(dossier):
		if fichier.ends_with(fin):
			noms.append(fichier.trim_suffix(fin))
	return noms


func _verifier(bon: bool, quoi: String) -> void:
	if not bon:
		_ratees += 1
		print("  [ECHEC] ", quoi)


func _modele(nom: String) -> void:
	var modele: Node3D = load(DECOR + nom + ".glb").instantiate()
	root.add_child(modele)
	for lecteur: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		lecteur.play("rouler")
		lecteur.advance(0.0)
	var boite := AABB()
	var triangles := 0
	for maillage: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var sienne := _boite_des_os(maillage) if maillage.skin != null else maillage.global_transform * maillage.get_aabb()
		boite = sienne if triangles == 0 else boite.merge(sienne)
		for i in maillage.mesh.get_surface_count():
			triangles += maillage.mesh.surface_get_array_index_len(i) / 3
			var matiere := maillage.mesh.surface_get_material(i)
			_verifier(matiere != null and matiere.resource_path.begins_with(DECOR), "%s : matière partagée" % nom)
	_verifier(absf(boite.position.y + ENFONCES.get(nom, 0.0)) < 0.05, "%s : base au sol (%.2f)" % [nom, boite.position.y])
	print("MODELE %s %d triangles, x %.2f à %.2f, y %.2f à %.2f, z %.2f à %.2f" % [nom, triangles, boite.position.x, boite.end.x,
		boite.position.y, boite.end.y, boite.position.z, boite.end.z])
	modele.free()


## Un modèle à squelette se mesure là où ses os le mettent.
func _boite_des_os(maillage: MeshInstance3D) -> AABB:
	var squelette: Skeleton3D = maillage.get_node(maillage.skeleton)
	var peau := maillage.skin
	var os: Array[Transform3D] = []
	for i in peau.get_bind_count():
		var lequel := squelette.find_bone(peau.get_bind_name(i)) if peau.get_bind_name(i) != &"" else peau.get_bind_bone(i)
		os.append(squelette.global_transform * squelette.get_bone_global_pose(lequel) * peau.get_bind_pose(i))
	var boite := AABB()
	for i in maillage.mesh.get_surface_count():
		var donnees := maillage.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = donnees[Mesh.ARRAY_VERTEX]
		var par_point: int = donnees[Mesh.ARRAY_BONES].size() / points.size()
		for p in points.size():
			var ou := Vector3.ZERO
			for k in range(p * par_point, (p + 1) * par_point):
				ou += os[donnees[Mesh.ARRAY_BONES][k]] * points[p] * donnees[Mesh.ARRAY_WEIGHTS][k]
			boite = AABB(ou, Vector3.ZERO) if i == 0 and p == 0 else boite.expand(ou)
	return boite


func _scene(nom: String) -> void:
	var scene: StaticBody3D = load(SCENES + nom + ".tscn").instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var formes := scene.find_children("*", "CollisionShape3D", true, false)
	_verifier(not formes.is_empty(), "%s : solide" % nom)
	_verifier(scene.collision_layer == 1 and scene.collision_mask == 0, "%s : couche du décor" % nom)
	for forme: CollisionShape3D in formes:
		_verifier(forme.shape != null, "%s : %s a une forme" % [nom, forme.name])
	if nom in PASSAGES:
		var passage: Vector2 = PASSAGES[nom]
		var demande := PhysicsShapeQueryParameters3D.new()
		var libre := BoxShape3D.new()
		libre.size = Vector3(passage.x, 40.0, 1.0)
		demande.shape = libre
		demande.transform.origin.y = 20.2
		_verifier(scene.get_world_3d().direct_space_state.intersect_shape(demande).is_empty(), "%s : rien de solide dans le passage ni au-dessus" % nom)
	if nom.begins_with("pont"):
		_marcher(scene, nom)
	scene.free()


## D'un bout à l'autre, le dessus du pont porte, sans marche.
func _marcher(scene: Node3D, nom: String) -> void:
	var long := 10.0 if nom == "pont" else 14.5
	var avant := NAN
	var haut := 0.0
	for i in roundi(long * 20.0):
		var z := -long + i * 0.1
		var touche := scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 30, z), Vector3(0, -5, z)))
		_verifier(not touche.is_empty(), "%s : du sol à z = %.1f" % [nom, z])
		if touche.is_empty():
			return
		var y: float = touche["position"].y
		_verifier(is_nan(avant) or absf(y - avant) < 0.12, "%s : pas de marche à z = %.1f" % [nom, z])
		avant = y
		haut = maxf(haut, y)
	print("PONT %s monte à %.2f m" % [nom, haut])


func _porte() -> void:
	var porte: Node3D = load(SCENES + "porte_naine.tscn").instantiate()
	root.add_child(porte)
	await physics_frame
	await physics_frame
	var espace := porte.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(1.0, 1.5, 4.0), Vector3(1.0, 1.5, -4.0))
	_verifier(not espace.intersect_ray(rayon).is_empty(), "porte fermée : elle arrête")
	for cote: String in ["Gauche", "Droit"]:
		var battant: Node3D = porte.get_node("Modele/Battant" + cote)
		var pieces := battant.find_children("*", "MeshInstance3D", false, false)
		_verifier(pieces.size() >= 7, "battant %s : %d pièces" % [cote, pieces.size()])
		print("BATTANT %s gond en %s : %s" % [cote, battant.position, ", ".join(pieces.map(func(p: Node) -> String: return p.name))])
		battant.rotation.y = deg_to_rad(95.0 if cote == "Gauche" else -95.0)
	await physics_frame
	await physics_frame
	_verifier(espace.intersect_ray(rayon).is_empty(), "porte ouverte : on passe")
	porte.free()


func _feux() -> void:
	for nom: String in ["vasque", "brasero_cage", "brasero_coupe"]:
		var feu: Node3D = load(SCENES + nom + ".tscn").instantiate()
		root.add_child(feu)
		await process_frame
		var braises: Node3D = feu.get_node("Modele/Braises")
		_verifier(feu.get_node("Feu") is OmniLight3D and braises.visible, "%s : allumé" % nom)
		feu.get_node("Feu").visible = false
		_verifier(not braises.visible, "%s : éteint, ses braises aussi" % nom)
		feu.get_node("Feu").visible = true
		_verifier(braises.visible, "%s : rallumé" % nom)
		feu.free()


func _wagonnet() -> void:
	var wagonnet: Node3D = load(DECOR + "wagonnet_rouille.glb").instantiate()
	var lecteur: AnimationPlayer = wagonnet.find_children("*", "AnimationPlayer", true, false)[0]
	for geste in ["rouler", "roue_crevee", "demonter"]:
		_verifier(lecteur.has_animation(geste), "wagonnet : geste %s" % geste)
		if lecteur.has_animation(geste):
			print("GESTE %s %.2f s, boucle %d" % [geste, lecteur.get_animation(geste).length, lecteur.get_animation(geste).loop_mode])
	_verifier(lecteur.get_animation("rouler").loop_mode == Animation.LOOP_LINEAR, "wagonnet : rouler tourne sans fin")
	wagonnet.free()
