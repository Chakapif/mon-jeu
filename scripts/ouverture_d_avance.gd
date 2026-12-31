extends RefCounted
## =============================================================================
## ouverture_d_avance.gd — Ce qu'une carte lit de lourd se lit en tâche de fond, à l'accueil
## =============================================================================
## Lire la carte et tout ce qu'elle tire gelait l'image longtemps après le clic. Ici, dès que
## l'accueil (accueil.gd) s'ouvre, les fils de Godot (ResourceLoader.load_threaded_request) lisent
## les images, sons, maillages et modèles importés de la carte choisie la dernière fois : ceux
## de sa scène (ses dépendances, trouvées sans la charger), puis ceux qu'elle lit elle-même en
## s'ouvrant (scripts/chargements/ouverture/<carte>.json, écrite par outils/lister_ouverture.gd, et
## scripts/bdd/data/ouverture.json). Au clic, l'écran de chargement attend la fin en restant
## vivant, avec sa barre ; puis la scène se lit dans le jeu, vite : le lourd est déjà en mémoire.
##
## JAMAIS une scène, un script ni une ressource .tres/.res dans un fil : un script qui précharge
## une scène y échoue, et la lecture reste « en cours » pour toujours (31/12 : la carte d'essai ne
## s'ouvrait plus ; déjà vu par lecture_de_fond.gd). Ceux-là se lisent dans le jeu, comme avant.
## Sortie de secours : un fichier plus long que « fichier_max_s », ou une attente au clic plus
## longue que « clic_max_s » (ouverture.json), est abandonné ; la carte s'ouvre à l'ancienne et
## le journal le dit. Rien d'avance sans fenêtre (tests) : ils changent de scène sans l'accueil.
##
## Le train (voyage.gd) s'en sert aussi pour ce que la carte d'arrivée lit en s'ouvrant.
## Ce qui est lu, scène comprise, reste gardé : rouverte après un tour à l'accueil ou un voyage,
## une carte ne relit rien. Les « cartes_gardees » dernières cartes restent en mémoire, les plus
## anciennes sont lâchées ; la mémoire utilisée s'écrit au journal à chaque fin de lecture.
## Chaque demande, chaque fin, chaque raté et chaque abandon s'écrivent au journal (« ouverture »).

const CHEMIN := "res://scripts/bdd/data/ouverture.json"
const DOSSIER := "res://scripts/chargements/ouverture/"
## Ce qui se lit dans un fil sans danger : rien de cela ne porte de script.
const SANS_SCRIPT := ["png", "jpg", "jpeg", "webp", "svg", "exr", "hdr", "ktx", "dds", "bmp", "tga",
	"ogg", "wav", "mp3", "mesh", "ttf", "otf", "woff", "woff2", "glb", "gltf", "obj", "fbx", "blend"]
## Ce dont on lit les dépendances, sans le charger.
const A_EXPLORER := ["tscn", "scn", "tres", "res"]
## Millisecondes de recherche des dépendances par image.
const EXPLORATION_MS := 15

static var _carte := ""
## Les chemins qui restent à lire, dans l'ordre.
static var _a_lire: Array[String] = []
## Les scènes et ressources dont il reste à lire les dépendances, et celles déjà vues.
static var _a_explorer: Array[String] = []
static var _explores := {}
## chemin -> instant de sa demande (ms), pour ce qui est en train de se lire.
static var _en_cours := {}
## Ce qui a dépassé le temps : on ne l'attend plus ; s'il finit, on le prend quand même.
static var _abandonnes := {}
static var _debut_carte := 0
## chemin -> la ressource lue, pour la carte en cours de lecture (une entrée de _memoire).
static var _gardes := {}
## carte -> ses ressources lues ; _recentes : de la plus ancienne à la dernière demandée.
static var _memoire := {}
static var _recentes: Array[String] = []
## Les chemins dont la lecture en tâche de fond a raté : la carte les lit elle-même.
static var _ratees := {}
static var _total := 0
static var _rates := 0
static var _reglages := {}


## Lus une fois par lancement : avancer() les demande à chaque image.
static func reglages() -> Dictionary:
	if _reglages.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN)) if FileAccess.file_exists(CHEMIN) else null
		_reglages = lu if lu is Dictionary else {"actif": false}
	return _reglages


static func active() -> bool:
	return bool(reglages().get("actif", false))


## Vrai si [param carte] se lit d'avance : pas celles que les données excluent (la carte de jeu).
static func pour(carte: String) -> bool:
	return not carte in reglages().get("exclues", [])


## Vrai si [param chemin] peut se lire dans un fil.
static func sans_script(chemin: String) -> bool:
	return chemin.get_extension().to_lower() in SANS_SCRIPT


