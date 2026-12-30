extends RefCounted
## =============================================================================
## choix_allume.gd — Le choix en cours se voit d'un coup d'œil
## =============================================================================
## Système « choix_allumes » (carte d'essai), pour le panneau F1. Une ligne de boutons à
## choix unique (ButtonGroup de Godot) : l'actif est doré, avec un rond plein ; les autres
## ont un rond vide. Une case : carré vide, ou carré doré avec une coche. La forme change,
## pas seulement la couleur. relire() remet chacun sur la valeur réelle.

const SYSTEME := "choix_allumes"
const TAILLE := 20.0  # pixels
const OR := "#e8b84a"
const SOMBRE := "#1c140a"
const CLAIR := "#efe3c8"
static var _formes := {
	"rond_vide": "<circle cx='10' cy='10' r='7.5' fill='%s' stroke='%s' stroke-width='2'/>" % [SOMBRE, CLAIR],
	"rond_plein": "<circle cx='10' cy='10' r='7.5' fill='%s' stroke='%s' stroke-width='2'/><circle cx='10' cy='10' r='4.5' fill='%s'/>" % [CLAIR, SOMBRE, SOMBRE],
	"etoile_vide": "<path d='M10 2 L12.4 7.4 L18.2 8 L13.8 11.9 L15.1 17.7 L10 14.7 L4.9 17.7 L6.2 11.9 L1.8 8 L7.6 7.4 Z' fill='%s' stroke='%s' stroke-width='1.5'/>" % [SOMBRE, CLAIR],
	"etoile_pleine": "<path d='M10 1 L12.7 7 L19 7.7 L14.3 12 L15.6 18.5 L10 15.2 L4.4 18.5 L5.7 12 L1 7.7 L7.3 7 Z' fill='%s'/>" % OR,
	"carre_vide": "<rect x='2' y='2' width='16' height='16' rx='2' fill='%s' stroke='%s' stroke-width='2'/>" % [SOMBRE, CLAIR],
	"carre_coche": "<rect x='1' y='1' width='18' height='18' rx='2' fill='%s'/><path d='M4.5 10.5 L8.5 14.5 L15.5 5.5' fill='none' stroke='%s' stroke-width='3'/>" % [OR, SOMBRE],
}

static var _icones := {}
static var _fond: StyleBoxFlat

var _temoins: Array[Callable] = []


## [param racine] : toutes les cases posées dessous prennent les deux carrés.
func _init(racine: Control) -> void:
	var habit := Theme.new()
	for nom: String in ["checked", "checked_disabled"]:
		habit.set_icon(nom, "CheckBox", icone("carre_coche"))
	for nom: String in ["unchecked", "unchecked_disabled"]:
		habit.set_icon(nom, "CheckBox", icone("carre_vide"))
	racine.theme = habit


static func icone(nom: String) -> Texture2D:
	if not _icones.has(nom):
		var image := Image.new()
		image.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>%s</svg>"
			% [TAILLE, TAILLE, _formes[nom]])
		_icones[nom] = ImageTexture.create_from_image(image)
	return _icones[nom]


## Enfoncé, ce bouton est doré.
static func dorer(bouton: Button) -> void:
	if _fond == null:
		_fond = StyleBoxFlat.new()
		_fond.bg_color = Color(OR)
		_fond.border_color = Color(CLAIR)
		_fond.set_border_width_all(2)
		_fond.set_corner_radius_all(3)
		_fond.content_margin_left = 10.0
		_fond.content_margin_right = 10.0
		_fond.content_margin_top = 4.0
		_fond.content_margin_bottom = 4.0
	for etat: String in ["pressed", "hover_pressed"]:
		bouton.add_theme_stylebox_override(etat, _fond)
	for couleur: String in ["font_pressed_color", "font_hover_pressed_color"]:
		bouton.add_theme_color_override(couleur, Color(SOMBRE))


## Les boutons de [param rangee] : un seul allumé, celui que nomme [param en_cours].
func un_seul(rangee: Control, en_cours: Callable) -> void:
	var groupe := ButtonGroup.new()
	for bouton: Button in rangee.get_children():
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.icon = icone("rond_vide")
		dorer(bouton)
	_temoins.append(func() -> void:
		var nom: String = en_cours.call()
		for bouton: Button in rangee.get_children():
			var allume := String(bouton.name) == nom
			bouton.set_pressed_no_signal(allume)
			bouton.icon = icone("rond_plein" if allume else "rond_vide"))


## [param reel] : vrai si le réglage est allumé en ce moment.
func case(coche: CheckBox, reel: Callable) -> void:
	_temoins.append(func() -> void: coche.set_pressed_no_signal(reel.call()))


## Le panneau s'en va : les fonctions gardées ici le retiendraient en mémoire.
func oublier() -> void:
	_temoins.clear()


func relire() -> void:
	for temoin in _temoins:
		temoin.call()
