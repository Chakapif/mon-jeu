extends Node
## =============================================================================
## debug_log.gd — Journal de débogage exhaustif d'une partie
## =============================================================================
## Nœud autonome destiné à être ajouté dynamiquement à l'arbre (par un
## bootstrap de test ou de debug), si possible AVANT que le reste de la
## scène ne soit instancié (sinon la vie de l'arbre déjà en place au moment
## de l'ajout n'est pas captée — seul ce qui change ensuite l'est).
##
## Sortie double : chaque ligne part à la fois sur stdout et dans un fichier
## sous user://logs/ (les parties les plus anciennes s'effacent au-delà d'une taille
## totale, ET bascule automatique par taille de fichier). Le fichier reçoit chaque ligne
## aussitôt, flushée : rien n'est perdu si le jeu plante ou s'il est tué. stdout (et
## godot.log, que le moteur écrit à chaque print) les reçoit ensemble, en un seul print à
## la fin de l'image ; une alerte (ATTENTION, ERREUR) et un plantage les envoient aussitôt.
##
## API publique pour les autres modules (jamais filtrée par la verbosité) :
##   journal(niveau, categorie, message)  -> écrit une ligne de log
##   info(categorie, message)
##   attention(categorie, message)
##   erreur(categorie, message)
##
## -----------------------------------------------------------------------
## Verbosité et catégories — réglables par argument de ligne de commande
## (après "--") ou via les @export ci-dessous (la ligne de commande gagne) :
##   --log-verbosite=minimal|normal|tout      (défaut : normal)
##   --log-categories=entrees,perf,joueur,... (défaut : toutes ; "tout"/"all" = toutes)
##
## - minimal : en-tête, bilan, transitions importantes du joueur (saut,
##   atterrissage, changement d'animation), changement de scène, entrées
##   clavier/souris, alertes. Aucun instantané périodique chiffré.
## - normal (défaut) : minimal + instantanés perf/joueur périodiques,
##   collisions du joueur, vie de l'arbre (ajout/retrait de nœuds).
## - tout : normal + une ligne par IMAGE pour le joueur (position, vitesse,
##   sol/air, animation, temps d'image). Volumineux par nature : à activer
##   ponctuellement, jamais par défaut.
##
## Dans TOUS les cas, les alertes (ATTENTION / ERREUR) sont écrites sans
## condition : la verbosité et les catégories ne gouvernent que le bruit de
## fond (DEBUG/INFO routinier), jamais les alertes.
## -----------------------------------------------------------------------
## Erreurs du moteur et des scripts : un Logger de Godot (classe Erreurs, plus bas)
## les donne au moment où elles arrivent. Une ligne par erreur différente et par
## seconde, avec l'endroit du script et le nombre de fois. Le texte complet reste dans
## user://logs/godot.log, écrit par le moteur lui-même.
## -----------------------------------------------------------------------
## Ce script ne dépend d'aucun chemin de nœud codé en dur : le joueur est
## recherché dynamiquement dans l'arbre et son absence est tolérée.

# --- Réglages modifiables dans l'Inspecteur (nœud JournalDebug) ------------
@export var intervalle_instantane: float = 1.0           # période entre deux instantanés (s)
## 0 : n'efface aucune ancienne partie (les tests). Sinon, la limite est en taille :
## « journaux_max_mo » de data/reglages.json. Voir faire_de_la_place().
@export var nb_logs_a_conserver: int = -1
@export var taille_max_octets_par_fichier: int = 10485760 # 10 Mio : bascule vers un nouveau fichier au-delà
@export var seuil_fps_bas: float = 30.0                    # alerte si fps instantané sous ce seuil
@export var seuil_pire_image_ms: float = 50.0              # alerte si la pire image dépasse ce seuil (ms)
@export var seuil_chute_y: float = -2.0                     # alerte si le joueur tombe sous cette altitude
@export var verbosite: String = "normal"                    # "minimal" | "normal" | "tout"
@export var categories_actives: Array[String] = [
	"entrees", "arbre", "collisions", "perf", "joueur", "moteur"
]

# --- Constantes ---------------------------------------------------------------
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const PREFIXE_LOG := "[PARTIE]"
const DOSSIER_LOGS := "user://logs"
## Les fichiers d'une même partie portent la même date ; « _2 », « _3 » : la suite d'une longue.
const FICHIER_DE_PARTIE := "^(partie|combat|mobs|deplacements)_(\\d{8}_\\d{6})(_\\d+)?\\.(log|jsonl|csv)$"
const MO := 1048576.0
const CATEGORIES_CONNUES: Array[String] = [
	"entrees", "arbre", "collisions", "perf", "joueur", "moteur"
]
## Glisser contre un mur le touche une image sur deux : un trou plus court que cela
## ne termine pas le contact.
const FIN_DE_CONTACT_S := 0.3
const NIVEAUX_VERBOSITE := {"minimal": 0, "normal": 1, "tout": 2}
const BOUTONS_MOLETTE := [
	MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
	MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT
]


