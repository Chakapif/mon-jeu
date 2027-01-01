extends SceneTree
## =============================================================================
## test_prechauffage_matieres.gd — Chaque matière une seule fois, et jamais un écran de chargement sans fin
## =============================================================================
##   godot --headless --path . -s res://scripts/test_prechauffage_matieres.gd
## Ce que la préparation ramasse, dans quel ordre, et ce qu'elle ne refait pas. Puis une préparation qui ne finit
## jamais : le jeu doit s'ouvrir quand même. Le dessin lui-même se mesure avec un écran (outils/fluidite/arrets.gd).

const Matieres := preload("res://scripts/prechauffage_matieres.gd")

var _echecs := 0


# L'écran de chargement, avec une préparation arrêtée en route, comme par une erreur de script.
class SansFin extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		pass

	func _lancer_les_effets() -> void:
		pass


# Une erreur au milieu : Godot rend la main, mais la caméra à part et ses lampes sont encore là.
class EnErreur extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		pass

	func _lancer_les_effets() -> void:
		Effets.Matieres._coin(get_tree().current_scene, pivot)
		await get_tree().process_frame
		_effets_prets = true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("  [OK] " if ok else "  [ECHEC] ") + texte)
	_echecs += int(not ok)


func _maille(scene: Node, matiere: Material, x: float, visible := true) -> void:
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	m.material_override = matiere
	m.visible = visible
	scene.add_child(m)
	m.position.x = x


func _lancer() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.make_current()
	var rouge := StandardMaterial3D.new()
	rouge.albedo_color = Color.RED
	var bleu := StandardMaterial3D.new()
	bleu.albedo_color = Color.BLUE
	var verre := StandardMaterial3D.new()
	verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	verre.next_pass = ShaderMaterial.new()
	(verre.next_pass as ShaderMaterial).shader = Shader.new()
	(verre.next_pass as ShaderMaterial).shader.code = "shader_type spatial;"
	_maille(scene, rouge, 50.0)
	_maille(scene, bleu, 5.0)
	_maille(scene, verre, 20.0, false)
	var foule := MultiMeshInstance3D.new()
	foule.multimesh = MultiMesh.new()
	foule.multimesh.mesh = QuadMesh.new()
	foule.material_override = rouge
	scene.add_child(foule)
	foule.position.x = 80.0
	await process_frame
	var trouvees := Matieres.ramasser(scene, Vector3.ZERO)
	_verifier(trouvees.size() == 4, "deux couleurs du même genre comptent une fois ; le verre caché, sa deuxième couche et la foule aussi (%d)" % trouvees.size())
	_verifier(trouvees.size() == 4 and is_equal_approx(trouvees[0]["loin"], 5.0) and trouvees[3]["en_nombre"], "la sorte la plus proche d'abord, la foule au bout en dernier")
	var dites := []
	await Matieres.preparer(self, camera, func(_texte: String, part: float) -> void: dites.append(part))
	_verifier(dites.size() == 2 and dites[0] < dites[1], "la barre avance (%s)" % [dites])
	await process_frame
	_verifier(get_root().get_camera_3d() == camera and not scene.has_node("PrechauffageMatieres"), "la caméra du jeu est rendue, rien ne reste")
	_verifier(Matieres.ramasser(scene, Vector3.ZERO).is_empty(), "la carte rouverte ne refait rien")
	var ecran := SansFin.new()
	ecran.pivot = camera
	scene.add_child(ecran)
	var images := Engine.get_process_frames()
	await ecran._preparer_les_effets()
	images = Engine.get_process_frames() - images
	_verifier(images <= ecran.SANS_NOUVELLE + 5, "une préparation arrêtée en route n'empêche pas de jouer (%d images d'attente)" % images)
	var casse := EnErreur.new()
	casse.pivot = camera
	scene.add_child(casse)
	await casse._preparer_les_effets()
	await process_frame
	_verifier(root.get_camera_3d() == camera and not scene.has_node("PrechauffageMatieres"), "après une erreur, le joueur retrouve sa caméra et rien ne reste")
	print("=== PRÉCHAUFFAGE DES MATIÈRES : %s ===" % ("OK" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
