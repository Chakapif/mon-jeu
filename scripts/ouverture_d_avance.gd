extends RefCounted
## =============================================================================
## ouverture_d_avance.gd — Une carte se lit en tâche de fond, pendant l'accueil
## =============================================================================
## Lire la scène d'une carte et tout ce qu'elle tire (scripts, modèles, textures) gelait
## l'image plusieurs secondes après le clic. Ici, l'accueil (accueil.gd) fait lire la carte
## choisie la dernière fois par des fils de Godot (ResourceLoader.load_threaded_request) dès
## qu'il s'ouvre ; au clic, l'écran de chargement attend la fin en restant vivant, avec sa
## barre, puis la carte s'ouvre avec sa scène déjà lue.
## Ce que la carte lit ensuite elle-même en s'ouvrant (lieux, systèmes, modèles, sons) suit :
## la liste scripts/chargements/ouverture/<carte>.json (outils/lister_ouverture.gd), et
## celle de scripts/bdd/data/ouverture.json. La carte le trouve alors en mémoire. Une liste
## vieillie ne casse rien : un fichier disparu est sauté, un fichier oublié se lit comme avant.
##
## Un script lu dans un fil pendant que le jeu en lit un autre peut bloquer les deux
## (lecture_de_fond.gd). Donc : une scène ou un script se lit seul, sans sous-fils ; images,
## sons et maillages, plusieurs à la fois ; et tout cela seulement pendant que l'accueil ne
## fait rien d'autre qu'attendre : la carte ne s'ouvre qu'une fois tout lu.
## Rien d'avance sans fenêtre (tests) : ils changent de scène sans attendre l'accueil.
##
## Le train (voyage.gd) passe par ici aussi, le jeu tournant : la scène se lit comme avant dans un
## fil, et seuls les fichiers sans script la suivent (images, sons, modèles).
##
## Ce qui est lu reste gardé ici : rouverte après un tour à l'accueil ou un voyage, une carte ne
## relit rien. Les « cartes_gardees » dernières cartes restent en mémoire (ouverture.json), les
## plus anciennes sont lâchées ; la mémoire utilisée s'écrit au journal à chaque fin de lecture.
## Chaque demande, chaque fin, chaque raté et chaque attente s'écrivent au journal
## (catégorie « ouverture »).

const CHEMIN := "res://scripts/bdd/data/ouverture.json"
const DOSSIER := "res://scripts/chargements/ouverture/"
## Ce qui ne porte jamais de script : plusieurs à la fois.
const SANS_SCRIPT := ["png", "jpg", "jpeg", "webp", "svg", "exr", "hdr", "ktx", "dds", "bmp", "tga",
	"ogg", "wav", "mp3", "mesh", "gdshader", "shader", "ttf", "otf", "woff", "woff2", "fontdata"]
## Le jeu tournant (voyage), en plus : les modèles importés, qui n'ont pas de script.
const MODELES := ["glb", "gltf", "obj", "fbx", "blend"]

static var _carte := ""
## Les chemins qui restent à lire, dans l'ordre : la scène d'abord.
static var _a_lire: Array[String] = []
## chemin -> instant de sa demande (ms), pour ce qui est en train de se lire.
static var _en_cours := {}
static var _debut_carte := 0
## chemin -> la ressource lue, pour la carte en cours de lecture (une entrée de _memoire).
static var _gardes := {}
## carte -> ses ressources lues ; _recentes : de la plus ancienne à la dernière demandée.
static var _memoire := {}
static var _recentes: Array[String] = []
## Les chemins dont la lecture en tâche de fond a raté : la carte les lit elle-même, on ne redemande pas.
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


## Les chemins à lire pour [param carte] : sa scène d'abord, puis ce que la carte lit en s'ouvrant.
static func chemins(carte: String, scene: String) -> Array[String]:
	var r := reglages()
	var liste: Array[String] = [scene]
	var cartes: Dictionary = r.get("cartes", {})
	var modele := String(r.get("par_defaut", ""))
	var en_plus: Array = cartes.get(carte, cartes.get(modele, []))
	en_plus = en_plus + _liste_ecrite(carte if FileAccess.file_exists(DOSSIER + carte + ".json") else modele)
	for chemin in en_plus:
		if not liste.has(String(chemin)) and ResourceLoader.exists(String(chemin)):
			liste.append(String(chemin))
	return liste


static func _liste_ecrite(carte: String) -> Array:
	var chemin := DOSSIER + carte + ".json"
	if carte == "" or not FileAccess.file_exists(chemin):
		return []
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu["fichiers"] if lu is Dictionary and lu.get("fichiers") is Array else []


