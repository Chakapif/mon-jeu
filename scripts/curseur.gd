extends Node
## =============================================================================
## curseur.gd — Le pointeur de la souris : gantelet, épée ou main ouverte
## =============================================================================
## Système « curseur » (data/systemes.json), créé par main.gd. La souris n'était
## pas cachée : la flèche de Windows, petite et blanche, se perd dans le décor.
## Épée : un clic prendrait cet ennemi pour cible. Main ouverte : il fouillerait
## ce corps, ouvrirait ce coffre ou cette porte. Godot garde une image par forme de
## curseur ; on change de forme, et l'interface garde le gantelet. Images et
## taille : data/curseurs.json ; sur la carte d'essai, les images de signes_realistes.json.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const SourisSurLeJeu := preload("res://scripts/souris_sur_le_jeu.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const CHEMIN := "res://scripts/bdd/data/curseurs.json"
const FORMES := {
	"normal": Input.CURSOR_ARROW,
	"ennemi": Input.CURSOR_CROSS,
	"fouille": Input.CURSOR_POINTING_HAND,
}
const HAUTEUR_DE_REFERENCE := 720.0

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var forme := "normal"

var _ciblage: Node
var _butin: Node
var _cote := 0
var _attente := 0.0


func configurer(ciblage: Node, butin: Node) -> void:
	_ciblage = ciblage
	_butin = butin


func _ready() -> void:
	if Signes.actif():
		reglages.merge(Signes.reglages()["pointeurs"], true)
	get_window().size_changed.connect(_poser_images)
	_poser_images()


func _exit_tree() -> void:
	for nom in FORMES:
		Input.set_custom_mouse_cursor(null, FORMES[nom])
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## Côté du curseur, en pixels de l'écran : Godot ne l'agrandit pas avec la fenêtre.
func cote_pour(hauteur_fenetre: float) -> int:
	return roundi(clampf(reglages["taille"] * hauteur_fenetre / HAUTEUR_DE_REFERENCE,
		reglages["taille_min"], reglages["taille_max"]))


func image_de(nom: String, cote: int) -> Image:
	var image := (load(reglages[nom]["image"]) as Texture2D).get_image()
	image.resize(cote, cote, Image.INTERPOLATE_LANCZOS)
	return image


func _poser_images() -> void:
	var cote := cote_pour(get_window().size.y)
	if cote == _cote:
		return
	_cote = cote
	for nom in FORMES:
		var pointe := Vector2(reglages[nom]["pointe"][0], reglages[nom]["pointe"][1]) * cote
		Input.set_custom_mouse_cursor(image_de(nom, cote), FORMES[nom], pointe)


func _process(delta: float) -> void:
	_attente -= delta
	# Bouton tenu, la caméra peut tourner. Changer de forme envoie un mouvement de
	# souris nul, qu'elle prendrait pour un début de rotation.
	if _attente > 0.0 or Input.mouse_mode != Input.MOUSE_MODE_VISIBLE \
			or Input.get_mouse_button_mask() != 0:
		return
	_attente = reglages["intervalle_s"]
	var voulue := "normal"
	if SourisSurLeJeu.oui(self):
		voulue = forme_pour(get_viewport().get_mouse_position())
	_changer(voulue)


# En pause (menu, terminal), plus rien à viser.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PAUSED:
		_changer("normal")


func _changer(voulue: String) -> void:
	if voulue != forme:
		forme = voulue
		Input.set_default_cursor_shape(FORMES[forme])


## Les fonctions des clics eux-mêmes : le curseur annonce ce qu'ils feront.
func forme_pour(point: Vector2) -> String:
	if _ciblage == null or _butin == null:
		return "normal"
	if Catalogue.systeme_actif(_butin.SYSTEME_VISE):
		match _butin.sous_le_curseur(point):
			_butin.Vise.ENNEMI:
				return "ennemi"
			_butin.Vise.CORPS:
				return "fouille" if _butin.a_portee(_butin.corps_sous(point)) else "normal"
			_butin.Vise.DEPOUILLE:
				return "fouille"
			_butin.Vise.OBJET:
				return "fouille" if ToucheFouiller.sous(_butin, point).a_portee() else "normal"
		return "normal"
	if _ciblage.ennemi_sous(point) != null:
		return "ennemi"
	var corps: Node3D = _butin.corps_sous(point)
	if corps != null and _butin.a_portee(corps):
		return "fouille"
	var objet := ToucheFouiller.sous(_butin, point)
	return "fouille" if objet != null and objet.a_portee() else "normal"