## Ce que le moteur signale, de n'importe quel fil d'exécution : rangé ici, écrit par le
## journal une fois par seconde.
class Erreurs extends Logger:
	var _verrou := Mutex.new()
	var _vues := {}  # texte -> [niveau, nombre de fois]

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_editeur: bool, genre: int, piles: Array[ScriptBacktrace]) -> void:
		var ou := "%s:%d (%s)" % [fichier, ligne, fonction]
		for pile in piles:
			if pile.get_frame_count() > 0:  # l'endroit du script, pas celui du moteur
				ou = "%s:%d (%s)" % [pile.get_frame_file(0), pile.get_frame_line(0), pile.get_frame_function(0)]
				break
		var texte := "%s, à %s" % [raison if raison != "" else code, ou]
		_verrou.lock()
		if not _vues.has(texte):
			_vues[texte] = ["ATTENTION" if genre == ERROR_TYPE_WARNING else "ERREUR", 0]
		_vues[texte][1] += 1
		_verrou.unlock()

	func prendre() -> Dictionary:
		_verrou.lock()
		var vues := _vues
		_vues = {}
		_verrou.unlock()
		return vues


# --- État du fichier de log --------------------------------------------------
var dossier := DOSSIER_LOGS
var _fichier_log: FileAccess = null
var _chemin_fichier: String = ""
var _premier_fichier := ""  # celui du début de la partie, avant toute bascule
var _octets_fichier_courant: int = 0
var _rang := 1  # du fichier courant, dans une longue partie
## Les lignes de l'image, déjà dans le fichier, pas encore sur stdout.
var _a_afficher := PackedStringArray()

# --- Verbosité / catégories, résolues une fois au démarrage -------------------
var _niveau_verbosite_int: int = 1

# --- Horloge de la partie, en temps réel ------------------------------------
## Pas le delta de _process : le moteur le plafonne (8 pas de physique, soit
## 133 ms), et les temps seraient faux sous 7,5 images par seconde.
var _dernier_usec: int = 0
var _temps_ecoule: float = 0.0
var _accum_instantane: float = 0.0

# --- Fenêtre glissante de temps d'image, remise à zéro à chaque instantané -
var _temps_frames: Array[float] = []
var _temps_image: Node  # temps_image.gd : carte graphique et processeur, séparés

# --- Statistiques fps pour le bilan final -----------------------------------
var _somme_fps: float = 0.0
var _nb_echantillons_fps: int = 0
var _fps_min: float = INF
var _fps_max: float = 0.0

# --- Compteur d'alertes pour le bilan final ---------------------------------
var _nb_alertes: int = 0

# --- Drapeaux d'hystérésis (évitent le spam d'alertes répétées) ------------
var _alerte_chute_active: bool = false
var _alerte_fps_basse_active: bool = false
var _alerte_image_lente_active: bool = false

# --- Suivi du joueur (recherche dynamique, tolère son absence) -------------
var _joueur: CharacterBody3D = null
var _position_precedente: Vector3 = Vector3.ZERO
var _distance_parcourue: float = 0.0
var _nb_sauts: int = 0
var _etait_au_sol: bool = true
var _animation_precedente: String = ""
var _joueur_deja_signale_absent: bool = false
var _dernier_pos: Vector3 = Vector3.ZERO
var _dernier_vit: Vector3 = Vector3.ZERO
var _dernier_au_sol: bool = false
var _dernier_anim: String = ""

# --- Entrées : agrégation des mouvements de souris sur l'intervalle --------
var _agregat_souris_dx: float = 0.0
var _agregat_souris_dy: float = 0.0
var _agregat_souris_nb: int = 0
var _derniere_position_souris: Vector2 = Vector2.ZERO

## Ce que le joueur touche : « Sol (dessus) » -> [depuis, vu pour la dernière fois].
var _contacts := {}

# --- Vie de l'arbre / scène courante ----------------------------------------
var _scene_actuelle_precedente: Node = null

var _erreurs := Erreurs.new()
var _effacees := PackedStringArray()  # à dire dans le nouveau fichier


