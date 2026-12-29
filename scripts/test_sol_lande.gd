extends SceneTree
## =============================================================================
## test_sol_lande.gd — Le sol gris, l'herbe sèche, et les deux autres cartes intactes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sol_lande.gd
## Sans écran, on ne juge pas l'image.

const Cartes := preload("res://scripts/cartes.gd")
const SolLande := preload("res://scripts/sol_lande.gd")

var _echecs := 0


## Le terrain d'une carte décrite par des données, réduit à ce que la lande lui demande.
class FauxRelief extends RefCounted:
	var cote := 9
	var pas := 4.0
	var coin := Vector2(-6.0, 10.0)
	var hauteurs := PackedFloat32Array()

	func largeur() -> float:
		return (cote - 1) * pas


class FauxTerrain extends Node3D:
	var relief := FauxRelief.new()
	var matiere := ShaderMaterial.new()
	var habit: Material

	func habiller(nouvelle: Material) -> void:
		habit = nouvelle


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
	_verifier(lande.herbe.is_in_group("pas_un_obstacle"), "la longue-vue regarde à travers l'herbe")
	_verifier(lande.herbe.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "l'herbe ne fait pas d'ombre")
	var matiere: ShaderMaterial = lande.herbe.material_override
	var rangs: PackedVector2Array = lande.herbe.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	_verifier(matiere.get_shader_parameter("allegee") is Vector2 and [0.0, 1.0, 2.0].all(func(k: float) -> bool: return rangs.has(Vector2(k, 0.0))),
		"une touffe qui s'éloigne perd un rectangle, puis deux")
	var legere: Dictionary = lande.reglages["herbe_legere"]
	_verifier(Catalogue.systeme_actif("herbe_legere") and is_equal_approx(matiere.get_shader_parameter("part_retiree"), legere["part_retiree"])
		and matiere.get_shader_parameter("eclaircie").x >= 10.0, "l'herbe est allégée au loin, pas près de la vue")
	lande.alleger(false)
	_verifier(matiere.get_shader_parameter("part_retiree") == 0.0
		and is_equal_approx(matiere.get_shader_parameter("allegee").x, lande.reglages["herbe"]["allegee"][0]), "et revient comme avant en pleine partie")
	lande.alleger(true)
	var avant: Vector3 = matiere.get_shader_parameter("oeil")
	carte.get_node("Player").global_position += Vector3(0.0, 0.0, 12.0)
	for i in 10:
		await physics_frame
	_verifier(avant.distance_to(matiere.get_shader_parameter("oeil")) > 5.0, "le tapis d'herbe suit la vue")

	_verifier(carte.scene_file_path == Cartes.CARTES["essai"]["scene"], "le nœud SolLande de la carte d'essai est là")
	_verifier(sol.material_override.get_shader_parameter("vert_gris") == matiere.get_shader_parameter("vert_gris")
		and matiere.get_shader_parameter("vert_gris") is Vector3, "au-delà du tapis, le sol a les teintes de l'herbe")
	var texte := SolLande.SOL.code
	_verifier(lande.reglages["sol"].keys().all(func(cle: String) -> bool: return RegEx.create_from_string("uniform \\w+ %s\\b" % cle).search(texte) != null),
		"chaque réglage du sol existe dans son dessin")
	_verifier(RegEx.create_from_string("texture\\((sol_a|sol_b|terre|roche|relief_a|relief_r)\\b").search(texte) == null,
		"les images répétées du sol passent toutes par les plaques, qui cassent les carreaux")
	_verifier(sol.material_override.get_shader_parameter("roche") is Texture2D, "la roche des montagnes vient d'un autre dossier")

	print("\n-- Ni herbe ni touffe là où il n'en faut pas --")
	var zone: Array = lande.reglages["zone"]
	var masque: Image = load("res://assets/nature/masque.png").get_image()
	if masque.is_compressed():
		masque.decompress()
	for lieu: Array in [["la cour du château", 90.0, 0.0], ["le lac", 100.0, -105.0], ["le chemin du lac", 72.0, -58.0]]:
		_verifier(masque.get_pixel(int(lieu[1] - zone[0]), int(lieu[2] - zone[1])).g < 0.05, "pas d'herbe : " + lieu[0])

	print("\n-- L'eau --")
	var eau: MeshInstance3D = carte.get_node("Terrain/Eau")
	var surface: ShaderMaterial = eau.material_override
	_verifier(surface.shader == SolLande.EAU and surface.get_shader_parameter("hauteurs") is Texture2D,
		"rides de vent, et profondeur lue dans le relief")
	_verifier(is_equal_approx(eau.global_position.y + eau.mesh.get_aabb().position.y, float(lande.reglages["sol"]["niveau_eau"])),
		"la berge mouillée suit la hauteur de l'eau, inchangée")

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

	print("\n-- Une carte décrite par des données --")
	_poser_sur_un_monde()

	for autre: String in ["jeu", "jeanzantest"]:
		print("\n-- Carte « %s » --" % autre)
		carte = await _ouvrir(autre)
		var absent := carte.get_node_or_null("Essais/SolLande")
		_verifier(not Catalogue.systeme_actif(SolLande.SYSTEME) and (absent == null or absent.herbe == null)
			and carte.get_node("Terrain/Sol/Mesh").material_override == null, "le sol d'avant, sans touffe")
		_verifier(carte.get_node("Terrain/Eau").material_override.shader != SolLande.EAU, "l'eau d'avant")
	print("\nRESUME : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _poser_sur_un_monde() -> void:
	var monde := Node3D.new()
	var terrain := FauxTerrain.new()
	terrain.name = "Terrain"
	var hauteurs_du_monde := PackedFloat32Array()
	for i in terrain.relief.cote * terrain.relief.cote:
		hauteurs_du_monde.append(i * 0.5)
	terrain.relief.hauteurs = hauteurs_du_monde
	terrain.matiere.shader = SolLande.SOL
	var matieres := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	terrain.matiere.set_shader_parameter("masque", matieres)
	terrain.matiere.set_shader_parameter("speciale_taille", 9.0)
	terrain.matiere.set_shader_parameter("roche", matieres)
	terrain.matiere.set_shader_parameter("roche_taille", 11.0)
	terrain.matiere.set_shader_parameter("roche_teinte", Vector4(0.4, 0.42, 0.46, 0.4))
	var eau := MeshInstance3D.new()
	eau.name = "Eau"
	eau.mesh = PlaneMesh.new()
	eau.position.y = 3.0
	terrain.add_child(eau)
	monde.add_child(terrain)
	var lande := SolLande.new()
	lande.carte = ^".."
	monde.add_child(lande)
	root.add_child(monde)
	var sol := terrain.habit as ShaderMaterial
	_verifier(sol != null and sol.shader == SolLande.SOL and sol.get_shader_parameter("monde_de_donnees") == true
		and sol.get_shader_parameter("masque") == matieres, "le sol prend l'image des matières du monde")
	_verifier(is_equal_approx(sol.get_shader_parameter("speciale_taille"), 9.0), "et sa neige")
	_verifier(sol.get_shader_parameter("roche") == matieres and is_equal_approx(sol.get_shader_parameter("tailles").w, 11.0)
		and sol.get_shader_parameter("reglage_r") == Vector4(0.4, 0.42, 0.46, 0.4), "et la roche de ses montagnes, à sa taille et à sa teinte")
	_verifier(sol.get_shader_parameter("zone") == Vector4(-6.0, 10.0, 32.0, 32.0), "à sa place et à sa taille")
	_verifier(is_equal_approx(sol.get_shader_parameter("niveau_eau"), 3.0), "la berge suit le niveau de son eau")
	var matiere: ShaderMaterial = lande.herbe.material_override
	var hauteurs: Image = matiere.get_shader_parameter("hauteurs").get_image()
	_verifier(hauteurs.get_size() == Vector2i(9, 9) and is_equal_approx(hauteurs.get_pixel(2, 1).r, 5.5)
		and matiere.get_shader_parameter("zone_relief") == Vector4(-8.0, 8.0, 36.0, 36.0), "l'herbe pousse sur son relief")
	_verifier(eau.material_override.shader == SolLande.EAU and eau.material_override.get_shader_parameter("par_couleur") == true,
		"l'eau lit la profondeur et le courant dans son maillage")
	root.remove_child(monde)
	_verifier(terrain.habit == terrain.matiere and eau.material_override == null, "la carte s'en va : le sol et l'eau rendent leur matière")
	monde.free()
