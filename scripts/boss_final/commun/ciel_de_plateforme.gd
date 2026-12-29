extends Node
## =============================================================================
## ciel_de_plateforme.gd — Une plateforme prête son ciel et sa lumière, puis les rend
## =============================================================================
## poser() met un environnement sur la caméra des héros, éteint le soleil de la carte et
## raccourcit la vue : la carte, 700 m plus bas, n'est plus dessinée. rendre() remet tout
## comme avant ; c'est fait tout seul si la plateforme disparaît.

var _cameras := {}   # caméra -> [environnement, distance de vue] d'avant
var _soleils: Array[DirectionalLight3D] = []


## [param joueurs] : les héros. [param astre] : la lumière d'ici, qui reste allumée.
func poser(joueurs: Array, environnement: Environment, astre: DirectionalLight3D, vue_m: float) -> void:
	for joueur in joueurs:
		if not is_instance_valid(joueur) or not "camera_rig" in joueur or joueur.camera_rig == null:
			continue
		var camera := joueur.camera_rig.spring_arm.get_node("Camera3D") as Camera3D
		if not _cameras.has(camera):
			_cameras[camera] = [camera.environment, camera.far]
		camera.environment = environnement
		camera.far = vue_m
	for soleil: DirectionalLight3D in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if soleil != astre and soleil.visible and not soleil in _soleils:
			soleil.visible = false
			_soleils.append(soleil)
	_noter("ciel de la plateforme posé : %d caméra(s), %d soleil(s) éteint(s), vue à %d m" % [_cameras.size(), _soleils.size(), roundi(vue_m)])


func rendre() -> void:
	if not _cameras.is_empty() or not _soleils.is_empty():
		_noter("ciel de la carte rendu : %d caméra(s), %d soleil(s) rallumé(s)" % [_cameras.size(), _soleils.size()])
	for camera in _cameras:
		if is_instance_valid(camera):
			camera.environment = _cameras[camera][0]
			camera.far = _cameras[camera][1]
	_cameras.clear()
	for soleil in _soleils:
		if is_instance_valid(soleil):
			soleil.visible = true
	_soleils.clear()


func _exit_tree() -> void:
	rendre()


# Au journal de partie (README_debug.md).
func _noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug") if is_inside_tree() else null
	if debug != null:
		debug.noter("boss_final", message)
