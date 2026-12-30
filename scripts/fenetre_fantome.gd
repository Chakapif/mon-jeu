extends CanvasLayer
## =============================================================================
## fenetre_fantome.gd — Un seul objet à prendre : à son ancien héros, ou dans un coffre
## =============================================================================
## Tout ce que le fantôme portait, rangé par emplacement et comparé à ce qu'on porte
## (choix_recompense.gd, la liste des récompenses de quête). « Plus tard » et Échap
## ferment sans rien perdre. Créée par fantomes_de_la_carte.gd, et par le coffre de l'aube du
## grand siège (coffre_de_l_aube.gd), qui change titre et phrase et appelle montrer().

## Le joueur a choisi [param cle].
signal pris(fantome: Dictionary, cle: String)

const ChoixRecompense := preload("res://scripts/choix_recompense.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const Registre := preload("res://scripts/registre_fantomes.gd")
const GROUPE := &"fenetres_ouvertes"  # Échap la ferme au lieu d'ouvrir le menu

var titre := "Ton ancien héros"
var phrase := "Un seul objet : le reste part avec lui."
var panneau: PanelContainer
var liste: ChoixRecompense
var bouton_prendre: Button
var bouton_plus_tard: Button

var _message: Label
var _fantome := {}


func _ready() -> void:
	layer = 3
	_construire()
	panneau.visible = false


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir(fantome: Dictionary) -> void:
	_fantome = fantome
	montrer(Registre.objets(fantome))


func montrer(objets: Array[String]) -> void:
	_fermer_les_autres()
	_message.text = phrase
	liste.proposer(objets, 0)
	bouton_prendre.disabled = true
	add_to_group(GROUPE)
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : %s" % titre.to_lower())


func fermer() -> void:
	remove_from_group(GROUPE)
	panneau.visible = false


func dire(texte: String) -> void:
	_message.text = texte


# Un seul panneau à la fois, comme le coffre personnel.
func _fermer_les_autres() -> void:
	var monde := get_tree().get_first_node_in_group("joueur").get_parent()
	for nom in ["Dialogue", "Boutique", "Carte"]:
		var autre := monde.get_node_or_null(nom)
		if autre != null:
			autre.fermer()
	var hud := monde.get_node_or_null("Hud")
	if hud != null:
		hud._fermer_tous_les_panneaux()
		if not hud.panneau_ouvert_change.is_connected(fermer):
			hud.panneau_ouvert_change.connect(fermer)
	var carte := monde.get_node_or_null("Carte")
	if carte != null and not carte.ouverte.is_connected(fermer):
		carte.ouverte.connect(fermer)


func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.add_to_group("panneaux")
	panneau.theme_type_variation = &"FenetrePleine"  # la liste ne se lit pas au travers
	panneau.mouse_force_pass_scroll_events = false
	add_child(panneau)
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.offset_top = 62.0
	panneau.offset_bottom = 62.0
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 12)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 8)
	marge.add_child(contenu)
	var entete := Label.new()
	entete.text = titre
	entete.theme_type_variation = &"Titre"
	entete.add_theme_font_size_override("font_size", 20)
	contenu.add_child(entete)
	_message = Label.new()
	_message.add_theme_color_override("font_color", Color("#b9cbd8"))
	contenu.add_child(_message)
	liste = ChoixRecompense.new()
	contenu.add_child(liste)
	liste.change.connect(func() -> void: bouton_prendre.disabled = liste.choisi() == "")
	var boutons := HBoxContainer.new()
	boutons.alignment = BoxContainer.ALIGNMENT_END
	boutons.add_theme_constant_override("separation", 10)
	contenu.add_child(boutons)
	bouton_plus_tard = _bouton(boutons, "Plus tard", fermer)
	bouton_prendre = _bouton(boutons, "Prendre", func() -> void: pris.emit(_fantome, liste.choisi()))
	BoutonCadre.habiller([bouton_plus_tard, bouton_prendre])


func _bouton(parent: Node, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	parent.add_child(bouton)
	return bouton
