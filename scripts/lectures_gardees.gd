extends ResourceFormatLoader
## =============================================================================
## lectures_gardees.gd — Ce qu'une de nos cartes lit en s'ouvrant reste en mémoire jusqu'à la fin du jeu
## =============================================================================
## Au retour du grand siège, la grande carte relisait plus de deux cents fichiers, tout le jeu arrêté. Ceux que
## l'accueil lit d'avance (ouverture_d_avance.gd) restent déjà ; ceux que la carte lit elle-même, scènes, scripts,
## formes des collisions, gestes, matières, non. Godot demande à chaque lecteur de fichiers s'il sait lire un chemin :
## celui-ci écoute pendant l'ouverture, répond non, et garde ensuite ce qui a été lu.
## Jamais une image ni un modèle seul (SANS) : ils pèsent sur la carte graphique, et se relisent vite.
## Au journal (« ouverture ») : combien, et le poids en plus, mémoire vive et mémoire de la carte graphique.

const SANS := ["png", "jpg", "jpeg", "webp", "svg", "exr", "ktx", "ctex", "glb", "gltf", "scn", "ogg", "mp3", "wav", "oggvorbisstr", "mp3str", "sample"]
const CARTES := ["res://scenes/essai.tscn", "res://scenes/mondes/grand_siege.tscn"]

static var _gardees := {}  # carte -> [ressources]
static var _ecoute: ResourceFormatLoader
static var _carte := ""
## Pour une mesure sans écran.
static var meme_sans_ecran := false

var chemins := {}


func _recognize_path(chemin: String, _sorte: StringName) -> bool:
	if chemin.begins_with("res://") and not "/.godot/" in chemin and not chemin.get_extension().to_lower() in SANS:
		chemins[chemin] = true
	return false


## Juste avant de lire [param carte] (le chemin de sa scène). Une fois par carte et par lancement.
static func ecouter(carte: String) -> void:
	arreter()
	if not carte in CARTES or _gardees.has(carte) or DisplayServer.get_name() == "headless" and not meme_sans_ecran:
		return
	_carte = carte
	_ecoute = (load("res://scripts/lectures_gardees.gd") as GDScript).new()
	ResourceLoader.add_resource_format_loader(_ecoute, true)


static func arreter() -> void:
	if _ecoute != null:
		ResourceLoader.remove_resource_format_loader(_ecoute)
		_ecoute = null


## La carte est ouverte : ce qu'elle a lu, et qui sert encore, est gardé.
static func garder(journal: Node) -> void:
	if _ecoute == null:
		return
	var lus: Array = _ecoute.chemins.keys()
	arreter()
	var liste: Array[Resource] = []
	for chemin: String in lus:
		if ResourceLoader.has_cached(chemin):
			liste.append(ResourceLoader.get_cached_ref(chemin))
	_gardees[_carte] = liste
	journal.noter("ouverture", "%s : %d fichiers lus par la carte restent en mémoire, sur %d ; mémoire vive %.0f Mo, vidéo %.0f Mo" % [
		_carte.get_file(), liste.size(), lus.size(), OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
