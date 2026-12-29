extends Node
## =============================================================================
## theme_interface.gd — L'habillage de l'interface, au choix du joueur
## =============================================================================
## Système « themes_interface », créé par main.gd. La liste est dans
## data/themes_interface.json ; le choix se fait dans Échap > Options et reste dans
## user://reglages.cfg, à côté des volumes, d'une partie à l'autre.
##
## Tout passe par les Theme de Godot. Un script ou une scène demande un aspect par son
## nom (theme_type_variation : « Titre », « Fenetre », « BarreVie »…). commun.tres, le
## thème du projet, porte l'aspect d'origine de chacun. Ici, on verse le thème choisi
## par-dessus : posé sur un nœud, il s'arrêterait à chaque CanvasLayer et n'atteindrait
## pas les info-bulles. En quittant la carte, commun.tres redevient ce qu'il était.
##
## Une fenêtre peut avoir son papier à elle (« fenetres » dans la liste) : elle
## s'annonce avec habiller().

signal change(id: String)

const SYSTEME := "themes_interface"
const CHEMIN := "res://scripts/bdd/data/themes_interface.json"
const GROUPE := &"fenetres_a_theme"
const SECTION := "interface"
const CLE := "theme"

## Statique : un test la change avant d'ouvrir la carte.
static var chemin_reglages := "user://reglages.cfg"
static var _origine: Theme     # commun.tres, tel que le projet le donne
static var _pose: Dictionary = {}  # le thème en place, {} hors de la carte

var themes: Array = []


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Les thèmes du projet, sans l'habillage choisi.
static func d_origine() -> Theme:
	if _origine == null:
		_origine = Theme.new()
		_origine.merge_with(ThemeDB.get_project_theme())
	return _origine


## À appeler une fois par fenêtre. [param sorte] : son nom dans « fenetres ».
static func habiller(fenetre: Control, sorte: String) -> void:
	fenetre.set_meta("sorte_de_fenetre", sorte)
	if fenetre.theme != null:
		fenetre.set_meta("theme_a_elle", fenetre.theme)
	fenetre.add_to_group(GROUPE)
	_poser_sur(fenetre)


## La carte que veut le style en place (« carte » dans la liste) ; "" : l'image du monde.
static func carte_voulue() -> String:
	return _pose.get("carte", "")


func _enter_tree() -> void:
	name = "ThemeInterface"
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	themes = table["themes"]
	var id := _lire_le_choix()
	_poser(_entree(id if not _entree(id).is_empty() else table["par_defaut"]))
	_habiller_les_fenetres()


func _exit_tree() -> void:
	_poser({})


func actuel() -> String:
	return _pose.get("id", "")


## Le choix du joueur : tout de suite à l'écran, et gardé.
func choisir(id: String) -> void:
	var entree := _entree(id)
	if entree.is_empty() or id == actuel():
		return
	_poser(entree)
	_habiller_les_fenetres()
	_garder_le_choix(id)
	get_node("/root/Debug").noter("interface", "style choisi : %s" % id)
	change.emit(id)


func _entree(id: String) -> Dictionary:
	for entree: Dictionary in themes:
		if entree["id"] == id:
			return entree
	return {}


func _poser(entree: Dictionary) -> void:
	_pose = entree  # d'abord : ceux que le signal prévient le lisent
	var commun := ThemeDB.get_project_theme()
	var neuf := Theme.new()
	neuf.merge_with(d_origine())
	var choisi := load(entree["theme"]) as Theme if entree.has("theme") else null
	if choisi != null:
		neuf.merge_with(choisi)
	# Un seul signal, à la fin : chaque élément de l'interface le reçoit.
	commun.set_block_signals(true)
	commun.clear()
	commun.merge_with(neuf)
	commun.default_font = choisi.default_font if choisi != null else null
	commun.default_font_size = choisi.default_font_size if choisi != null else -1
	commun.set_block_signals(false)
	commun.emit_changed()


func _habiller_les_fenetres() -> void:
	for fenetre: Control in get_tree().get_nodes_in_group(GROUPE):
		_poser_sur(fenetre)


static func _poser_sur(fenetre: Control) -> void:
	var chemin: String = _pose.get("fenetres", {}).get(fenetre.get_meta("sorte_de_fenetre"), "")
	if chemin != "":
		fenetre.theme = load(chemin)
	else:
		# Le sien (ses info-bulles) va avec l'aspect d'origine seulement.
		var garde: bool = not _pose.has("theme") and fenetre.has_meta("theme_a_elle")
		fenetre.theme = fenetre.get_meta("theme_a_elle") if garde else null


# --- Gardé d'une partie à l'autre ------------------------------------------------

func _lire_le_choix() -> String:
	var fichier := ConfigFile.new()
	return str(fichier.get_value(SECTION, CLE, "")) if fichier.load(chemin_reglages) == OK else ""


# Relu avant d'écrire : les volumes (sons.gd) sont dans le même fichier.
func _garder_le_choix(id: String) -> void:
	var fichier := ConfigFile.new()
	var erreur := fichier.load(chemin_reglages)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		push_warning("reglages.cfg illisible : style de l'interface non gardé")
		return
	fichier.set_value(SECTION, CLE, id)
	fichier.save(chemin_reglages)