func _ready() -> void:
	# Le journal doit survivre même en pause et continuer à tourner pendant
	# que le reste du jeu est figé (utile pour déboguer une pause).
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Passe après les autres : les lignes de leur _process s'affichent dans la même image.
	process_priority = 1000

	_configurer_depuis_cmdline()
	categories_actives = VersionJoueurs.categories_du_journal(categories_actives)  # version des joueurs
	_niveau_verbosite_int = NIVEAUX_VERBOSITE.get(verbosite.to_lower(), 1)

	_preparer_fichier_log()
	OS.add_logger(_erreurs)

	_joueur = _chercher_joueur(get_tree().root)
	if _joueur != null:
		_position_precedente = _joueur.global_position
		_etait_au_sol = _joueur.is_on_floor()

	_scene_actuelle_precedente = get_tree().current_scene

	get_tree().node_added.connect(_on_noeud_ajoute)
	get_tree().node_removed.connect(_on_noeud_retire)

	_ecrire_entete()
	if _frequent_autorise("perf"):
		_temps_image = preload("res://scripts/temps_image.gd").new()
		_temps_image.name = "TempsImage"
		add_child(_temps_image)
	_dernier_usec = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var maintenant := Time.get_ticks_usec()
	var delta := (maintenant - _dernier_usec) / 1000000.0
	_dernier_usec = maintenant
	_temps_ecoule += delta
	_accum_instantane += delta
	_temps_frames.append(delta)

	_suivre_joueur()
	_journaliser_collisions()
	_journaliser_image_complete(delta)

	if _accum_instantane >= intervalle_instantane:
		_accum_instantane = 0.0
		_sur_tic_periodique()
	_afficher()


func _input(event: InputEvent) -> void:
	_capturer_entree(event)


func _exit_tree() -> void:
	var arbre := get_tree()
	if arbre != null:
		if arbre.node_added.is_connected(_on_noeud_ajoute):
			arbre.node_added.disconnect(_on_noeud_ajoute)
		if arbre.node_removed.is_connected(_on_noeud_retire):
			arbre.node_removed.disconnect(_on_noeud_retire)
	OS.remove_logger(_erreurs)
	_noter_les_erreurs()
	_ecrire_bilan()
	_afficher()
	# Libère la dernière référence : le fichier se ferme de lui-même.
	_fichier_log = null


# =============================================================================
# API publique (jamais filtrée par la verbosité ou les catégories)
# =============================================================================

## Écrit une ligne de journal. Niveaux attendus : "DEBUG", "INFO", "ATTENTION",
## "ERREUR". Tout autre niveau est accepté tel quel (pas de validation stricte,
## pour ne jamais faire planter un appelant).
func journal(niveau: String, categorie: String, message: String) -> void:
	if niveau == "ATTENTION" or niveau == "ERREUR":
		_nb_alertes += 1
	var ligne := "%s [%s] [%s] [%s] %s" % [
		PREFIXE_LOG, _horodatage(), niveau, categorie, message
	]
	_ecrire_ligne(ligne)
	if niveau == "ATTENTION" or niveau == "ERREUR":
		_afficher()


## Raccourci pour journal("INFO", ...).
func info(categorie: String, message: String) -> void:
	journal("INFO", categorie, message)
	if is_inside_tree() and not categorie.to_lower() in CATEGORIES_CONNUES:  # à la fermeture du jeu, plus personne n'écoute
		get_node("/root/Debug").ligne_notee.emit("[%s] %s" % [categorie, message])


## Raccourci pour journal("ATTENTION", ...).
func attention(categorie: String, message: String) -> void:
	journal("ATTENTION", categorie, message)


## Raccourci pour journal("ERREUR", ...).
func erreur(categorie: String, message: String) -> void:
	journal("ERREUR", categorie, message)


# =============================================================================
# Verbosité / catégories
# =============================================================================

## Lit "--log-verbosite=" et "--log-categories=" dans les arguments passés
## après "--" sur la ligne de commande ; écrase les valeurs exportées si
## présents. Tolère tout argument inconnu (ignoré silencieusement).
func _configurer_depuis_cmdline() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--log-verbosite="):
			var v := arg.substr("--log-verbosite=".length()).to_lower()
			if NIVEAUX_VERBOSITE.has(v):
				verbosite = v
		elif arg.begins_with("--log-categories="):
			var brute := arg.substr("--log-categories=".length())
			if brute.to_lower() == "tout" or brute.to_lower() == "all":
				categories_actives = CATEGORIES_CONNUES.duplicate()
			else:
				var nouvelles: Array[String] = []
				for c in brute.split(","):
					var nettoye := c.strip_edges().to_lower()
					if nettoye != "":
						nouvelles.append(nettoye)
				categories_actives = nouvelles


## Une catégorie est active si listée (ou si "tout"/"all" y figure).
func _categorie_active(categorie: String) -> bool:
	return categories_actives.has(categorie) or categories_actives.has("tout") or categories_actives.has("all")


## Lignes "fréquentes" (instantanés, collisions, vie de l'arbre, moteur
## non critique) : besoin d'au moins la verbosité "normal" + catégorie active.
func _frequent_autorise(categorie: String) -> bool:
	return _niveau_verbosite_int >= 1 and _categorie_active(categorie)


## Lignes du mode "tout" (détail image par image) : besoin de la verbosité
## maximale + catégorie active.
func _tout_autorise(categorie: String) -> bool:
	return _niveau_verbosite_int >= 2 and _categorie_active(categorie)


