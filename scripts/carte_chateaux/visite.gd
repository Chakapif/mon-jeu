extends CanvasLayer
## =============================================================================
## visite.gd — Passer d'un modèle à l'autre sans marcher, et le voir de loin
## =============================================================================
## Une petite barre en haut : le nom de celui qu'on regarde, « Précédent », « Suivant », « De loin ». Les touches
## Page haut et Page bas font comme les deux premiers, Fin comme le troisième. De loin, une deuxième caméra prend
## tout le bâtiment ; marcher, ou un second appui, rend la vue du héros.

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const TEXTE := 15
const MARGE_DE_LOIN := 1.25  # autour du modèle
const HAUTEUR_DE_LOIN := 0.35  # de la distance : on voit les toits
const COTE_DE_LOIN := 0.45     # et un peu le flanc

var camera := Camera3D.new()

var _allee: Node3D
var _joueur: CharacterBody3D
var _du_jeu: Camera3D
var _nom: Label
var _de_loin: Button


func _init(allee: Node3D, joueur: CharacterBody3D) -> void:
	_allee = allee
	_joueur = joueur
	name = "Visite"
	layer = 2


func _ready() -> void:
	camera.far = 4000.0
	add_child(camera)
	_construire()
	_allee.regarde_change.connect(_dire.unbind(1))
	_dire()


## [param sens] : -1, le précédent ; 1, le suivant.
func aller(sens: int) -> void:
	var place: Node3D = _allee.suivant(sens)
	if place == null:
		return
	var loin := vu_de_loin()
	for fenetre in get_tree().get_nodes_in_group("fenetres_ouvertes"):
		if fenetre.has_method("fermer"):
			fenetre.fermer()
	OutilsJoueur.poser(_joueur, _allee.devant(place))
	_allee.regarder(place)
	if loin:
		_cadrer()
	get_node("/root/Debug").noter("chateaux", "%s : %s" % ["suivant" if sens > 0 else "précédent", place.fiche["nom"]])


func vu_de_loin() -> bool:
	return camera.current


func basculer_de_loin() -> void:
	if vu_de_loin():
		_revenir()
		return
	if _allee.regarde == null:
		return
	_du_jeu = get_viewport().get_camera_3d()
	_cadrer()
	camera.make_current()
	_de_loin.text = "De près"
	get_node("/root/Debug").noter("chateaux", "vu de loin : %s" % _allee.regarde.fiche["nom"])


func _revenir() -> void:
	if is_instance_valid(_du_jeu):
		_du_jeu.make_current()
	_de_loin.text = "De loin"


func _cadrer() -> void:
	var place: Node3D = _allee.regarde
	var taille := Vector3(place.largeur, place.socle + place.fiche["taille"].y, place.profondeur)
	var recul := taille.length() / 2.0 / tan(deg_to_rad(camera.fov) / 2.0) * MARGE_DE_LOIN
	var vers := Vector3(COTE_DE_LOIN, HAUTEUR_DE_LOIN, 1.0).normalized()
	camera.look_at_from_position(place.milieu() + vers * recul, place.milieu())


func _process(_delta: float) -> void:
	_allee.suivre(_joueur.global_position)
	if vu_de_loin() and Vector2(_joueur.velocity.x, _joueur.velocity.z).length() > 0.5:
		_revenir()


func _unhandled_key_input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or touche.echo:
		return
	match touche.keycode:
		KEY_PAGEUP:
			aller(-1)
		KEY_PAGEDOWN:
			aller(1)
		KEY_END:
			basculer_de_loin()
		_:
			return
	get_viewport().set_input_as_handled()


func _dire() -> void:
	if _allee.regarde == null:
		return
	var fiche: Dictionary = _allee.regarde.fiche
	_nom.text = "%s : %s" % [fiche["titre_rangee"], fiche["nom"]]


func _construire() -> void:
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = &"Fenetre"
	ThemeInterface.habiller(cadre, "montreur")
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(cadre)
	var colonne := VBoxContainer.new()
	cadre.add_child(colonne)
	_nom = Label.new()
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nom.add_theme_font_size_override("font_size", TEXTE)
	colonne.add_child(_nom)
	var rangee := HBoxContainer.new()
	rangee.alignment = BoxContainer.ALIGNMENT_CENTER
	colonne.add_child(rangee)
	_bouton(rangee, "Précédent", aller.bind(-1), "Page haut")
	_de_loin = _bouton(rangee, "De loin", basculer_de_loin, "Fin")
	_bouton(rangee, "Suivant", aller.bind(1), "Page bas")


func _bouton(ou: Node, texte: String, action: Callable, touche: String) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.tooltip_text = "Touche : " + touche
	bouton.theme_type_variation = &"BoutonCadre"
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.custom_minimum_size.x = 110.0
	bouton.add_theme_font_size_override("font_size", TEXTE)
	bouton.pressed.connect(action)
	ou.add_child(bouton)
	return bouton
