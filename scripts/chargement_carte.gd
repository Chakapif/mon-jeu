extends RefCounted
## =============================================================================
## chargement_carte.gd — Les fichiers d'une carte, lus d'avance sans figer l'écran
## =============================================================================
## Une carte lit ses modèles et ses images pendant qu'elle se construit : tout le jeu attend, et
## la première fois après une mise à jour, le disque est lent. Ici, Godot les lit dans d'autres
## fils (ResourceLoader.load_threaded_request) pendant que la barre avance ; la carte les
## trouve ensuite déjà en mémoire.
## La liste, scripts/chargements/<carte>.json, est écrite par outils/lister_chargement.gd. Une
## carte sans liste s'ouvre comme avant. Un fichier disparu de la liste est sauté, un fichier
## qui y manque est lu par la carte elle-même : elle peut vieillir sans rien casser.

const DOSSIER := "res://scripts/chargements/"
const ENSEMBLE := 6          # fichiers lus en même temps
const GARDER_S := 20.0       # ensuite, la carte tient ce dont elle se sert

static var _gardes: Array[Resource] = []


static func liste(carte: String) -> PackedStringArray:
	var chemin := DOSSIER + carte + ".json"
	if not FileAccess.file_exists(chemin):
		return PackedStringArray()
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return PackedStringArray(lu["fichiers"]) if lu is Dictionary and lu.get("fichiers") is Array else PackedStringArray()


## Lit tout, puis rend la main. [param dire] reçoit la part déjà lue, de 0 à 1.
static func lire(arbre: SceneTree, carte: String, dire: Callable) -> void:
	var debut := Time.get_ticks_msec()
	var a_lire := Array(liste(carte)).filter(func(c: String) -> bool:
		return not ResourceLoader.has_cached(c) and ResourceLoader.exists(c))
	var total := a_lire.size()
	var en_cours: Array[String] = []
	var finis := 0
	while finis < total:
		while en_cours.size() < ENSEMBLE and not a_lire.is_empty():
			var chemin: String = a_lire.pop_front()
			if ResourceLoader.load_threaded_request(chemin) == OK:
				en_cours.append(chemin)
			else:
				finis += 1
		await arbre.process_frame
		for chemin in en_cours.duplicate():
			var etat := ResourceLoader.load_threaded_get_status(chemin)
			if etat == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if etat == ResourceLoader.THREAD_LOAD_LOADED:
				_gardes.append(ResourceLoader.load_threaded_get(chemin))
			en_cours.erase(chemin)
			finis += 1
		dire.call(float(finis) / total)
	arbre.create_timer(GARDER_S).timeout.connect(relacher)
	arbre.root.get_node("Debug").noter("carte", "%d fichiers lus d'avance en %d ms" % [total, Time.get_ticks_msec() - debut])


static func relacher() -> void:
	_gardes.clear()
