extends Node
## =============================================================================
## lecture_de_fond.gd — Lire d'avance les fichiers d'un lieu, sans arrêter le jeu
## =============================================================================
##     var lecture := LectureDeFond.pour(self, "sauron")
##     lecture.finie()       tout est en mémoire
##     lecture.part()        de 0 à 1, pour une barre
##     lecture.attendre()    finit tout de suite, le jeu arrêté s'il le faut
##
## Un lieu qui s'ouvre lit ses modèles et ses images d'un coup, et l'image se fige. Ici, Godot les
## lit dans d'autres fils (ResourceLoader.load_threaded_request) pendant qu'on joue. Pas un fil à
## nous : arrêté pour l'attendre, le jeu ne répondait plus, et ce fil non plus. Ce qui est lu
## reste en mémoire : la seconde fois, rien n'est relu.
##
## Jamais un script, ni une scène qui en porte, dans un autre fil : le jeu en lit aussi, et les deux
## s'attendent parfois sans fin (7 fois sur 60, 30/12). Ils se lisent dans le jeu, à la fin, un par
## image : leurs modèles et leurs images sont déjà en mémoire.
##
## La liste d'un lieu, scripts/chargements/lieux/<nom>.json, est écrite par outils/lister_lieu.gd.
## Elle peut vieillir sans rien casser : un fichier disparu est sauté, un fichier oublié est lu
## par le lieu lui-même. Une ligne au journal dit combien de temps la lecture a pris.

const DOSSIER := "res://scripts/chargements/lieux/"
const ENSEMBLE := 4  # fichiers lus en même temps
const JAMAIS_EN_FIL := ["gd", "tscn"]

static var _gardes := {}  # nom du lieu -> ses fichiers

var _nom := ""
var _reste: Array[String] = []
var _en_cours: Array[String] = []
var _dans_le_jeu: Array[String] = []  # scènes et scripts, en dernier
var _lus: Array[Resource] = []
var _total := 0
var _debut := 0


## [param en_plus] : des fichiers qui ne sont pas dans sa liste.
static func pour(parent: Node, nom: String, en_plus: Array[String] = []) -> Node:
	var lecture: Node = (load("res://scripts/lecture_de_fond.gd") as GDScript).new()
	lecture.name = "Lecture_" + nom
	lecture._nom = nom
	for chemin: String in liste(nom) + en_plus:
		(lecture._dans_le_jeu if chemin.get_extension() in JAMAIS_EN_FIL else lecture._reste).append(chemin)
	parent.add_child(lecture)
	return lecture


static func liste(nom: String) -> Array[String]:
	var fichiers: Array[String] = []
	var chemin := DOSSIER + nom + ".json"
	if FileAccess.file_exists(chemin):
		var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		if lu is Dictionary and lu.get("fichiers") is Array:
			fichiers.assign(lu["fichiers"])
	return fichiers


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # le jeu peut être en pause derrière un écran d'attente
	_total = _reste.size() + _dans_le_jeu.size()
	_debut = Time.get_ticks_msec()
	if finie():
		set_process(false)
	else:
		_demander()


func _process(_delta: float) -> void:
	for chemin in _en_cours.duplicate():
		if ResourceLoader.load_threaded_get_status(chemin) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_prendre(chemin)
	_demander()
	if not _en_cours.is_empty():
		return
	if _dans_le_jeu.is_empty():
		_conclure()
	else:
		_lire_dans_le_jeu()


func _demander() -> void:
	while _en_cours.size() < ENSEMBLE and not _reste.is_empty():
		var chemin: String = _reste.pop_front()
		if ResourceLoader.exists(chemin) and ResourceLoader.load_threaded_request(chemin) == OK:
			_en_cours.append(chemin)


# Attend ce fichier s'il n'est pas fini : Godot sait le faire sans se bloquer.
func _prendre(chemin: String) -> void:
	_en_cours.erase(chemin)
	var lu := ResourceLoader.load_threaded_get(chemin)
	if lu != null:
		_lus.append(lu)


## Ce lieu ne servira plus tout de suite : ses fichiers quittent la mémoire.
static func oublier(nom: String) -> void:
	_gardes.erase(nom)


func _lire_dans_le_jeu() -> void:
	var chemin: String = _dans_le_jeu.pop_front()
	if ResourceLoader.exists(chemin):
		_lus.append(load(chemin))


func finie() -> bool:
	return _gardes.has(_nom)


func part() -> float:
	return 1.0 if finie() or _total == 0 else float(_total - _reste.size() - _en_cours.size() - _dans_le_jeu.size()) / _total


## Finit tout de suite. Renvoie les millisecondes perdues : 0 si tout était prêt.
func attendre() -> int:
	if finie():
		return 0
	var debut := Time.get_ticks_msec()
	while not _en_cours.is_empty() or not _reste.is_empty():
		_demander()
		if not _en_cours.is_empty():
			_prendre(_en_cours[0])
	while not _dans_le_jeu.is_empty():
		_lire_dans_le_jeu()
	_conclure()
	return Time.get_ticks_msec() - debut


func _conclure() -> void:
	set_process(false)
	_gardes[_nom] = _lus
	get_node("/root/Debug").noter("lecture", "%s : %d fichiers lus en tâche de fond en %d ms" % [
		_nom, _total, Time.get_ticks_msec() - _debut])


# La carte se ferme au milieu : ce qui est demandé se reprend, sinon Godot le garde sans maître.
func _exit_tree() -> void:
	for chemin in _en_cours.duplicate():
		_prendre(chemin)
