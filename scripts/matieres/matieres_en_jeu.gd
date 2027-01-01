extends Node
## =============================================================================
## matieres_en_jeu.gd — Au journal : chaque matière que Godot fabrique encore en pleine partie
## =============================================================================
## Posé par prechauffage.gd quand l'écran de chargement s'en va. Godot écrit sur le disque chaque matière qu'il fabrique
## ou refabrique : on regarde la date de ces fichiers, dans un autre fil, après une image longue et de temps en temps.
##   [matieres] fabriquées en pleine partie : 3 au moins, pire image depuis le dernier regard 812 ms ; 14 depuis le chargement
## Les dates sont à la seconde : deux fabrications de la même matière dans la même seconde comptent pour une.

const LONG_MS := 100
const APRES_UNE_LONGUE_MS := 1000
const DE_TEMPS_EN_TEMPS_MS := 15000

## La réserve de Godot pour notre moteur de rendu. Un test met la sienne.
static var dossier := "user://shader_cache/SceneShaderGLES3"

var total := 0
var _connues := {}   # fichier -> date
var _lues := {}      # rempli par l'autre fil, lu ici quand il a fini
var _tache := -1
var _premier := true
var _dernier_regard := 0
var _derniere_image := 0
var _pire := 0
var _pire_regardee := 0


static func poser(arbre: SceneTree) -> Node:
	var guetteur := new()
	arbre.current_scene.add_child(guetteur)
	return guetteur


func _init() -> void:
	name = "MatieresEnJeu"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_derniere_image = Time.get_ticks_msec()
	_regarder()


func _process(_delta: float) -> void:
	var ici := Time.get_ticks_msec()
	_pire = maxi(_pire, ici - _derniere_image)
	_derniere_image = ici
	if _tache >= 0:
		if WorkerThreadPool.is_task_completed(_tache):
			_finir_la_lecture()
	elif ici - _dernier_regard > (APRES_UNE_LONGUE_MS if _pire > LONG_MS else DE_TEMPS_EN_TEMPS_MS):
		_regarder()


func _exit_tree() -> void:
	if _tache >= 0:
		_finir_la_lecture()
	get_node("/root/Debug").noter("matieres", "carte quittée : %d fabriquées en pleine partie, au moins" % total)


func _regarder() -> void:
	_dernier_regard = Time.get_ticks_msec()
	_pire_regardee = _pire
	_pire = 0
	_lues = {}
	_tache = WorkerThreadPool.add_task(_lire.bind(dossier, _lues), false, "dates des matières")


static func _lire(ou: String, dans: Dictionary) -> void:
	for sorte in DirAccess.get_directories_at(ou):
		for fichier in DirAccess.get_files_at(ou.path_join(sorte)):
			var chemin := ou.path_join(sorte).path_join(fichier)
			dans[chemin] = FileAccess.get_modified_time(chemin)


func _finir_la_lecture() -> void:
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	var nouvelles := 0
	for chemin: String in _lues:
		nouvelles += int(_connues.get(chemin, -1) != _lues[chemin])
	_connues = _lues
	if _premier:
		_premier = false
		return
	if nouvelles > 0:
		total += nouvelles
		get_node("/root/Debug").noter("matieres", "fabriquées en pleine partie : %d au moins, pire image depuis le dernier regard %d ms ; %d depuis le chargement" % [
			nouvelles, _pire_regardee, total])
