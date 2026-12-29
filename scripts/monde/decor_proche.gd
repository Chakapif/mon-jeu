extends Node3D
## =============================================================================
## decor_proche.gd — Le décor d'un lieu, chargé à l'approche et retiré au loin
## =============================================================================
## Posé par poser_lieux.gd quand la fiche d'un lieu a « decor » et « charge_m ». Le fichier
## se lit en tâche de fond (ResourceLoader), la scène se fabrique dans un autre fil, et seul
## son ajout se fait pendant le jeu. Au-delà de RETRAIT fois la distance, tout s'en va.
##
## Rien ici ne doit bloquer le passage : les chemins des ennemis se calculent au lancement
## avec ce qui est posé. Ce qui bloque va dans « scene », toujours là.

enum Etat { LOIN, LECTURE, FABRICATION, POSE }

const TOUTES_LES := 0.25  # s entre deux mesures de la distance
const RETRAIT := 1.25     # on retire plus loin qu'on ne pose, pour ne pas hésiter au bord

var chemin := ""
var charge_m := 200.0
var etat := Etat.LOIN

var _scene: PackedScene
var _decor: Node3D
var _tache := -1
var _attente := 0.0
var _debut := 0


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = TOUTES_LES
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		avancer(camera.global_position)


## Une étape de plus, vu de [param oeil].
func avancer(oeil: Vector3) -> void:
	var loin := Vector2(oeil.x - global_position.x, oeil.z - global_position.z).length()
	match etat:
		Etat.LOIN:
			if loin < charge_m:
				_demander()
		Etat.LECTURE:
			_lire()
		Etat.FABRICATION:
			if WorkerThreadPool.is_task_completed(_tache):
				_poser()
		Etat.POSE:
			if loin > charge_m * RETRAIT:
				_retirer(loin)


func _demander() -> void:
	_debut = Time.get_ticks_msec()
	if ResourceLoader.load_threaded_request(chemin) != OK:
		_abandonner()
		return
	etat = Etat.LECTURE


func _lire() -> void:
	match ResourceLoader.load_threaded_get_status(chemin):
		ResourceLoader.THREAD_LOAD_LOADED:
			_scene = ResourceLoader.load_threaded_get(chemin)
			etat = Etat.FABRICATION
			_tache = WorkerThreadPool.add_task(func() -> void: _decor = _scene.instantiate())
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			pass
		_:
			_abandonner()


func _poser() -> void:
	WorkerThreadPool.wait_for_task_completion(_tache)  # déjà finie : rend sa place
	_tache = -1
	var avant := Time.get_ticks_usec()
	add_child(_decor)
	etat = Etat.POSE
	_noter("%s posé : %d ms en tâche de fond, %.1f ms pour l'ajouter" % [name,
		Time.get_ticks_msec() - _debut, (Time.get_ticks_usec() - avant) / 1000.0])


func _retirer(loin: float) -> void:
	_decor.queue_free()
	_decor = null
	_scene = null
	etat = Etat.LOIN
	_noter("%s retiré, à %.0f m" % [name, loin])


func _abandonner() -> void:
	set_process(false)
	push_error("decor_proche.gd : impossible de charger " + chemin)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("monde", message)


func _exit_tree() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
		if _decor != null and not _decor.is_inside_tree():
			_decor.free()