# =============================================================================
# Fichier de log + rotation + bascule par taille
# =============================================================================

## Crée le dossier de logs si besoin, fait de la place, puis ouvre un nouveau fichier.
## La suite d'une longue partie garde la date de son début : « partie_<date>_2.log ».
func _preparer_fichier_log() -> void:
	if not DirAccess.dir_exists_absolute(dossier):
		DirAccess.make_dir_recursive_absolute(dossier)
	if _premier_fichier == "":
		_premier_fichier = _nom_libre()
		_chemin_fichier = _premier_fichier
	else:
		_rang += 1
		_chemin_fichier = _premier_fichier.get_basename() + "_%d.log" % _rang
	faire_de_la_place()

	_fichier_log = FileAccess.open(_chemin_fichier, FileAccess.WRITE)
	_octets_fichier_courant = 0
	if _fichier_log == null:
		# Pas de plantage : on continue en stdout seul.
		_afficher()  # après celles qui attendent
		print("%s [ERREUR] [JOURNAL] Impossible d'ouvrir %s (erreur %d), log fichier désactivé." % [
			PREFIXE_LOG, _chemin_fichier, FileAccess.get_open_error()
		])


# Deux parties ouvertes dans la même seconde ne partagent pas leur date.
func _nom_libre() -> String:
	var quand := int(Time.get_unix_time_from_system()) + int(Time.get_time_zone_from_system()["bias"]) * 60
	var chemin := ""
	while chemin == "" or FileAccess.file_exists(chemin):
		var dt := Time.get_datetime_dict_from_unix_time(quand)
		chemin = "%s/partie_%04d%02d%02d_%02d%02d%02d.log" % [
			dossier, dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second]
		quand += 1
	return chemin


## Efface les parties les plus anciennes, entières (tous leurs fichiers), jusqu'à ce que
## le tout tienne dans « journaux_max_mo » avec la place d'un fichier de plus. Jamais
## celle en cours. 0 : n'efface rien.
func faire_de_la_place() -> void:
	var limite := Catalogue.reglage("journaux_max_mo") * MO
	if nb_logs_a_conserver == 0 or limite <= 0.0:
		return
	var parties := _parties_gardees()
	var total := 0.0
	for partie: Dictionary in parties.values():
		total += partie["octets"]
	var en_cours := _premier_fichier.get_file().trim_prefix("partie_").get_basename()
	# Une limite plus petite qu'un fichier ne vide pas tout.
	var permis := maxf(limite - taille_max_octets_par_fichier, limite / 2.0)
	var dates := parties.keys()
	dates.sort()  # AAAAMMJJ_HHMMSS : la plus ancienne d'abord
	for date: String in dates:
		if total <= permis:
			return
		if date == en_cours:
			continue
		for nom: String in parties[date]["fichiers"]:
			DirAccess.remove_absolute(dossier + "/" + nom)
		total -= parties[date]["octets"]
		_effacees.append("%s (%.1f Mo)" % [date, parties[date]["octets"] / MO])


# Date de la partie -> {"octets", "fichiers"}.
func _parties_gardees() -> Dictionary:
	var modele := RegEx.create_from_string(FICHIER_DE_PARTIE)
	var parties := {}
	for nom in DirAccess.get_files_at(dossier):
		var vu := modele.search(nom)
		if vu == null:
			continue
		var partie: Dictionary = parties.get_or_add(vu.get_string(2), {"octets": 0, "fichiers": []})
		partie["octets"] += FileAccess.get_size(dossier + "/" + nom)
		partie["fichiers"].append(nom)
	return parties


# Rien ne disparaît sans laisser de trace.
func _dire_les_effacees() -> void:
	if not _effacees.is_empty():
		attention("JOURNAL", "anciennes parties effacées, au-delà de %d Mo : %s" % [
			Catalogue.reglage("journaux_max_mo"), ", ".join(_effacees)])
		_effacees.clear()


## Un autre fichier de la même partie, à côté du premier et du même nom.
func chemin_a_cote(debut: String, fin: String) -> String:
	return _premier_fichier.replace("partie_", debut).get_basename() + fin


## Secondes depuis le début, comme en tête de chaque ligne.
func temps() -> float:
	return _temps_ecoule


## Écrit une ligne déjà formatée dans le fichier, avec un flush immédiat : elle y est
## même si le jeu plante juste après (et quelqu'un peut faire un tail -f dessus). stdout
## l'aura avec celles de l'image, par _afficher(). Bascule automatiquement vers un nouveau
## fichier si la taille max est dépassée.
func _ecrire_ligne(ligne: String) -> void:
	_a_afficher.append(ligne)
	if _fichier_log != null:
		_fichier_log.store_line(ligne)
		_fichier_log.flush()
		_octets_fichier_courant += ligne.to_utf8_buffer().size() + 1
		if taille_max_octets_par_fichier > 0 and _octets_fichier_courant >= taille_max_octets_par_fichier:
			_basculer_fichier()