## Ce que [param carte] lit en s'ouvrant, d'après ses listes : seulement ce qui se lit dans un fil.
static func listes(carte: String) -> Array[String]:
	var r := reglages()
	var cartes: Dictionary = r.get("cartes", {})
	var modele := String(r.get("par_defaut", ""))
	var en_plus: Array = cartes.get(carte, cartes.get(modele, []))
	en_plus = en_plus + _liste_ecrite(carte if FileAccess.file_exists(DOSSIER + carte + ".json") else modele)
	var liste: Array[String] = []
	for chemin in en_plus:
		if sans_script(String(chemin)) and not liste.has(String(chemin)) and ResourceLoader.exists(String(chemin)):
			liste.append(String(chemin))
	return liste


static func _liste_ecrite(carte: String) -> Array:
	var chemin := DOSSIER + carte + ".json"
	if carte == "" or not FileAccess.file_exists(chemin):
		return []
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu["fichiers"] if lu is Dictionary and lu.get("fichiers") is Array else []


## Met à lire ce que [param carte] a de lourd et qui n'est pas déjà en mémoire : les dépendances
## de [param scene] (si elle n'est pas gardée), puis ses listes. Ce qui se lit encore finit.
static func demander(carte: String, scene: String, journal: Node) -> void:
	if not active() or (carte == _carte and not (_a_lire.is_empty() and _a_explorer.is_empty())):
		return
	if _carte != carte and not (_a_lire.is_empty() and _a_explorer.is_empty()):
		_noter(journal, "%s laissée pour %s : %d fichiers pas encore lus" % [_carte, carte, _a_lire.size()])
	_carte = carte
	_gardes = _memoire.get_or_add(carte, {})
	_recentes.erase(carte)
	_recentes.append(carte)
	var garder := maxi(int(reglages().get("cartes_gardees", 2)), 1)
	while _recentes.size() > garder:
		var vieille: String = _recentes.pop_front()
		_noter(journal, "%s lâchée de la mémoire : %d fichiers rendus (%d cartes gardées au plus)" % [
			vieille, (_memoire[vieille] as Dictionary).size(), garder])
		_memoire.erase(vieille)
	_a_lire = []
	_explores = {}
	# clear puis append : « [] if … else [scene] » n'a pas de type, l'écrire dans un Array[String]
	# arrêtait tout ici, et la carte ne s'ouvrait jamais.
	_a_explorer.clear()
	if scene != "" and not _gardes.has(scene):
		_a_explorer.append(scene)
	for chemin in listes(carte):
		_ajouter(chemin)
	# Ce qui se lit déjà compte aussi : demandée une seconde fois au clic, la barre ne saute pas à la fin.
	_total = _a_lire.size() + _en_cours.size()
	_rates = 0
	_debut_carte = Time.get_ticks_msec()
	_noter(journal, "%s : lecture en tâche de fond demandée, %d fichiers des listes à lire, %d déjà en mémoire%s" % [
		carte, _total, _gardes.size(), "" if _a_explorer.is_empty() else ", et ceux de sa scène"])


static func _ajouter(chemin: String) -> bool:
	if _gardes.has(chemin) or _en_cours.has(chemin) or _abandonnes.has(chemin) or _ratees.has(chemin) \
			or _a_lire.has(chemin):
		return false
	_a_lire.append(chemin)
	return true


## Plus rien de neuf à lire : seul ce qui est en cours finit (une carte qui ne se lit pas d'avance va s'ouvrir).
static func arreter(journal: Node) -> void:
	if _a_lire.is_empty() and _a_explorer.is_empty():
		return
	_noter(journal, "%s : lecture en tâche de fond arrêtée, %d fichiers pas lus" % [_carte, _a_lire.size()])
	_a_lire.clear()
	_a_explorer.clear()
	_total = 0


## Une image : cherche un peu de dépendances, prend ce qui est fini, lance la suite. Rien ne bloque.
static func avancer(journal: Node) -> void:
	_explorer()
	var maintenant := Time.get_ticks_msec()
	for chemin: String in _abandonnes.keys():
		if ResourceLoader.load_threaded_get_status(chemin) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_abandonnes.erase(chemin)
			_en_cours[chemin] = maintenant
			_prendre(chemin, journal)
	var limite := float(reglages().get("fichier_max_s", 20.0)) * 1000.0
	for chemin: String in _en_cours.keys():
		if ResourceLoader.load_threaded_get_status(chemin) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_prendre(chemin, journal)
		elif maintenant - int(_en_cours[chemin]) > limite:
			_en_cours.erase(chemin)
			_abandonnes[chemin] = true
			_rates += 1
			_noter(journal, "%s : plus de %.0f s en lecture de fond, abandonné : la carte le lira elle-même" % [
				chemin, limite / 1000.0])
	var ensemble := maxi(int(reglages().get("ensemble", 4)), 1)
	while not _a_lire.is_empty() and _en_cours.size() < ensemble:
		var chemin: String = _a_lire.pop_front()
		if _gardes.has(chemin):
			continue
		if ResourceLoader.has_cached(chemin):
			_gardes[chemin] = ResourceLoader.get_cached_ref(chemin)
			continue
		if not sans_script(chemin):  # jamais dans un fil (voir plus haut)
			continue
		var erreur := ResourceLoader.load_threaded_request(chemin, "", false)
		if erreur != OK:
			_rates += 1
			_ratees[chemin] = true
			_noter(journal, "%s : demande refusée (erreur %d), la carte le lira elle-même" % [chemin, erreur])
			continue
		_en_cours[chemin] = Time.get_ticks_msec()
	if finie() and _total > 0:
		_noter(journal, "%s : tout est lu en tâche de fond, %d fichiers en %d ms, %d ratés ou abandonnés ; %s" % [
			_carte, _gardes.size(), Time.get_ticks_msec() - _debut_carte, _rates, memoire()])
		_total = 0


