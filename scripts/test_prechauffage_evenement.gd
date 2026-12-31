extends SceneTree
## =============================================================================
## test_prechauffage_evenement.gd — Un acteur parti pendant la préparation ne l'arrête pas
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_prechauffage_evenement.gd
## preparer() attend une image avant de lire ses acteurs. Une partie avancée en libère dans cette
## image : le script s'arrêtait là, et plus rien n'était dessiné d'avance. Fabriqué : la scène et ses
## deux acteurs. Code 1 si échec.

const Prechauffage := preload("res://scripts/prechauffage_evenement.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.make_current()
	var heros := Node3D.new()
	heros.add_to_group("joueur")
	scene.add_child(heros)
	var parti := _acteur(scene)
	var reste := _acteur(scene)
	var forme: Mesh = (reste.get_child(0) as MeshInstance3D).mesh
	var prechauffage := Prechauffage.new()
	scene.add_child(prechauffage)
	prechauffage.preparer([parti, reste])
	parti.free()
	for i in Prechauffage.IMAGES + 10:
		await process_frame
	_verifier(prechauffage.find_children("*", "MeshInstance3D", true, false).any(func(m: MeshInstance3D) -> bool: return m.mesh == forme),
		"un acteur parti : la forme du suivant est préparée quand même")
	_verifier(not prechauffage.visible and prechauffage.process_mode == Node.PROCESS_MODE_DISABLED, "la préparation va jusqu'au bout, puis se cache")
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _acteur(scene: Node3D) -> Node3D:
	var acteur := Node3D.new()
	var maille := MeshInstance3D.new()
	maille.mesh = BoxMesh.new()
	acteur.add_child(maille)
	scene.add_child(acteur)
	return acteur
