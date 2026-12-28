extends PanelContainer
## =============================================================================
## compteur_cartes.gd — « +3 cartes » : les améliorations qui attendent
## =============================================================================
## Créé par main.gd avec le système « ameliorations », à gauche des sorts. Une carte
## gagnée n'interrompt jamais le combat : on l'ouvre quand on veut, avec R (action
## « choisir_carte ») ou un clic ici. Il bat doucement si on l'oublie.

const EcranChoix := preload("res://scripts/ecran_choix.gd")
const OR := Color(1.0, 0.82, 0.35)
const TOUCHE := "R"
const ECART := 12.0     # jusqu'à la barre de sorts, et au bord de l'écran
const REBOND_S := 0.35
const TAILLE_REBOND := 0.25
const TAILLE_BATTEMENT := 0.07

var _hud: CanvasLayer
var _texte: Label
var _oublie := 0.0      # depuis combien de temps on n'y a pas touché
var _rebond := 0.0      # secondes de rebond restantes
var _dues := 0

@onready var _cartes: Ameliorations = get_node("/root/Joueur").ameliorations
@onready var _battre_apres := float(Styles.reglages()["cartes"]["battre_apres_s"])


func _init(hud: CanvasLayer) -> void:
	name = "CompteurCartes"
	_hud = hud


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # pour se cacher pendant la pause
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_stylebox_override("panel", _cadre(Color(0.12, 0.11, 0.14, 0.92), OR, 8))
	var ligne := HBoxContainer.new()
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_theme_constant_override("separation", 8)
	add_child(ligne)
	var touche := PanelContainer.new()
	touche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touche.add_theme_stylebox_override("panel", _cadre(Color(0.9, 0.88, 0.8), Color(0.45, 0.4, 0.3), 6))
	ligne.add_child(touche)
	_etiquette(touche, Color(0.1, 0.09, 0.12)).text = TOUCHE
	_texte = _etiquette(ligne, OR)


func _process(delta: float) -> void:
	var dues := _cartes.choix_dus()
	if dues > _dues:
		_rebond = REBOND_S
	elif dues < _dues:
		_oublie = 0.0
	_dues = dues
	visible = dues > 0 and not get_tree().paused and _cartes.get_parent().personnage.est_vivant() and not _un_panneau_est_ouvert()
	if dues == 0:
		_oublie = 0.0
	if not visible:
		return
	_oublie += delta
	_rebond = maxf(_rebond - delta, 0.0)
	_texte.text = "+%d %s" % [dues, "carte" if dues == 1 else "cartes"]
	var taille := 1.0 + TAILLE_REBOND * sin(PI * _rebond / REBOND_S)
	if bat():
		taille += TAILLE_BATTEMENT * (0.5 + 0.5 * sin((_oublie - _battre_apres) * TAU))
	_placer(taille)


## Ce qu'il dit : « +3 cartes ».
func texte() -> String:
	return _texte.text


## Vrai quand une carte attend depuis longtemps.
func bat() -> bool:
	return visible and _oublie >= _battre_apres


func _gui_input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton and evenement.button_index == MOUSE_BUTTON_LEFT and evenement.pressed:
		accept_event()
		_ouvrir()


# Non traitée ailleurs : R écrit une lettre dans le terminal, il n'arrive pas ici.
func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("choisir_carte"):
		_ouvrir()


func _ouvrir() -> void:
	if visible:
		_oublie = 0.0
		get_tree().get_first_node_in_group(EcranChoix.GROUPE).ouvrir_un_choix()


# Le sac, le journal, la boutique, la grande carte ou une discussion passent d'abord.
func _un_panneau_est_ouvert() -> bool:
	return get_tree().get_nodes_in_group("panneaux").any(func(p: Control) -> bool: return p.is_visible_in_tree())


# À gauche des sorts ; au-dessus, si la fenêtre est trop étroite.
func _placer(taille: float) -> void:
	size = get_combined_minimum_size()
	pivot_offset = size / 2.0
	scale = Vector2.ONE * taille
	var barre: Control = _hud.barre_sorts
	position = Vector2(barre.position.x - size.x - ECART, barre.position.y + (barre.size.y - size.y) / 2.0)
	if position.x < ECART:
		position = Vector2(ECART, barre.position.y - size.y - ECART)


func _etiquette(parent: Control, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", 20)
	etiquette.add_theme_color_override("font_color", couleur)
	parent.add_child(etiquette)
	return etiquette


func _cadre(fond: Color, bordure: Color, marge: float) -> StyleBoxFlat:
	var cadre := StyleBoxFlat.new()
	cadre.bg_color = fond
	cadre.border_color = bordure
	cadre.set_border_width_all(2)
	cadre.set_corner_radius_all(6)
	cadre.content_margin_left = marge
	cadre.content_margin_right = marge
	cadre.content_margin_top = marge / 4.0
	cadre.content_margin_bottom = marge / 4.0
	return cadre