## Les lignes pas encore sur stdout, en un seul print : chaque print coûte une écriture sur
## stdout et une dans godot.log, flushées.
func _afficher() -> void:
	if _a_afficher.is_empty():
		return
	var texte := "\n".join(_a_afficher)
	_a_afficher.clear()
	print(texte)


## Le moteur prévient avant de s'arrêter sur un plantage : stdout reçoit ce qui attend.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_CRASH:
		_afficher()


## Ferme le fichier courant (avec une dernière ligne explicative) et en
## ouvre un nouveau. La partie en cours continue : seuls les compteurs de
## fichier (octets) sont remis à zéro, pas les statistiques de la partie.
func _basculer_fichier() -> void:
	var ancien_chemin := _chemin_fichier
	if _fichier_log != null:
		_fichier_log.store_line("%s [BASCULE] taille max atteinte (%d octets) -> nouveau fichier" % [
			PREFIXE_LOG, _octets_fichier_courant
		])
		_fichier_log.flush()
	_fichier_log = null
	_preparer_fichier_log()
	if _fichier_log != null:
		_ecrire_ligne("%s [%s] [INFO] [JOURNAL] Suite du journal (fichier précédent : %s)" % [
			PREFIXE_LOG, _horodatage(), ancien_chemin
		])
		_dire_les_effacees()


# =============================================================================
# En-tête de session
# =============================================================================

func _ecrire_entete() -> void:
	info("SESSION", "========== Début de partie ==========")
	info("SESSION", "Fichier de log : %s" % _chemin_fichier)
	info("SESSION", "Écriture : le fichier ligne à ligne ; stdout une fois par image, les alertes aussitôt")
	_dire_les_effacees()
	info("SESSION", "Verbosité : %s | catégories actives : %s" % [verbosite, ", ".join(categories_actives)])

	var version: Dictionary = Engine.get_version_info()
	info("SESSION", "Version Godot : %s" % version.get("string", "?"))

	var nom_adaptateur := RenderingServer.get_video_adapter_name()
	if nom_adaptateur == "":
		nom_adaptateur = "(aucun, probablement --headless)"
	info("SESSION", "Adaptateur de rendu : %s" % nom_adaptateur)
	info("SESSION", "Méthode de rendu : %s" % RenderingServer.get_current_rendering_method())

	var taille := Vector2i.ZERO
	if get_tree() != null and get_tree().root != null:
		taille = get_tree().root.size
	info("SESSION", "Résolution : %dx%d" % [taille.x, taille.y])

	info("SESSION", "Arguments ligne de commande : %s" % " ".join(OS.get_cmdline_args()))
	var args_user := OS.get_cmdline_user_args()
	if args_user.size() > 0:
		info("SESSION", "Arguments après -- : %s" % " ".join(args_user))

	if _categorie_active("arbre"):
		info("SESSION", "--- Arbre de scène (2 niveaux) ---")
		for ligne_arbre in _resumer_arbre(get_tree().root, 0, 2):
			info("ARBRE", ligne_arbre)

	if _joueur != null:
		info("SESSION", "Joueur trouvé au démarrage : %s" % _joueur.get_path())
	else:
		attention("JOUEUR", "Aucun CharacterBody3D trouvé dans l'arbre au démarrage.")


## Construit récursivement un résumé "nom (type) [N enfant(s)]" de l'arbre,
## limité à max_profondeur niveaux sous la racine fournie.
func _resumer_arbre(noeud: Node, profondeur: int, max_profondeur: int) -> Array[String]:
	var lignes: Array[String] = []
	var indentation := "  ".repeat(profondeur)
	lignes.append("%s- %s (%s) [%d enfant(s)]" % [
		indentation, noeud.name, noeud.get_class(), noeud.get_child_count()
	])
	if profondeur < max_profondeur:
		for enfant in noeud.get_children():
			lignes.append_array(_resumer_arbre(enfant, profondeur + 1, max_profondeur))
	return lignes


# =============================================================================
# Tâches périodiques (instantané, souris, moteur, scène)
# =============================================================================

