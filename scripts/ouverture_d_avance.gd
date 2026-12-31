extends RefCounted
## =============================================================================
## ouverture_d_avance.gd — Une carte se lit en tâche de fond, pendant l'accueil
## =============================================================================
## Lire la scène d'une carte et tout ce qu'elle tire (scripts, modèles, textures) gelait
## l'image plusieurs secondes après le clic. Ici, l'accueil (accueil.gd) fait lire la carte
## choisie la dernière fois par un fil de Godot (ResourceLoader.load_threaded_request) dès
## qu'il s'ouvre ; au clic, l'écran de chargement attend la fin en restant vivant, avec sa
## barre, puis la carte s'ouvre avec sa scène déjà lue.
## Ce que la carte charge elle-même en s'ouvrant (lieux, systèmes : main.gd) suit, d'après
## scripts/bdd/data/ouverture.json ; la carte le trouve alors en mémoire.
##
## Un script lu dans un fil pendant que le jeu en lit un autre peut bloquer les deux
## (lecture_de_fond.gd). Donc : un seul fichier à la fois, sans sous-fils, et seulement pendant
## que l'accueil ne fait rien d'autre qu'attendre ; la carte ne s'ouvre qu'une fois tout lu.
## Rien d'avance sans fenêtre (tests) : ils changent de scène sans attendre l'accueil.
##
## Ce qui est lu reste gardé ici tant que c'est la même carte : rouverte après un tour à
## l'accueil, elle ne relit rien. Une autre carte demandée lâche la précédente.
## Chaque demande, chaque fichier lu, chaque raté et chaque attente s'écrivent au journal
## (catégorie « ouverture »).

const CHEMIN := "res://scripts/bdd/data/ouverture.json"

static var _carte := ""
## Les chemins qui restent à lire, dans l'ordre : la scène d'abord.
static var _a_lire: Array[String] = []
## Le chemin en train de se lire, "" sinon.
static var _en_cours := ""
static var _depuis := 0
static var _debut_carte := 0
## chemin -> la ressource lue, gardée tant que c'est la même carte.
static var _gardes := {}
static var _total := 0


static func reglages() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN)) if FileAccess.file_exists(CHEMIN) else null
	return lu if lu is Dictionary else {"actif": false}


static func active() -> bool:
	return bool(reglages().get("actif", false))


## Vrai si [param carte] se lit d'avance : pas celles que les données excluent (la carte de jeu).
static func pour(carte: String) -> bool:
	return not carte in reglages().get("exclues", [])


## Les chemins à lire pour [param carte] : sa scène d'abord, puis ce que la carte charge en s'ouvrant.
static func chemins(carte: String, scene: String) -> Array[String]:
	var r := reglages()
	var liste: Array[String] = [scene]
	var cartes: Dictionary = r.get("cartes", {})
	var en_plus: Array = cartes.get(carte, cartes.get(String(r.get("par_defaut", "")), []))
	for chemin in en_plus:
		if not liste.has(String(chemin)) and ResourceLoader.exists(String(chemin)):
			liste.append(String(chemin))
	return liste


## Met [param carte] à lire. Une autre carte lâche la précédente, une fois son fichier en cours fini.
static func demander(carte: String, scene: String, journal: Node) -> void:
	if not active() or carte == _carte:
		return
	if _carte != "":
		_noter(journal, "%s lâchée pour %s : %d fichiers rendus, %d pas encore lus" % [
			_carte, carte, _gardes.size(), _a_lire.size()])
	_gardes.clear()
	_carte = carte
	_a_lire = chemins(carte, scene)
	_total = _a_lire.size()
	_debut_carte = Time.get_ticks_msec()
	_noter(journal, "%s : lecture en tâche de fond demandée, %d fichiers" % [carte, _total])


## Plus rien de neuf à lire : seul le fichier en cours finit (une carte qui se lit d'un coup va s'ouvrir).
static func arreter(journal: Node) -> void:
	if _a_lire.is_empty():
		return
	_noter(journal, "%s : lecture en tâche de fond arrêtée, %d fichiers pas lus" % [_carte, _a_lire.size()])
	_a_lire.clear()


## Une image de l'accueil : prend le fichier fini, lance le suivant. Rien ne bloque.
static func avancer(journal: Node) -> void:
	if _en_cours != "":
		if ResourceLoader.load_threaded_get_status(_en_cours) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_prendre(journal)
	while _en_cours == "" and not _a_lire.is_empty():
		var chemin: String = _a_lire.pop_front()
		if _gardes.has(chemin):
			continue
		if ResourceLoader.has_cached(chemin):
			_gardes[chemin] = ResourceLoader.get_cached_ref(chemin)
			continue
		var erreur := ResourceLoader.load_threaded_request(chemin, "", false)
		if erreur != OK:
			_noter(journal, "%s : demande refusée (erreur %d), la carte le lira elle-même" % [chemin, erreur])
			continue
		_en_cours = chemin
		_depuis = Time.get_ticks_msec()
	if _en_cours == "" and _a_lire.is_empty() and _total > 0:
		_noter(journal, "%s : tout est lu en tâche de fond, %d fichiers en %d ms" % [
			_carte, _gardes.size(), Time.get_ticks_msec() - _debut_carte])
		_total = 0


static func _prendre(journal: Node) -> void:
	var chemin := _en_cours
	_en_cours = ""
	var etat := ResourceLoader.load_threaded_get_status(chemin)
	var lue: Resource = ResourceLoader.load_threaded_get(chemin) if etat == ResourceLoader.THREAD_LOAD_LOADED else null
	if lue == null:
		_noter(journal, "%s : lecture en tâche de fond ratée (état %d), la carte le lira elle-même" % [chemin, etat])
		return
	_gardes[chemin] = lue
	_noter(journal, "%s : lu en tâche de fond en %d ms" % [chemin, Time.get_ticks_msec() - _depuis])


## Vrai quand plus rien ne se lit en tâche de fond : le jeu peut lire à son tour.
static func finie() -> bool:
	return _en_cours == "" and _a_lire.is_empty()


## De 0 à 1, pour la barre de l'écran de chargement.
static func part() -> float:
	if finie() or _total == 0:
		return 1.0
	var en_cours := 0.0
	if _en_cours != "":
		var progres := []
		ResourceLoader.load_threaded_get_status(_en_cours, progres)
		en_cours = float(progres[0]) if not progres.is_empty() else 0.0
	return clampf((_total - _a_lire.size() - (1 if _en_cours != "" else 0) + en_cours) / _total, 0.0, 1.0)


## La ressource lue d'avance, ou null (pas demandée, ou ratée : elle se lira comme avant).
static func lue(chemin: String) -> Resource:
	return _gardes.get(chemin)


static func _noter(journal: Node, texte: String) -> void:
	if journal != null:
		journal.noter("ouverture", texte)
