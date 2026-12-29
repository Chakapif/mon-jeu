extends SceneTree
## =============================================================================
## test_effets_prepares.gd — Ce qui paraîtra est dessiné d'avance, et rien n'en reste
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_prepares.gd
## Sans écran, prechauffage.gd s'efface aussitôt : le test appelle lui-même la préparation.

const Cartes := preload("res://scripts/cartes.gd")
const Effets := preload("res://scripts/prechauffage_effets.gd")
const Oreille := preload("res://scripts/test_pouvoirs.gd").Oreille

var _echecs := 0
var _oreille := Oreille.new()
var _chocs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _lancer() -> void:
	OS.add_logger(_oreille)
	node_added.connect(func(n: Node) -> void: _chocs += int(n.scene_file_path == Effets.CHOC.resource_path))
	for carte: String in ["jeu", "jeanzantest", "essai"]:
		print("\n=== %s ===" % Cartes.CARTES[carte]["nom"])
		await _ouvrir(carte)
		if carte == "essai":
			await _preparer()
		else:
			_verifier(not Catalogue.systeme_actif(Effets.SYSTEME) and _deja_prets().is_empty(), "système éteint, rien n'est préparé d'avance")
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	for i in 5:
		await process_frame


func _deja_prets() -> Array:
	return get_nodes_in_group("evenement_manche").filter(func(e: Node) -> bool: return e._prechauffage != null)


func _preparer() -> void:
	_verifier(Catalogue.systeme_actif(Effets.SYSTEME), "système allumé")
	var pivot: Node3D = current_scene.get_node("Player/CameraPivot")
	var cap := pivot.rotation.y
	var camera := root.get_viewport().get_camera_3d()
	var air := camera.environment
	_chocs = 0
	var decor := current_scene.find_children("*", "GeometryInstance3D", true, false)
	var calques := decor.map(func(d: GeometryInstance3D) -> Array: return [d.layers, d.extra_cull_margin])
	var soleils := current_scene.find_children("*", "DirectionalLight3D", true, false)
	var ombres := soleils.map(func(s: DirectionalLight3D) -> int: return s.shadow_caster_mask)
	var parts: Array[float] = []
	Effets.deja_fait = false
	await Effets.preparer(camera, func(part: float) -> void: parts.append(part))
	_verifier(parts.size() > 10 and is_equal_approx(parts[-1], 1.0), "la barre avance par petits pas, jusqu'au bout (%d)" % parts.size())
	var changes := 0
	for i in decor.size():
		if is_instance_valid(decor[i]) and [decor[i].layers, decor[i].extra_cull_margin] != calques[i]:
			changes += 1
	_verifier(changes == 0, "le décor se dessine comme avant (%d dessins, %d changés)" % [decor.size(), changes])
	_verifier(soleils.map(func(s: DirectionalLight3D) -> int: return s.shadow_caster_mask) == ombres, "et les soleils ont leurs ombres")
	_verifier(_deja_prets().size() == 1, "la vague 10 est préparée")
	_verifier(_chocs == 4, "une zone par gardien (%d)" % _chocs)
	for i in 3:
		await process_frame
	var restes := current_scene.get_children().filter(func(n: Node) -> bool: return n.scene_file_path == Effets.CHOC.resource_path)
	_verifier(restes.is_empty(), "les zones d'essai sont parties (%d restent)" % restes.size())
	_verifier(is_equal_approx(pivot.rotation.y, cap) and camera.environment == air, "la caméra regarde où elle regardait, avec le même air")
	var evenement: Node = _deja_prets()[0]
	var avant: Node = evenement._prechauffage
	evenement._prechauffer()
	_verifier(evenement._prechauffage == avant, "la vague 10 ne refait pas ce travail")
