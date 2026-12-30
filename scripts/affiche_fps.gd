extends Control
## =============================================================================
## affiche_fps.gd — Les images par seconde, au-dessus de la minimap
## =============================================================================
## Système « affiche_fps », créé par main.gd dans Minimap : le nombre d'images par seconde,
## et à côté, plus petite, la durée de la pire image de la dernière seconde. Une moyenne
## cache les à-coups ; la pire image les dit.
## Allumé au départ ; la case est dans Échap > Options et dans F1 (case()), et le choix
## reste dans user://reglages.cfg. La minimap descend d'une ligne tant que le texte est là.
## Deux nombres comparés à chaque image, deux textes écrits deux fois par seconde.

const ReglagesImage := preload("res://scripts/reglages_image.gd")
const SYSTEME := "affiche_fps"
const GROUPE := "affiche_fps"
const CASES := "cases_affiche_fps"
const CLE := "affiche_fps"
const PERIODE_US := 500000
const HAUT := 8.0
const HAUTEUR := 18.0
const LARGEUR := 150.0  # la place ne change jamais, quels que soient les nombres
const LARGEUR_NOMBRE := 66.0
const DESCENTE := 14.0  # de la minimap

var nombre: Label
var pire: Label
var _zone: Control
var _haut_de_la_zone := 0.0
var _avant := 0         # µs, l'image d'avant
var _ecrit := 0         # µs, le dernier texte
var _pire_ici := 0      # µs, depuis le dernier texte
var _pire_avant := 0    # µs, la demi-seconde d'avant


func _ready() -> void:
	name = "AfficheFps"
	add_to_group(GROUPE)
	process_mode = Node.PROCESS_MODE_ALWAYS  # menu ouvert, on voit l'effet des réglages
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone = get_parent().get_node("ZoneMinimap")
	_haut_de_la_zone = _zone.offset_top
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_right = _zone.offset_right
	offset_left = offset_right - LARGEUR
	offset_top = HAUT
	offset_bottom = HAUT + HAUTEUR
	nombre = _texte(13, Color(0.95, 0.93, 0.85), LARGEUR - LARGEUR_NOMBRE, LARGEUR_NOMBRE)
	pire = _texte(10, Color(0.8, 0.78, 0.7), 0.0, LARGEUR - LARGEUR_NOMBRE)
	_poser(voulu())


# Un contour sombre : lisible sur la neige comme de nuit.
func _texte(taille: int, couleur: Color, x: float, largeur: float) -> Label:
	var etiquette := Label.new()
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	etiquette.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	etiquette.clip_text = true  # sa taille ne suit pas le texte
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_color_override("font_color", couleur)
	etiquette.add_theme_constant_override("outline_size", 4)
	etiquette.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	add_child(etiquette)
	etiquette.position = Vector2(x, 0.0)
	etiquette.size = Vector2(largeur, HAUTEUR)
	return etiquette


# L'horloge, et non « delta », que Godot lisse.
func _process(_delta: float) -> void:
	var ici := Time.get_ticks_usec()
	_pire_ici = maxi(_pire_ici, ici - _avant)
	_avant = ici
	if ici - _ecrit >= PERIODE_US:
		_ecrit = ici
		_ecrire()


func _ecrire() -> void:
	nombre.text = "%d FPS" % roundi(Engine.get_frames_per_second())
	pire.text = "pire %d ms" % roundi(maxi(_pire_ici, _pire_avant) / 1000.0)
	_pire_avant = _pire_ici
	_pire_ici = 0


func _poser(oui: bool) -> void:
	visible = oui
	set_process(oui)
	_avant = Time.get_ticks_usec()
	_ecrit = _avant
	_pire_ici = 0
	_pire_avant = 0
	_ecrire()
	_zone.offset_top = _haut_de_la_zone + (DESCENTE if oui else 0.0)
	_zone.offset_bottom = _zone.offset_top


## Le joueur coche ou décoche.
func montrer(oui: bool) -> void:
	_poser(oui)
	get_tree().call_group(CASES, "set_pressed_no_signal", oui)
	get_node("/root/Debug").noter("image", "images par seconde : %s" % ("affichées" if oui else "cachées"))
	if ReglagesImage.chemin_reglages == "":
		return
	var fichier := ConfigFile.new()
	var erreur := fichier.load(ReglagesImage.chemin_reglages)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		push_warning("reglages.cfg illisible : affichage des images par seconde non gardé")
		return
	fichier.set_value(ReglagesImage.SECTION, CLE, oui)
	fichier.save(ReglagesImage.chemin_reglages)


## Le choix gardé ; affiché si le joueur n'a rien choisi.
static func voulu() -> bool:
	var fichier := ConfigFile.new()
	if ReglagesImage.chemin_reglages == "" or fichier.load(ReglagesImage.chemin_reglages) != OK:
		return true
	return fichier.get_value(ReglagesImage.SECTION, CLE, true) != false


## Une case à poser dans un menu ; toutes disent la même chose.
static func case() -> CheckBox:
	var coche := CheckBox.new()
	coche.name = "CaseFps"
	coche.text = "Images par seconde au-dessus de la minimap"
	coche.button_pressed = voulu()
	coche.focus_mode = Control.FOCUS_NONE
	coche.add_to_group(CASES)
	coche.toggled.connect(func(oui: bool) -> void: coche.get_tree().call_group(GROUPE, "montrer", oui))
	return coche