func _sur_tic_periodique() -> void:
	_instantane_performance()
	_vider_agregat_souris()
	_noter_les_erreurs()
	_verifier_changement_scene()

	if _joueur == null:
		# Le joueur a pu apparaître après coup (scène chargée plus tard) :
		# on retente la recherche à chaque instantané plutôt qu'à chaque image.
		_joueur = _chercher_joueur(get_tree().root)
		if _joueur != null:
			_position_precedente = _joueur.global_position
			_etait_au_sol = _joueur.is_on_floor()
			info("JOUEUR", "Joueur trouvé : %s" % _joueur.get_path())
		elif not _joueur_deja_signale_absent:
			_joueur_deja_signale_absent = true
			attention("JOUEUR", "Aucun CharacterBody3D trouvé dans l'arbre : suivi du joueur désactivé pour l'instant.")
	elif _frequent_autorise("joueur"):
		journal("DEBUG", "JOUEUR", "pos=%s vit=%s vitesse=%.2f au_sol=%s anim=%s" % [
			_dernier_pos, _dernier_vit, Vector2(_dernier_vit.x, _dernier_vit.z).length(),
			_dernier_au_sol, _dernier_anim
		])


# =============================================================================
# Instantanés périodiques de performance
# =============================================================================

func _instantane_performance() -> void:
	var fps := 0.0

	var image_moyenne_ms := 0.0
	var pire_image_ms := 0.0
	if _temps_frames.size() > 0:
		var somme := 0.0
		var pire := 0.0
		for t in _temps_frames:
			somme += t
			pire = max(pire, t)
		image_moyenne_ms = (somme / _temps_frames.size()) * 1000.0
		# Calculé sur les durées réelles : TIME_FPS est un entier.
		fps = _temps_frames.size() / maxf(somme, 0.000001)
		pire_image_ms = pire * 1000.0
	_temps_frames.clear()

	_somme_fps += fps
	_nb_echantillons_fps += 1
	_fps_min = min(_fps_min, fps)
	_fps_max = max(_fps_max, fps)

	if _frequent_autorise("perf"):
		var appels_rendu := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var objets_rendus := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		var memoire_statique_mio := Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
		var nb_noeuds := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var temps_process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var temps_physique_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

		journal("DEBUG", "PERF",
			(
				"fps=%.1f image_moy=%.2fms image_pire=%.2fms draws=%d prims=%d objets=%d "
				+ "mem_statique=%.2fMio noeuds=%d t_process=%.2fms t_physique=%.2fms"
			) % [
				fps, image_moyenne_ms, pire_image_ms, appels_rendu, primitives, objets_rendus,
				memoire_statique_mio, nb_noeuds, temps_process_ms, temps_physique_ms
			]
		)

		var temps: String = _temps_image.ligne() if _temps_image != null else ""
		if temps != "":
			journal("DEBUG", "PERF", temps)

	# Les alertes de performance restent inconditionnelles : jamais noyées
	# par la verbosité, contrairement à l'instantané chiffré ci-dessus.
	_verifier_alertes_perf(fps, pire_image_ms)


func _verifier_alertes_perf(fps: float, pire_image_ms: float) -> void:
	if fps < seuil_fps_bas:
		if not _alerte_fps_basse_active:
			_alerte_fps_basse_active = true
			attention("PERF", "FPS bas : %.1f < seuil %.1f" % [fps, seuil_fps_bas])
	else:
		_alerte_fps_basse_active = false

	if pire_image_ms > seuil_pire_image_ms:
		if not _alerte_image_lente_active:
			_alerte_image_lente_active = true
			attention("PERF", "Pire image lente : %.2fms > seuil %.2fms" % [pire_image_ms, seuil_pire_image_ms])
	else:
		_alerte_image_lente_active = false


# =============================================================================
# Suivi du joueur (transitions + instantané image par image en mode "tout")
# =============================================================================

## Cherche récursivement le premier CharacterBody3D de l'arbre. Aucune
## hypothèse sur son nom ou son chemin : purement structurel.
func _chercher_joueur(racine: Node) -> CharacterBody3D:
	if racine is CharacterBody3D:
		return racine as CharacterBody3D
	for enfant in racine.get_children():
		var trouve := _chercher_joueur(enfant)
		if trouve != null:
			return trouve
	return null


