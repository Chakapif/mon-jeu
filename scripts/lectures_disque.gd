extends ResourceFormatLoader
## =============================================================================
## lectures_disque.gd — Ce que le jeu lit sur le disque pendant qu'on joue
## =============================================================================
## Un fichier est lu la première fois qu'on en a besoin, et tout le jeu l'attend : au premier
## coup porté, trois secondes le 29 décembre. Godot demande à chaque lecteur de fichiers s'il
## sait lire ce chemin ; celui-ci note l'heure et répond non, puis Godot lit comme d'habitude.
## Ce qui est déjà en mémoire, ou lu en tâche de fond, ne passe pas par ici.
##
## Posé par lenteur.gd, donc seulement avec --debug. Une image qui a lu plus de SEUIL_MS :
##   [disque] 8 fichiers lus en 2960 ms, tout le jeu a attendu : os_0.ogg 820, chop.ogg 640…
## La durée d'un fichier va jusqu'à la demande suivante, ou jusqu'à la fin des scripts de l'image : c'est
## un maximum. Sans cette fin, le dernier lu portait aussi tout le dessin : portail.glb, lu en 40 ms, en a compté 4600.

const SEUIL_MS := 50.0
const CITES := 6
const GARDES := 2000  # au-delà, une carte s'ouvre : le compte suffit

var _chemins: PackedStringArray = []
var _heures: PackedInt64Array = []  # µs
var _nombre := 0


func _recognize_path(chemin: String, _sorte: StringName) -> bool:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return false  # en tâche de fond : le jeu ne l'attend pas
	if _chemins.is_empty() or _chemins[-1] != chemin:
		_nombre += 1
		if _chemins.size() < GARDES:
			_chemins.append(chemin)
			_heures.append(Time.get_ticks_usec())
	return false


## La dernière lecture est finie, même si aucune autre ne suit.
func marquer_la_fin() -> void:
	if not _chemins.is_empty() and _chemins[-1] != "":
		_chemins.append("")
		_heures.append(Time.get_ticks_usec())


## À la fin de chaque image. La ligne à écrire, "" s'il n'y a rien à dire.
func bilan() -> String:
	if _nombre == 0:
		return ""
	_heures.append(Time.get_ticks_usec())
	var durees := {}  # nom du fichier -> ms
	var total := 0.0
	for i in _chemins.size():
		if _chemins[i] == "":  # entre la fin des scripts et la lecture d'après
			continue
		var duree := (_heures[i + 1] - _heures[i]) / 1000.0
		var nom := _chemins[i].get_file()
		durees[nom] = durees.get(nom, 0.0) + duree
		total += duree
	var nombre := _nombre
	_chemins.clear()
	_heures.clear()
	_nombre = 0
	if total < SEUIL_MS:
		return ""
	var noms := durees.keys()
	noms.sort_custom(func(a: String, b: String) -> bool: return durees[a] > durees[b])
	return "%d fichier(s) lu(s) en %d ms au plus, tout le jeu a attendu : %s%s" % [nombre, roundi(total),
		", ".join(noms.slice(0, CITES).map(func(nom: String) -> String: return "%s %d" % [nom, roundi(durees[nom])])),
		"…" if noms.size() > CITES else ""]
