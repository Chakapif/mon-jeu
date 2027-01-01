extends Node
## =============================================================================
## reglages_image.gd — Qualité et rythme de l'image, au choix du joueur
## =============================================================================
## Système « reglages_image », créé par main.gd. La qualité, le rythme et les ombres se choisissent dans
## Échap > Options (menu_pause.gd) et dans F1 ; les choix proposés sont dans
## bdd/data/reglages_image.json. Ils restent dans user://reglages.cfg, à côté des volumes,
## d'une partie à l'autre. Qui n'a rien choisi a ceux de « depart ».
##
## Qualité (« finesses » dans les fichiers) : l'échelle de rendu 3D de Godot
## (Viewport.scaling_3d_scale). Dans une grande fenêtre, la carte graphique a bien plus de
## pixels à remplir ; le décor en dessine moins, puis Godot l'agrandit. L'interface, en 2D,
## n'est pas touchée.
## Rythme : la synchro de l'écran. Avec notre moteur de rendu (Compatibility), Godot n'a ni la
## synchro adaptative ni « mailbox » : il n'y a que suivre l'écran, ou ne pas l'attendre.

const SYSTEME := "reglages_image"
const CHEMIN := "res://scripts/bdd/data/reglages_image.json"
const GROUPE := "reglages_image"
const SECTION := "image"
const Ambiance := preload("res://scripts/ambiance.gd")
const LumieresAOmbre := preload("res://scripts/lumieres_a_ombre.gd")

## Le joueur a choisi, dans F1 ou dans le menu.
signal change(sorte: String, id: String)

## Statique : un test la change avant d'ouvrir la carte.
static var chemin_reglages := "" if DisplayServer.get_name() == "headless" else "user://reglages.cfg"

static var listes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))

var _choisis := {}  # « finesses » ou « rythmes » -> l'entrée choisie
var _images_avant := 0  # la limite d'images par seconde d'avant cette carte


func _ready() -> void:
	name = "ReglagesImage"
	add_to_group(GROUPE)
	_images_avant = Engine.max_fps
	get_window().size_changed.connect(_poser_la_finesse)
	var fichier := ConfigFile.new()
	var lu := chemin_reglages != "" and fichier.load(chemin_reglages) == OK
	for sorte: String in ["finesses", "rythmes", "ombres"]:
		if not listes.has(sorte):
			continue
		var garde := str(fichier.get_value(SECTION, sorte, "")) if lu else ""
		_choisis[sorte] = _entree(sorte, garde)
		if _choisis[sorte] != listes[sorte][0]:
			_poser(sorte)
			_noter(sorte, "à l'ouverture, ")


# Les autres cartes gardent leur image.
func _exit_tree() -> void:
	get_window().scaling_3d_scale = 1.0
	if _choisis["rythmes"] != listes["rythmes"][0]:
		_choisis["rythmes"] = listes["rythmes"][0]
		_poser_le_rythme()


## [param sorte] : « finesses » ou « rythmes » ; [param id] : un choix de cette liste.
func choisir(sorte: String, id: String) -> void:
	var avant := choisi(sorte)
	_choisis[sorte] = _entree(sorte, id)
	_poser(sorte)
	if choisi(sorte) != avant:
		_noter(sorte)
	change.emit(sorte, choisi(sorte))
	if chemin_reglages == "":
		return
	var fichier := ConfigFile.new()
	var erreur := fichier.load(chemin_reglages)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		push_warning("reglages.cfg illisible : réglage de l'image non gardé")
		return
	fichier.set_value(SECTION, sorte, choisi(sorte))
	fichier.save(chemin_reglages)


func choisi(sorte: String) -> String:
	return _choisis[sorte]["id"]


# Un niveau retiré : celui qui le remplace (« anciens »). Aucun choix, ou un choix inconnu :
# celui du départ.
func _entree(sorte: String, id: String) -> Dictionary:
	for voulu: String in [id, listes["depart"][sorte]]:
		for entree: Dictionary in listes[sorte]:
			if entree["id"] == voulu or voulu in entree.get("anciens", []):
				return entree
	return listes[sorte][0]


func _poser(sorte: String) -> void:
	if sorte == "rythmes":
		_poser_le_rythme()
	elif sorte == "ombres":
		_poser_les_ombres()
	else:
		_poser_la_finesse()


# [param quand] : au démarrage, le joueur n'a rien choisi ; sa fiche d'essai ne se coche pas.
func _noter(sorte: String, quand := "") -> void:
	var fenetre := get_window()
	var vue := Vector2i(Vector2(fenetre.size) * fenetre.scaling_3d_scale)
	get_node("/root/Debug").noter("image", "%s%s : %s, décor en %dx%d pour une fenêtre de %dx%d" % [
		quand, {"finesses": "qualité", "rythmes": "rythme"}.get(sorte, sorte), _choisis[sorte]["nom"], vue.x, vue.y, fenetre.size.x, fenetre.size.y])


func _poser_la_finesse() -> void:
	var largeur := float(_choisis.get("finesses", {}).get("largeur", 0))
	get_window().scaling_3d_scale = clampf(largeur / maxf(get_window().size.x, 1.0), 0.25, 1.0) if largeur > 0.0 else 1.0


func _poser_le_rythme() -> void:
	var rythme: Dictionary = _choisis["rythmes"]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if rythme["synchro"] else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(rythme["au_plus"]) if not rythme["synchro"] else _images_avant


# Le soleil tout de suite, sur la carte d'essai ; les lampes à la carte suivante.
func _poser_les_ombres() -> void:
	var id := choisi("ombres")
	Ambiance.ombres_choisies = id
	LumieresAOmbre.comme_avant = id == "avant"
	get_tree().call_group(Ambiance.GROUPE_OMBRES, "choisir_les_ombres", id)
