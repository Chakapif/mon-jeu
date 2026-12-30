extends CanvasLayer
## =============================================================================
## fenetre_train.gd — Le chauffeur prévient, et on choisit : partir ou rester
## =============================================================================
## Une seule destination : son avertissement tout de suite. Plusieurs : d'abord la
## liste. « Rester ici » est toujours le choix par défaut : Entrée, Échap ou s'éloigner
## reviennent à rester. Le reste des fenêtres se ferme (main.gd, une seule à la fois).

signal choisie(destination: Dictionary)

const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const Accueil := preload("res://scripts/accueil.gd")
const GROUPE := &"fenetres_ouvertes"
const LARGEUR := 460.0
const TROP_LOIN := 7.0  # m du chauffeur

var panneau: PanelContainer
var titre: Label
var texte: Label
var boutons: VBoxContainer


func _ready() -> void:
	layer = 3
	panneau = PanelContainer.new()
	panneau.visible = false
	add_child(panneau)
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.grow_vertical = Control.GROW_DIRECTION_BOTH
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 14)
	panneau.add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = LARGEUR
	colonne.add_theme_constant_override("separation", 12)
	marge.add_child(colonne)
	titre = Label.new()
	titre.add_theme_font_size_override("font_size", 20)
	colonne.add_child(titre)
	texte = Label.new()
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.custom_minimum_size.x = LARGEUR
	colonne.add_child(texte)
	boutons = VBoxContainer.new()
	boutons.add_theme_constant_override("separation", 8)
	colonne.add_child(boutons)


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir(destinations: Array, chauffeur: String) -> void:
	titre.text = chauffeur
	add_to_group(GROUPE)
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : le train")
	if destinations.size() == 1:
		_prevenir(destinations[0])
		return
	texte.text = "Où veux-tu aller ?"
	_vider()
	_bouton("Rester ici", fermer).grab_focus()
	for destination: Dictionary in destinations:
		_bouton(destination["nom"], _prevenir.bind(destination))


func fermer() -> void:
	if not est_ouverte():
		return
	remove_from_group(GROUPE)
	panneau.visible = false


# Ce qui attend de l'autre côté, puis le choix.
func _prevenir(destination: Dictionary) -> void:
	var etat := Accueil.etat_sauvegarde(get_node("/root/Sauvegarde").chemin_de(destination["carte"]))
	texte.text = String(destination["texte"]).replace("{etat}", etat)
	_vider()
	_bouton("Rester ici", fermer).grab_focus()
	_bouton("Partir quand même", func() -> void:
		fermer()
		choisie.emit(destination))


func _vider() -> void:
	for bouton in boutons.get_children():
		boutons.remove_child(bouton)
		bouton.queue_free()


func _bouton(nom: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = nom
	bouton.custom_minimum_size.y = 36
	bouton.pressed.connect(action)
	BoutonCadre.habiller([bouton])
	boutons.add_child(bouton)
	return bouton


func _process(_delta: float) -> void:
	if not est_ouverte():
		return
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	var chauffeur: Node3D = get_parent().chauffeur
	if joueur == null or joueur.global_position.distance_to(chauffeur.global_position) > TROP_LOIN:
		fermer()


# Avant le HUD et le menu : Échap ne ferme que cette fenêtre.
func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()
