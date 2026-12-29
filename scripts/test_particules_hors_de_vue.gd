extends SceneTree
## =============================================================================
## test_particules_hors_de_vue.gd — Les feux que personne ne voit sont cachés
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_particules_hors_de_vue.gd
## Sans écran, le moteur ne dit pas qui est à l'image : le test le dit à sa place.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> Node:
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await create_timer(1.5).timeout
	return current_scene.get_node_or_null("ParticulesHorsDeVue")


func _lancer() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		_verifier(await _ouvrir(carte) == null, "%s : le système n'y est pas" % Cartes.CARTES[carte]["nom"])
	var systeme := await _ouvrir("essai")
	_verifier(systeme != null and systeme._feux.is_empty(), "carte d'essai : il est là, et ne touche à rien sans écran")
	if systeme != null:
		await _guetter(systeme)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _guetter(systeme: Node) -> void:
	await systeme.guetter()
	systeme.set_process(false)  # « à l'image » vient du test
	var feux: Array = systeme._feux
	_verifier(feux.size() > 5, "%d feux guettés" % feux.size())
	_verifier(feux.all(func(f: Array) -> bool: return not f[0].one_shot and not systeme._porte_par_quelqu_un(f[0])),
		"aucun effet d'un instant, aucun feu porté par quelqu'un")
	var proche: Array = feux.filter(func(f: Array) -> bool: return is_finite(f[2]))[0]
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.global_position = proche[0].global_position + Vector3(0.0, 1.0, 10.0)
	camera.make_current()
	proche[1].screen_exited.emit()
	_verifier(not proche[0].visible, "hors de l'image : caché")
	proche[1].screen_entered.emit()
	_verifier(proche[0].visible and proche[0].emitting, "de retour à l'image : il brûle")
	camera.global_position = proche[0].global_position + Vector3(0.0, 1.0, proche[2] + 5.0)
	proche[1].screen_entered.emit()
	_verifier(not proche[0].visible, "à l'image mais trop loin pour être dessiné : caché")
	systeme.free()
	_verifier(proche[0].visible, "le système parti, il est rendu")