## Met [param carte] à lire, ce qui n'est pas déjà en mémoire. [param en_jeu] : le jeu tourne
## (voyage) : après la scène, rien qui porte un script. Ce qui se lit encore pour une autre carte finit.
static func demander(carte: String, scene: String, journal: Node, en_jeu := false) -> void:
	if not active() or (carte == _carte and not _a_lire.is_empty()):
		return
	if _carte != carte and not _a_lire.is_empty():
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
	var tous := chemins(carte, scene)
	_a_lire = []
	for chemin in tous:
		if _gardes.has(chemin) or _en_cours.has(chemin) or _ratees.has(chemin) or (en_jeu and chemin != scene and not _sans_script_en_jeu(chemin)):
			continue
		_a_lire.append(chemin)
	# Ce qui se lit déjà compte aussi : demandée une seconde fois au clic, la barre ne saute pas à la fin.
	_total = _a_lire.size() + tous.filter(func(c: String) -> bool: return _en_cours.has(c)).size()
	_rates = 0
	_debut_carte = Time.get_ticks_msec()
	_noter(journal, "%s : lecture en tâche de fond demandée%s, %d fichiers à lire, %d déjà en mémoire" % [
		carte, " pendant le voyage" if en_jeu else "", _total, _gardes.size()])


static func _sans_script_en_jeu(chemin: String) -> bool:
	return chemin.get_extension().to_lower() in SANS_SCRIPT + MODELES


## Plus rien de neuf à lire : seul ce qui est en cours finit (une carte qui se lit d'un coup va s'ouvrir).
static func arreter(journal: Node) -> void:
	if _a_lire.is_empty():
		return
	_noter(journal, "%s : lecture en tâche de fond arrêtée, %d fichiers pas lus" % [_carte, _a_lire.size()])
	_a_lire.clear()
	_total = 0


static func _seul(chemin: String) -> bool:
	return not chemin.get_extension().to_lower() in SANS_SCRIPT


static func _un_seul_en_cours() -> bool:
	for chemin: String in _en_cours:
		if _seul(chemin):
			return true
	return false


## Une image de l'accueil : prend ce qui est fini, lance la suite. Rien ne bloque.
static func avancer(journal: Node) -> void:
	for chemin: String in _en_cours.keys():
		if ResourceLoader.load_threaded_get_status(chemin) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_prendre(chemin, journal)
	var ensemble := maxi(int(reglages().get("ensemble", 4)), 1)
	while not _a_lire.is_empty() and _en_cours.size() < ensemble:
		var chemin: String = _a_lire[0]
		if _gardes.has(chemin):
			_a_lire.pop_front()
			continue
		if ResourceLoader.has_cached(chemin):
			_a_lire.pop_front()
			_gardes[chemin] = ResourceLoader.get_cached_ref(chemin)
			continue
		# Une scène ou un script attend que tout le reste soit fini, et se lit seul.
		if (_seul(chemin) and not _en_cours.is_empty()) or _un_seul_en_cours():
			break
		_a_lire.pop_front()
		var erreur := ResourceLoader.load_threaded_request(chemin, "", false)
		if erreur != OK:
			_rates += 1
			_ratees[chemin] = true
			_noter(journal, "%s : demande refusée (erreur %d), la carte le lira elle-même" % [chemin, erreur])
			continue
		_en_cours[chemin] = Time.get_ticks_msec()
	if finie() and _total > 0:
		_noter(journal, "%s : tout est lu en tâche de fond, %d fichiers en %d ms, %d ratés ; %s" % [
			_carte, _gardes.size(), Time.get_ticks_msec() - _debut_carte, _rates, memoire()])
		_total = 0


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


## Vrai si [param chemin] attend encore sa lecture, ou se lit.
static func en_lecture(chemin: String) -> bool:
	return _en_cours.has(chemin) or _a_lire.has(chemin)


## Vrai quand plus rien ne se lit en tâche de fond : le jeu peut lire à son tour.
static func finie() -> bool:
	return _en_cours.is_empty() and _a_lire.is_empty()


## De 0 à 1, pour la barre de l'écran de chargement.
static func part() -> float:
	if finie() or _total == 0:
		return 1.0
	return clampf(float(_total - _a_lire.size() - _en_cours.size()) / _total, 0.0, 1.0)


## La ressource lue d'avance, ou null (pas demandée, ou ratée : elle se lira comme avant).
static func lue(chemin: String) -> Resource:
	for carte: String in _memoire:
		if (_memoire[carte] as Dictionary).has(chemin):
			return _memoire[carte][chemin]
	return null


## « mémoire 812 Mo, 2 cartes gardées (essai 412 fichiers, grand_siege 30) », pour le journal.
static func memoire() -> String:
	var cartes := _recentes.map(func(c: String) -> String: return "%s %d fichiers" % [c, (_memoire.get(c, {}) as Dictionary).size()])
	return "mémoire %.0f Mo, vidéo %.0f Mo, %d cartes gardées (%s)" % [OS.get_static_memory_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _recentes.size(), ", ".join(cartes)]


static func _noter(journal: Node, texte: String) -> void:
	if journal != null:
		journal.noter("ouverture", texte)