func _suivre_joueur() -> void:
	# Hors de l'arbre : sa carte vient d'être retirée (retour à l'accueil). On
	# l'oublie, le prochain instantané cherchera celui de la nouvelle carte.
	if _joueur == null or not is_instance_valid(_joueur) or not _joueur.is_inside_tree():
		_joueur = null
		return

	var position := _joueur.global_position
	var vitesse_vecteur: Vector3 = _joueur.velocity
	var au_sol := _joueur.is_on_floor()

	# Animation en cours : lue dynamiquement via get(), sans dépendre d'un
	# chemin de nœud figé. Renvoie null si la propriété n'existe pas (aucun
	# plantage même si player.gd change de structure).
	var animation_actuelle := ""
	var lecteur_anim: Object = _joueur.get("animation_player")
	if lecteur_anim != null and lecteur_anim is AnimationPlayer:
		animation_actuelle = (lecteur_anim as AnimationPlayer).current_animation

	_distance_parcourue += position.distance_to(_position_precedente)
	_position_precedente = position

	# --- Transitions sol / air (toujours journalisées si catégorie active,
	# indépendamment de la verbosité : ce ne sont pas des lignes "fréquentes") -
	if _categorie_active("joueur"):
		if _etait_au_sol and not au_sol:
			if vitesse_vecteur.y > 0.1:
				_nb_sauts += 1
				info("JOUEUR", "Décollage (saut n°%d) à y=%.2f" % [_nb_sauts, position.y])
			else:
				info("JOUEUR", "Chute du bord (sans saut) à y=%.2f" % position.y)
		elif not _etait_au_sol and au_sol:
			info("JOUEUR", "Atterrissage à y=%.2f" % position.y)

		if animation_actuelle != "" and animation_actuelle != _animation_precedente:
			info("JOUEUR", "Animation : %s -> %s" % [_animation_precedente, animation_actuelle])
	elif _etait_au_sol and not au_sol and vitesse_vecteur.y > 0.1:
		# Le compteur de sauts du bilan reste correct même catégorie coupée.
		_nb_sauts += 1
	_etait_au_sol = au_sol
	if animation_actuelle != "":
		_animation_precedente = animation_actuelle

	# --- Alerte de chute (inconditionnelle, comme toute alerte) ------------
	if position.y < seuil_chute_y:
		if not _alerte_chute_active:
			_alerte_chute_active = true
			attention("JOUEUR", "Chute sous y=%.2f (y actuel=%.2f)" % [seuil_chute_y, position.y])
	else:
		_alerte_chute_active = false

	_dernier_pos = position
	_dernier_vit = vitesse_vecteur
	_dernier_au_sol = au_sol
	_dernier_anim = animation_actuelle


## Mode "tout" uniquement : une ligne par image avec l'état complet du
## joueur. Volumineux par construction, donc verrouillé derrière la
## verbosité maximale (jamais actif par défaut).
func _journaliser_image_complete(delta: float) -> void:
	if not _tout_autorise("joueur"):
		return
	if _joueur == null or not is_instance_valid(_joueur):
		return
	journal("DEBUG", "JOUEUR_IMG", "pos=%s vit=%s au_sol=%s anim=%s dt=%.2fms" % [
		_dernier_pos, _dernier_vit, _dernier_au_sol, _dernier_anim, delta * 1000.0
	])


## Une ligne quand le joueur touche quelque chose (avec quoi, la normale), une
## quand il ne le touche plus, avec la durée. Rien entre les deux : le sol, noté à
## chaque image, remplissait à lui seul les fichiers. Utile pour comprendre un
## blocage contre un arbre ou un mur.
func _journaliser_collisions() -> void:
	if _joueur == null or not is_instance_valid(_joueur) or not _frequent_autorise("collisions"):
		return
	for cle: String in _contacts.keys():
		if _temps_ecoule - float(_contacts[cle][1]) > FIN_DE_CONTACT_S:
			journal("DEBUG", "COLLISIONS", "fin du contact avec %s après %.1f s" % [
				cle, float(_contacts[cle][1]) - float(_contacts[cle][0])])
			_contacts.erase(cle)
	for i in _joueur.get_slide_collision_count():
		var contact := _joueur.get_slide_collision(i)
		var collisionneur: Object = contact.get_collider()
		var nom_collisionneur: String = str(collisionneur.name) if collisionneur is Node else str(collisionneur)
		if collisionneur is Node and collisionneur.is_in_group("ennemis"):
			nom_collisionneur = get_node("/root/Debug").id_de(collisionneur)
		# Le même objet compte deux fois : on peut marcher dessus et buter contre lui.
		var pente := contact.get_normal().y
		var cle := "%s (%s)" % [nom_collisionneur,
			"dessus" if pente > 0.7 else "dessous" if pente < -0.7 else "côté"]
		if _contacts.has(cle):
			_contacts[cle][1] = _temps_ecoule
			continue
		_contacts[cle] = [_temps_ecoule, _temps_ecoule]
		journal("DEBUG", "COLLISIONS", "contact avec %s normale=%s position=%s" % [
			cle, contact.get_normal(), contact.get_position()
		])


# =============================================================================
# Entrées : clavier, souris (clics + molette immédiats, mouvements agrégés)
# =============================================================================

