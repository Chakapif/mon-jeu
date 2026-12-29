extends SceneTree
## =============================================================================
## test_sol_lande.gd — Le sol gris, l'herbe rousse, et les deux autres cartes intactes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sol_lande.gd
## Sans écran, on ne juge pas l'image.

const Cartes := preload("res://scripts/cartes.gd")
const SolLande := preload("res://scripts/sol_lande.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> Node:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	for i in 10:
		await physics_frame
	return current_scene


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	print("\n-- Carte d'essai --")
	var carte := await _ouvrir("essai")
	var lande: Node = carte.get_node("Essais/SolLande")
	var sol: MeshInstance3D = carte.get_node("Terrain/Sol/Mesh")
	_verifier(sol.material_override is ShaderMaterial and sol.material_override.shader == SolLande.SOL, "le sol de la lande est posé")
	_verifier(lande.herbe.multimesh.instance_count > 5000 and lande.get_child_count() == 1,
		"%d touffes d'herbe en un seul dessin" % lande.herbe.multimesh.instance_count)
	_verifier(lande.herbe.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "l'herbe ne fait pas d'ombre")
	var matiere: ShaderMaterial = lande.herbe.material_override
	var avant: Vector3 = matiere.get_shader_parameter("oeil")
	carte.get_node("Player").global_position += Vector3(0.0, 0.0, 12.0)
	for i in 10:
		await physics_frame
	_verifier(avant.distance_to(matiere.get_shader_parameter("oeil")) > 5.0, "le tapis d'herbe suit la vue")

	print("\n-- Ni herbe ni touffe là où il n'en faut pas --")
	var masque: Image = load("res://assets/nature/masque.png").get_image()
	if masque.is_compressed():
		masque.decompress()
	for lieu: Array in [["la cour du château", 90.0, 0.0], ["le lac", 100.0, -105.0], ["le chemin du lac", 72.0, -58.0]]:
		_verifier(masque.get_pixel(int(lieu[1] + 250.0), int(lieu[2] + 250.0)).g < 0.05, "pas d'herbe : " + lieu[0])

	print("\n-- Annonces et flammes --")
	call_group(SolLande.GROUPE, "coucher", Vector3(3.0, 0.0, 4.0), 5.0, 0.3)
	call_group(SolLande.GROUPE, "bruler", Vector3(-3.0, 0.0, 4.0), 2.0, 5.0)
	await process_frame
	var marques: Array = matiere.get_shader_parameter("marques")
	_verifier(matiere.get_shader_parameter("nombre_marques") == 2 and marques[0] == Vector4(3.0, 4.0, 5.0, 1.0)
		and marques[1] == Vector4(-3.0, 4.0, 2.0, -1.0), "herbe couchée sous l'annonce, brûlée sous la flamme")
	await create_timer(0.6).timeout
	_verifier(matiere.get_shader_parameter("nombre_marques") == 1, "elle se relève après l'annonce")
	for i in 40:
		lande.coucher(Vector3(i, 0.0, 0.0), 1.0, 9.0)
	_verifier(matiere.get_shader_parameter("nombre_marques") == SolLande.MARQUES, "quarante annonces à la fois : les plus récentes")

	for autre: String in ["jeu", "jeanzantest"]:
		print("\n-- Carte « %s » --" % autre)
		carte = await _ouvrir(autre)
		var absent := carte.get_node_or_null("Essais/SolLande")
		_verifier(not Catalogue.systeme_actif(SolLande.SYSTEME) and (absent == null or absent.herbe == null)
			and carte.get_node("Terrain/Sol/Mesh").material_override == null, "le sol d'avant, sans touffe")
	print("\nRESUME : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)
