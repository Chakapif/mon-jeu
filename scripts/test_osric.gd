extends SceneTree
## =============================================================================
## test_osric.gd — Osric, le vieux roi, assis sur son trône dans la grande salle
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_osric.gd
## Sur la carte d'essai : un seul Osric, dans la grande salle de la Forteresse du Nord ; son
## modèle (assets/osric/osric.glb) avec ses os ; le geste « assis » joué : les cuisses à plat,
## les tibias droits, le bassin à 10 cm au-dessus de l'assise ; il regarde vers la porte (+z de la
## salle). Le journal dit qu'il est posé. Puis l'histoire sait « fait:osric_debout » : il se
## lève, la tête à hauteur d'homme, et le journal le dit. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 120:
		await physics_frame
	var tous := get_nodes_in_group(&"osric")
	_verifier(tous.size() == 1, "un seul Osric sur la carte d'essai (%d)" % tous.size())
	if tous.is_empty():
		_finir()
		return
	var osric = tous[0]
	_verifier(osric.get_parent().name == "Habillage" and osric.get_parent().scene_file_path == "res://scenes/chateau_nord/grande_salle.tscn",
		"dans la grande salle : %s" % osric.get_path())
	_verifier(osric.modele != null and osric.modele.scene_file_path == "res://assets/osric/osric.glb", "son modèle, osric.glb")
	var squelette := osric.find_children("*", "Skeleton3D", true, false)
	_verifier(squelette.size() == 1, "ses os")
	_verifier(osric.lecteur != null and osric.lecteur.current_animation == "assis", "le geste « assis » joué (%s)" % (osric.lecteur.current_animation if osric.lecteur else "aucun"))
	if squelette.size() == 1:
		var s: Skeleton3D = squelette[0]
		var os := func(nom: String) -> Vector3: return s.global_transform * s.get_bone_global_pose(s.find_bone(nom)).origin
		for c in [".l", ".r"]:
			var hanche: Vector3 = os.call("upperleg" + c)
			var genou: Vector3 = os.call("lowerleg" + c)
			var cheville: Vector3 = os.call("foot" + c)
			var cuisse := genou - hanche
			var tibia := cheville - genou
			_verifier(absf(cuisse.normalized().y) < 0.25, "cuisse%s à plat (%.2f)" % [c, cuisse.normalized().y])
			_verifier(tibia.normalized().y < -0.9, "tibia%s droit (%.2f)" % [c, tibia.normalized().y])
			_verifier(osric.global_basis.z.dot(cuisse) > 0.25, "genou%s vers la porte" % c)
			_verifier(absf(osric.to_local(hanche).y - 0.10) < 0.03, "hanche%s à %.2f m au-dessus de l'assise" % [c, osric.to_local(hanche).y])
		var tete: Vector3 = os.call("head")
		_verifier(osric.to_local(tete).y > 0.6, "assis droit, la tête à %.2f m au-dessus de l'assise" % osric.to_local(tete).y)
	var pose := _lignes.filter(func(l: String) -> bool: return l.begins_with("[osric] posé"))
	_verifier(pose.size() == 1, "au journal : %s" % (pose[0] if pose.size() > 0 else "rien"))
	# La quête 11 : Roland mort, il se lève.
	root.get_node("Joueur").histoire.noter("fait:osric_debout")
	for i in 10:
		await physics_frame
	_verifier(osric.geste == "debout" and osric.lecteur.current_animation == "debout", "fait:osric_debout : il est debout (%s)" % osric.lecteur.current_animation)
	if squelette.size() == 1:
		var s: Skeleton3D = squelette[0]
		var tete := s.global_transform * s.get_bone_global_pose(s.find_bone("head")).origin
		_verifier(osric.to_local(tete).y > 1.4, "debout, la tête à %.2f m du sol" % osric.to_local(tete).y)
	var leve := _lignes.filter(func(l: String) -> bool: return l.begins_with("[osric] se lève"))
	_verifier(leve.size() == 1, "au journal : %s" % (leve[0] if leve.size() > 0 else "rien"))
	_finir()


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