func _capturer_entree(event: InputEvent) -> void:
	if not _categorie_active("entrees"):
		return

	if event is InputEventKey:
		var touche := event as InputEventKey
		if touche.echo:
			return  # ignore la répétition auto du système, pas une vraie transition
		var chat := get_tree().get_first_node_in_group("terminal")
		if chat != null and chat.est_ouvert():
			return  # ce qu'on écrit dans le chat ne regarde pas le journal
		var code := touche.physical_keycode if touche.physical_keycode != 0 else touche.keycode
		journal("DEBUG", "ENTREES", "touche %s %s" % [
			OS.get_keycode_string(code), "enfoncée" if touche.pressed else "relâchée"
		])

	elif event is InputEventMouseButton:
		var bouton := event as InputEventMouseButton
		if bouton.button_index in BOUTONS_MOLETTE:
			if bouton.pressed:  # la molette émet pressed=true puis un relâché synthétique
				journal("DEBUG", "ENTREES", "molette bouton=%d position=%s" % [
					bouton.button_index, bouton.position
				])
		else:
			journal("DEBUG", "ENTREES", "clic bouton=%d %s position=%s" % [
				bouton.button_index, "enfoncé" if bouton.pressed else "relâché", bouton.position
			])

	elif event is InputEventMouseMotion:
		# Jamais un par image : accumulé, vidé par _vider_agregat_souris().
		var mouvement := event as InputEventMouseMotion
		_agregat_souris_dx += mouvement.relative.x
		_agregat_souris_dy += mouvement.relative.y
		_agregat_souris_nb += 1
		_derniere_position_souris = mouvement.position


## Vide l'agrégat de mouvements de souris accumulé depuis le dernier tic en
## une seule ligne (sinon un mouvement de souris produirait une ligne par
## image, illisible).
func _vider_agregat_souris() -> void:
	if _agregat_souris_nb == 0:
		return
	if _categorie_active("entrees"):
		journal("DEBUG", "ENTREES", "souris delta_cumule=(%.1f, %.1f) evenements=%d position=%s" % [
			_agregat_souris_dx, _agregat_souris_dy, _agregat_souris_nb, _derniere_position_souris
		])
	_agregat_souris_dx = 0.0
	_agregat_souris_dy = 0.0
	_agregat_souris_nb = 0


# =============================================================================
# Vie de l'arbre de scène
# =============================================================================

func _on_noeud_ajoute(noeud: Node) -> void:
	if not _frequent_autorise("arbre"):
		return
	journal("DEBUG", "ARBRE", "+ %s (%s) chemin=%s" % [noeud.name, noeud.get_class(), noeud.get_path()])


func _on_noeud_retire(noeud: Node) -> void:
	if not _frequent_autorise("arbre"):
		return
	# Pas de get_path() ici : au moment de ce signal, le nœud peut déjà être
	# détaché de l'arbre, et get_path() plante alors (nœud hors arbre).
	journal("DEBUG", "ARBRE", "- %s (%s)" % [noeud.name, noeud.get_class()])


## Détecte un changement de current_scene (ex. get_tree().change_scene_to_*).
## Événement rare : toujours journalisé si la catégorie "arbre" est active,
## indépendamment de la verbosité.
func _verifier_changement_scene() -> void:
	var actuelle := get_tree().current_scene
	if actuelle != _scene_actuelle_precedente:
		if _categorie_active("arbre"):
			var nom: String = str(actuelle.name) if actuelle != null else "(aucune)"
			info("ARBRE", "Changement de scène courante : %s" % nom)
		_scene_actuelle_precedente = actuelle


# =============================================================================
# Erreurs du moteur et des scripts
# =============================================================================

# Une erreur répétée à chaque image tient en une ligne par seconde, avec son nombre.
func _noter_les_erreurs() -> void:
	var vues := _erreurs.prendre()
	for texte: String in vues:
		var fois: int = vues[texte][1]
		journal(vues[texte][0], "MOTEUR", texte + (" ×%d" % fois if fois > 1 else ""))


# =============================================================================
# Bilan de fin de partie
# =============================================================================

func _ecrire_bilan() -> void:
	info("BILAN", "========== Fin de partie ==========")
	info("BILAN", "Durée : %s (%.1f s)" % [_horodatage(), _temps_ecoule])
	info("BILAN", "Distance parcourue par le joueur : %.2f m" % _distance_parcourue)
	info("BILAN", "Nombre de sauts : %d" % _nb_sauts)

	if _nb_echantillons_fps > 0:
		var fps_moyen := _somme_fps / _nb_echantillons_fps
		info("BILAN", "FPS moyen=%.1f min=%.1f max=%.1f (sur %d instantané(s))" % [
			fps_moyen, _fps_min, _fps_max, _nb_echantillons_fps
		])
	else:
		info("BILAN", "FPS : aucun instantané enregistré.")

	info("BILAN", "Nombre d'alertes (ATTENTION + ERREUR) : %d" % _nb_alertes)


# =============================================================================
# Utilitaires
# =============================================================================

## Horodatage relatif au début de la partie (mm:ss.mmm), indépendant de
## l'heure système, pratique pour comparer deux parties entre elles.
func _horodatage() -> String:
	var total_ms := int(round(_temps_ecoule * 1000.0))
	var minutes := total_ms / 60000
	var reste := total_ms % 60000
	var secondes := reste / 1000
	var ms := reste % 1000
	return "%02d:%02d.%03d" % [minutes, secondes, ms]
