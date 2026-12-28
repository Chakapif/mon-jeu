extends RefCounted
## Les lignes ajoutées à la fin d'un fichier depuis la dernière lecture : ainsi le jeu
## reçoit ce qu'un autre programme lui écrit (terminal_test.gd, passage_fichiers.gd).
## Ce qui y était avant la première lecture est ignoré.

var chemin: String

var _lu := -1  # octets déjà lus


func _init(fichier: String) -> void:
	chemin = fichier


func lire() -> PackedStringArray:
	var fichier := FileAccess.open(chemin, FileAccess.READ)
	if fichier == null:
		if not FileAccess.file_exists(chemin):
			_lu = 0  # pas encore de fichier : tout ce qui viendra est nouveau
		return []
	var taille := fichier.get_length()
	if _lu < 0:
		_lu = taille
	elif taille < _lu:
		_lu = 0  # fichier recommencé
	if taille == _lu:
		return []
	fichier.seek(_lu)
	var octets := fichier.get_buffer(taille - _lu)
	var fin := octets.rfind(10)  # la ligne en cours d'écriture attendra
	if fin < 0:
		return []
	_lu += fin + 1
	return octets.slice(0, fin).get_string_from_utf8().split("\n", false)
