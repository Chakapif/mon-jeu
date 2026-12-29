extends Node
## =============================================================================
## lecture_de_fond.gd — Lire d'avance les fichiers d'un lieu, sans arrêter le jeu
## =============================================================================
##     var lecture := LectureDeFond.pour(self, "sauron", ["res://scenes/….tscn"])
##     lecture.finie()       tout est en mémoire
##     lecture.part()        de 0 à 1, pour une barre
##     lecture.attendre()    finit tout de suite, le jeu arrêté s'il le faut
##
## Un lieu qui s'ouvre lit ses modèles et ses images d'un coup, et l'image se fige. Ici, un seul
## autre fil les lit un par un, à basse priorité, pendant qu'on joue. Il ne dépend pas du
## nombre d'images par seconde. Ce qui est lu reste en mémoire : la seconde fois, rien n'est relu.
##
## La liste d'un lieu, scripts/chargements/lieux/<nom>.json, est écrite par outils/lister_lieu.gd.
## Elle peut vieillir sans rien casser : un fichier disparu est sauté, un fichier oublié est lu
## par le lieu lui-même. Une ligne au journal dit combien de temps la lecture a pris.

const DOSSIER := "res://scripts/chargements/lieux/"

static var _gardes := {}  # nom du lieu -> ses fichiers

var _nom := ""
var _fichiers: Array[String] = []
var _lus: Array[Resource] = []
var _fait := 0
var _arret := false
var _fil := Thread.new()
var _debut := 0


## [param en_plus] : ce que le lieu ouvre en dernier, ses scènes et ses scripts.
static func pour(parent: Node, nom: String, en_plus: Array[String] = []) -> Node:
	var lecture: Node = (load("res://scripts/lecture_de_fond.gd") as GDScript).new()
	lecture.name = "Lecture_" + nom
	lecture._nom = nom
	lecture._fichiers = liste(nom) + en_plus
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
	process_mode = Node.PROCESS_MODE_ALWAYS  # le jeu est en pause derrière un écran d'attente
	set_process(false)
	if _gardes.has(_nom):
		return
	_debut = Time.get_ticks_msec()
	_fil.start(_lire, Thread.PRIORITY_LOW)
	set_process(true)


# Dans l'autre fil.
func _lire() -> void:
	for chemin in _fichiers:
		if _arret:
			return
		if ResourceLoader.exists(chemin):
			_lus.append(ResourceLoader.load(chemin))
		_fait += 1


func _process(_delta: float) -> void:
	if not _fil.is_alive():
		_conclure()


func finie() -> bool:
	return _gardes.has(_nom)


func part() -> float:
	return 1.0 if finie() or _fichiers.is_empty() else float(_fait) / _fichiers.size()


## Attend la fin. Renvoie les millisecondes perdues : 0 si tout était prêt.
func attendre() -> int:
	if finie():
		return 0
	var debut := Time.get_ticks_msec()
	_conclure()
	return Time.get_ticks_msec() - debut


func _conclure() -> void:
	set_process(false)
	if _fil.is_started():
		_fil.wait_to_finish()
	if _arret or finie():
		return
	_gardes[_nom] = _lus
	get_node("/root/Debug").noter("lecture", "%s : %d fichiers lus en tâche de fond en %d ms" % [
		_nom, _fichiers.size(), Time.get_ticks_msec() - _debut])


# La carte se ferme : le fil finit son fichier, pas la liste.
func _exit_tree() -> void:
	_arret = true
	if _fil.is_started():
		_fil.wait_to_finish()
