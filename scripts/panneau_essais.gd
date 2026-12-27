extends CanvasLayer
## =============================================================================
## panneau_essais.gd — F2 : la liste des essais, « Y aller », et les pancartes
## =============================================================================
## Posé sur la carte d'essai (scenes/essais/panneau.tscn). Tout vient des fiches
## (fiches_essais.gd) : une fiche avec un "lieu" donne un bouton et une pancarte.

const Fiches := preload("res://scripts/fiches_essais.gd")
## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"

var _fenetre: CenterContainer
var _liste: VBoxContainer


func _ready() -> void:
	layer = 40
	var bouton := Button.new()
	bouton.text = "Essais (F2)"
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 26)
	bouton.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bouton.pressed.connect(basculer)
	add_child(bouton)

	_fenetre = CenterContainer.new()
	_fenetre.name = "PanneauEssais"
	_fenetre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fenetre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fenetre.visible = false
	add_child(_fenetre)
	var cadre := PanelContainer.new()
	_fenetre.add_child(cadre)
	var defilement := ScrollContainer.new()
	defilement.custom_minimum_size = Vector2(620, 480)
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cadre.add_child(defilement)
	_liste = VBoxContainer.new()
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override("separation", 6)
	defilement.add_child(_liste)

	for fiche in Fiches.lire():
		_ajouter(fiche)


func _ajouter(fiche: Dictionary) -> void:
	_texte("%s — %s" % [fiche["nom"], fiche["etat"]], 18)
	_texte(fiche["description"])
	_texte("%s %s" % [fiche["ou"], fiche["comment"]])
	var lieu = fiche["lieu"]
	if lieu is Array and lieu.size() == 3:
		var point := Vector3(lieu[0], lieu[1], lieu[2])
		var aller := Button.new()
		aller.name = "Aller_" + fiche["id"]
		aller.text = "Y aller"
		aller.focus_mode = Control.FOCUS_NONE
		aller.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		aller.pressed.connect(y_aller.bind(point))
		_liste.add_child(aller)
		var pancarte := Label3D.new()
		pancarte.name = "Pancarte_" + fiche["id"]
		pancarte.text = fiche["nom"]
		pancarte.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pancarte.pixel_size = 0.01
		pancarte.font_size = 48
		pancarte.outline_size = 12
		pancarte.position = point + Vector3.UP * 3.0
		add_child(pancarte)
	_liste.add_child(HSeparator.new())


func _texte(texte: String, taille := 0) -> void:
	var label := Label.new()
	label.text = texte
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if taille > 0:
		label.add_theme_font_size_override("font_size", taille)
	_liste.add_child(label)


func est_ouvert() -> bool:
	return _fenetre.visible


func basculer() -> void:
	_fenetre.visible = not _fenetre.visible
	if _fenetre.visible:
		add_to_group(GROUPE)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		remove_from_group(GROUPE)


## Le portail : pose le joueur au point demandé.
func y_aller(point: Vector3) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null:
		return
	joueur.global_position = point
	joueur.velocity = Vector3.ZERO
	if est_ouvert():
		basculer()


func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	var f2 := touche != null and touche.pressed and not touche.echo and touche.physical_keycode == KEY_F2
	if f2 or (est_ouvert() and evenement.is_action_pressed("pause")):
		basculer()
		get_viewport().set_input_as_handled()
