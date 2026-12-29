extends Node
## =============================================================================
## secousse_camera.gd — Un seul tremblement de l'écran à la fois
## =============================================================================
## Posé par impact_dynamique.gd (système « combats_dynamiques »). Le plus fort
## l'emporte : dix coups ensemble ne secouent pas dix fois plus. Godot n'a pas de
## secousse toute faite, mais il fournit le bruit (FastNoiseLite) et le décalage de
## la caméra : ni sa place ni son angle ne changent.

const GROUPE := "secousse_camera"

## Choisi dans le panneau F1, pour toutes les secousses : 0, aucune.
static var force_choisie := 1.0

var force := 0.0   ## mètres, au plus fort de la secousse en cours

var _reste := 0.0
var _temps := 0.0
var _bruit := FastNoiseLite.new()
var _camera: Camera3D


## Secoue l'écran de [param metres]. Faux : personne ici ne s'en occupe.
static func secouer(arbre: SceneTree, metres: float) -> bool:
	var secousse := arbre.get_first_node_in_group(GROUPE)
	if secousse == null:
		return false
	secousse.lancer(metres * force_choisie)
	return true


func _ready() -> void:
	add_to_group(GROUPE)
	_bruit.frequency = 1.0
	set_process(false)


func lancer(metres: float) -> void:
	if metres <= force * _part():
		return
	force = metres
	_reste = _duree()
	set_process(true)


func _duree() -> float:
	return Catalogue.reglages_combats()["secousse"]["duree_s"]


# Vive au début, puis elle s'éteint.
func _part() -> float:
	var part := clampf(_reste / maxf(_duree(), 0.01), 0.0, 1.0)
	return part * part


func _process(delta: float) -> void:
	_temps += delta
	_reste -= delta
	if not is_instance_valid(_camera) or not _camera.current:
		_camera = get_viewport().get_camera_3d()
	if _camera == null:
		return
	var ampleur := force * _part()
	var ou := _temps * float(Catalogue.reglages_combats()["secousse"]["par_s"])
	# Ce bruit reste entre -0,5 et 0,5 presque tout le temps.
	_camera.h_offset = ampleur * clampf(_bruit.get_noise_2d(ou, 0.0) * 2.0, -1.0, 1.0)
	_camera.v_offset = ampleur * clampf(_bruit.get_noise_2d(ou, 100.0) * 2.0, -1.0, 1.0)
	if _reste <= 0.0:
		force = 0.0
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		set_process(false)
