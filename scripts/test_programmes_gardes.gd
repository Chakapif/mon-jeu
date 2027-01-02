extends SceneTree
## =============================================================================
## test_programmes_gardes.gd — Une carte quittée laisse ses programmes, pas ses images
## =============================================================================
##   godot --headless --path . -s res://scripts/test_programmes_gardes.gd
## Le temps gagné et les regards sautés se voient avec un écran (outils/fluidite).

const Gardes := preload("res://scripts/matieres/programmes_gardes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _maille(scene: Node, matiere: Material, visible := true) -> void:
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	m.material_override = matiere
	m.visible = visible
	scene.add_child(m)


func _lancer() -> void:
	print("=== Les programmes gardés ===")
	var carte := Node3D.new()
	carte.scene_file_path = "res://scenes/une_carte.tscn"
	root.add_child(carte)
	var image := PlaceholderTexture2D.new()
	var temoin: WeakRef = weakref(image)
	var rouge := StandardMaterial3D.new()
	rouge.albedo_color = Color.RED
	rouge.albedo_texture = image
	var bleu := StandardMaterial3D.new()
	bleu.albedo_color = Color.BLUE
	var verre := StandardMaterial3D.new()
	verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var a_nous := ShaderMaterial.new()
	a_nous.shader = Shader.new()
	a_nous.shader.code = "shader_type spatial;"
	verre.next_pass = a_nous
	var shader: WeakRef = weakref(a_nous.shader)
	_maille(carte, rouge)
	_maille(carte, bleu)
	_maille(carte, verre, false)
	_verifier(not Gardes.prete(carte.scene_file_path), "une carte jamais ouverte n'est pas prête")
	_verifier(Gardes.noter_prete(carte) == 3, "deux couleurs du même genre, un seul programme ; le verre caché et sa deuxième couche aussi (%d)" % Gardes.combien())
	_verifier(Gardes.retenir(carte) == 0, "regardée deux fois, rien de neuf")
	carte.free()
	image = null
	rouge = null
	bleu = null
	verre = null
	a_nous = null
	await process_frame
	_verifier(temoin.get_ref() == null, "la carte partie, ses images sont rendues")
	_verifier(shader.get_ref() != null, "mais ses programmes restent")
	_verifier(Gardes.prete("res://scenes/une_carte.tscn") and not Gardes.prete("res://scenes/une_autre.tscn"), "elle se rouvrira sans se préparer ; une autre, non")
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
