extends SceneTree
## =============================================================================
## test_prechauffage_matieres.gd — Chaque matière une seule fois, et jamais un écran de chargement sans fin
## =============================================================================
##   godot --headless --path . -s res://scripts/test_prechauffage_matieres.gd
## Ce que la préparation ramasse, dans quel ordre, et ce qu'elle ne refait pas. Puis une préparation qui ne finit
## jamais : le jeu doit s'ouvrir quand même. Le dessin lui-même se mesure avec un écran (outils/fluidite/arrets.gd).

const Matieres := preload("res://scripts/prechauffage_matieres.gd")
const EnJeu := preload("res://scripts/matieres_en_jeu.gd")

var _echecs := 0


# L'écran de chargement, avec une préparation arrêtée en route, comme par une erreur de script.
class SansFin extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		pass

	func _lancer_les_matieres() -> void:
		pass


# Une erreur au milieu : Godot rend la main, mais la caméra à part et ses lampes sont encore là.
class EnErreur extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		pass

	func _lancer_les_matieres() -> void:
		Matieres._coin(get_tree().current_scene, pivot)
		await get_tree().process_frame
		_matieres_pretes = true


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


# Une machine lente : chaque image dure 30 ms, et il y a bien plus de matières que de temps.
func _tenir_le_temps(scene: Node3D, camera: Camera3D) -> void:
	for i in 400:
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = "shader_type spatial; // %d" % i
		_maille(scene, m, i)
	var lent := func() -> void: OS.delay_msec(30)
	process_frame.connect(lent)
	var avant: int = Matieres.plafond_ms
	Matieres.plafond_ms = 600
	var debut := Time.get_ticks_msec()
	await Matieres.preparer(self, camera)
	var duree := Time.get_ticks_msec() - debut
	process_frame.disconnect(lent)
	Matieres.plafond_ms = avant
	_verifier(duree <= 700, "le temps est tenu à l'horloge sur une machine lente : %d ms pour 600" % duree)
	_verifier(not Matieres.ramasser(scene, Vector3.ZERO).is_empty(), "et le reste n'est pas compté comme fait")


# Un fichier écrit dans la réserve de Godot pendant la partie.
func _compter_en_jeu(scene: Node3D) -> void:
	var avant: String = EnJeu.dossier
	EnJeu.dossier = "user://essai_des_matieres"
	DirAccess.make_dir_recursive_absolute("user://essai_des_matieres/base")
	FileAccess.open("user://essai_des_matieres/base/ancienne.cache", FileAccess.WRITE).store_8(1)
	var guetteur := EnJeu.poser(self)
	while guetteur._premier:
		await process_frame
	FileAccess.open("user://essai_des_matieres/base/nouvelle.cache", FileAccess.WRITE).store_8(1)
	OS.delay_msec(150)  # l'image longue
	var fin := Time.get_ticks_msec() + 4000
	while guetteur.total == 0 and Time.get_ticks_msec() < fin:
		await process_frame
	_verifier(guetteur.total == 1, "une matière fabriquée en pleine partie est comptée (%d)" % guetteur.total)
	scene.remove_child(guetteur)
	guetteur.free()
	EnJeu.dossier = avant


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
	var monte := dites.size() >= 2
	for i in range(1, dites.size()):
		monte = monte and dites[i] >= dites[i - 1]
	_verifier(monte and dites[-1] > dites[0], "la barre avance, sans reculer (%s)" % [dites])
	await process_frame
	_verifier(get_root().get_camera_3d() == camera and not scene.has_node("PrechauffageMatieres"), "la caméra du jeu est rendue, rien ne reste")
	_verifier(Matieres.ramasser(scene, Vector3.ZERO).is_empty(), "la carte rouverte ne refait rien")
	await _tenir_le_temps(scene, camera)
	await _compter_en_jeu(scene)
	var ecran := SansFin.new()
	ecran.pivot = camera
	scene.add_child(ecran)
	var images := Engine.get_process_frames()
	await ecran._preparer_les_matieres()
	images = Engine.get_process_frames() - images
	_verifier(images <= ecran.SANS_NOUVELLE + 5, "une préparation arrêtée en route n'empêche pas de jouer (%d images d'attente)" % images)
	var casse := EnErreur.new()
	casse.pivot = camera
	scene.add_child(casse)
	await casse._preparer_les_matieres()
	await process_frame
	_verifier(root.get_camera_3d() == camera and not scene.has_node("PrechauffageMatieres"), "après une erreur, le joueur retrouve sa caméra et rien ne reste")
	print("=== PRÉCHAUFFAGE DES MATIÈRES : %s ===" % ("OK" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
