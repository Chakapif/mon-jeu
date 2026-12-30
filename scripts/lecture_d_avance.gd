extends Node
## =============================================================================
## lecture_d_avance.gd — Lire avant le combat ce que le combat lira
## =============================================================================
## Un son, une image, un effet est lu sur le disque la première fois qu'on en a besoin, et
## tout le jeu l'attend : au premier coup porté, puis à la première mort. Ici, Godot les lit
## dans d'autres fils (ResourceLoader.load_threaded_request), quelques-uns à la fois, une fois
## la carte affichée. Le jeu les trouve ensuite en mémoire.
##
## Deux listes : tous les bruitages de sons.json, et scripts/chargements/combat.json, écrite
## par outils/lister_combat.gd. Un fichier absent de la liste est lu comme avant ; un fichier
## disparu est sauté.
## Système « lecture_d_avance », posé par player.gd.

const SYSTEME := "lecture_d_avance"
const NOM := "LectureDAvance"
const LISTE := "res://scripts/chargements/combat.json"
const A_LA_FOIS := 3
const HORS_BRUITAGES := ["Musique", "Ambiance"]  # longs, et déjà lus par leurs boucles

## Gardés d'une carte à l'autre : relire les mêmes ne servirait à rien.
static var _gardes := {}  # chemin -> Resource

var _a_lire: PackedStringArray = []
var _en_cours: PackedStringArray = []
var _lus := 0
var _debut := 0
var _sons: Node


static func poser(heros: Node) -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	var lecture: Node = new()
	lecture.name = NOM
	heros.add_child(lecture)


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_sons = get_node_or_null("/root/Sons")
	_a_lire = a_lire(_sons.evenements if _sons != null else {})


## Ce qui reste à lire, sans doublon : les bruitages de [param evenements], puis la liste.
static func a_lire(evenements: Dictionary) -> PackedStringArray:
	var chemins := {}
	for fiche: Dictionary in evenements.values():
		if not fiche.get("bus", "") in HORS_BRUITAGES:
			for chemin: String in fiche.get("fichiers", []):
				chemins[chemin] = true
	var liste: Variant = JSON.parse_string(FileAccess.get_file_as_string(LISTE)) if FileAccess.file_exists(LISTE) else null
	if liste is Dictionary:
		for chemin: String in liste["fichiers"]:
			chemins[chemin] = true
	return PackedStringArray(chemins.keys().filter(func(c: String) -> bool:
		return not _gardes.has(c) and ResourceLoader.exists(c)))


func _process(_delta: float) -> void:
	# L'écran de chargement d'abord : ici, rien ne presse.
	if _debut == 0:
		if get_tree().get_first_node_in_group("prechauffage") != null:
			return
		_debut = Time.get_ticks_msec()
	for chemin in _en_cours.duplicate():
		var etat := ResourceLoader.load_threaded_get_status(chemin)
		if etat == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_en_cours.remove_at(_en_cours.find(chemin))
		if etat == ResourceLoader.THREAD_LOAD_LOADED:
			_garder(chemin, ResourceLoader.load_threaded_get(chemin))
	while _en_cours.size() < A_LA_FOIS and not _a_lire.is_empty():
		var chemin := _a_lire[0]
		_a_lire.remove_at(0)
		if ResourceLoader.load_threaded_request(chemin) == OK:
			_en_cours.append(chemin)
	if _a_lire.is_empty() and _en_cours.is_empty():
		get_node("/root/Debug").noter("disque", "lus d'avance, en tâche de fond : %d fichiers en %.1f s" % [
			_lus, (Time.get_ticks_msec() - _debut) / 1000.0])
		set_process(false)


func _garder(chemin: String, fichier: Resource) -> void:
	_gardes[chemin] = fichier
	_lus += 1
	if fichier is AudioStream and _sons != null:
		_sons.enregistrer_flux(chemin, fichier)


# La carte se ferme pendant une lecture : Godot veut qu'on la reprenne.
func _exit_tree() -> void:
	for chemin in _en_cours:
		_gardes[chemin] = ResourceLoader.load_threaded_get(chemin)
	_en_cours.clear()