# Les dépendances de la scène, une petite part par image : ce qui se lit dans un fil est mis à
# lire, ce qui a lui-même des dépendances est exploré ensuite. Rien n'est chargé ici.
static func _explorer() -> void:
	var debut := Time.get_ticks_msec()
	while not _a_explorer.is_empty() and Time.get_ticks_msec() - debut < EXPLORATION_MS:
		var chemin: String = _a_explorer.pop_front()
		if _explores.has(chemin):
			continue
		_explores[chemin] = true
		for dependance: String in ResourceLoader.get_dependencies(chemin):
			var ou := dependance.get_slice("::", dependance.get_slice_count("::") - 1)
			if ou.begins_with("uid://"):
				ou = ResourceUID.get_id_path(ResourceUID.text_to_id(ou)) if ResourceUID.has_id(ResourceUID.text_to_id(ou)) else ""
			if ou == "" or not ResourceLoader.exists(ou):
				continue
			if sans_script(ou):
				if _ajouter(ou):
					_total += 1
			elif ou.get_extension().to_lower() in A_EXPLORER and not _explores.has(ou):
				_a_explorer.append(ou)


static func _prendre(chemin: String, journal: Node) -> void:
	var depuis: int = _en_cours[chemin]
	_en_cours.erase(chemin)
	var etat := ResourceLoader.load_threaded_get_status(chemin)
	var lue: Resource = ResourceLoader.load_threaded_get(chemin) if etat == ResourceLoader.THREAD_LOAD_LOADED else null
	if lue == null:
		_rates += 1
		_ratees[chemin] = true
		_noter(journal, "%s : lecture en tâche de fond ratée (état %d), la carte le lira elle-même" % [chemin, etat])
		return
	_gardes[chemin] = lue
	_noter(journal, "%s : lu en tâche de fond en %d ms" % [chemin, Time.get_ticks_msec() - depuis])


## Garde [param ressource] (la scène lue dans le jeu) avec ce que [param carte] a lu d'avance.
static func garder(carte: String, chemin: String, ressource: Resource) -> void:
	if not active() or ressource == null:
		return
	var siennes: Dictionary = _memoire.get_or_add(carte, {})
	siennes[chemin] = ressource
	if not _recentes.has(carte):
		_recentes.append(carte)


## Vrai si [param chemin] attend encore sa lecture, ou se lit.
static func en_lecture(chemin: String) -> bool:
	return _en_cours.has(chemin) or _a_lire.has(chemin)


## Vrai quand plus rien ne se lit en tâche de fond qu'on attende encore.
static func finie() -> bool:
	return _en_cours.is_empty() and _a_lire.is_empty() and _a_explorer.is_empty()


## De 0 à 1, pour la barre de l'écran de chargement.
static func part() -> float:
	if finie() or _total == 0:
		return 1.0
	return clampf(float(_total - _a_lire.size() - _en_cours.size()) / _total, 0.0, 0.99)


## La ressource gardée, ou null (pas lue d'avance, ou ratée : elle se lira comme avant).
static func lue(chemin: String) -> Resource:
	for carte: String in _memoire:
		if (_memoire[carte] as Dictionary).has(chemin):
			return _memoire[carte][chemin]
	return null


## « mémoire 812 Mo, vidéo 0 Mo, 2 cartes gardées (essai 412 fichiers, grand_siege 30 fichiers) ».
static func memoire() -> String:
	var cartes := _recentes.map(func(c: String) -> String: return "%s %d fichiers" % [c, (_memoire.get(c, {}) as Dictionary).size()])
	return "mémoire %.0f Mo, vidéo %.0f Mo, %d cartes gardées (%s)" % [OS.get_static_memory_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _recentes.size(), ", ".join(cartes)]


static func _noter(journal: Node, texte: String) -> void:
	if journal != null:
		journal.noter("ouverture", texte)
