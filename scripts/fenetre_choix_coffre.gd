extends CanvasLayer
## =============================================================================
## fenetre_choix_coffre.gd — Un objet à prendre parmi ceux d'un coffre
## =============================================================================
## Créée par coffre_de_camp.gd. La liste est celle des récompenses de quête
## (choix_recompense.gd). Se ferme avec Échap, en s'éloignant ou avec « Plus tard » :
## les mêmes objets attendent.

signal pris(cle: String)
signal ouverture_change(ouverte: bool)

const FenetreCoffre := preload("res://scripts/fenetre_coffre.gd")
const ChoixRecompense := preload("res://scripts/choix_recompense.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const HAUT := 90.0
const PHRASE := "Un seul est pour toi : choisis"
const SAC_PLEIN := "Ton sac est plein : fais de la place, puis reviens"

var titre := "Le coffre"
var panneau: PanelContainer
var choix: ChoixRecompense
var phrase: Label
var bouton_prendre: Button
var bouton_fermer: Button


func _ready() -> void:
	layer = 3
	_construire()
	panneau.visible = false


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir(cles: Array[String]) -> void:
	if est_ouverte():
		return
	FenetreCoffre.fermer_les_autres(self)
	add_to_group(FenetreCoffre.GROUPE)
	choix.proposer(cles, 0)
	panneau.visible = true
	_actualiser()
	get_node("/root/Debug").noter("fenetre", "ouverte : %s, %s" % [titre.to_lower(), ", ".join(cles)])
	ouverture_change.emit(true)


func fermer() -> void:
	if not est_ouverte():
		return
	remove_from_group(FenetreCoffre.GROUPE)
	panneau.visible = false
	ouverture_change.emit(false)


# Avant le HUD et le ciblage : Échap ne ferme que cette fenêtre.
func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


func _prendre() -> void:
	var cle := choix.choisi()
	if cle == "" or not _tient(cle):
		_actualiser()
		return
	fermer()
	pris.emit(cle)


func _tient(cle: String) -> bool:
	return get_node("/root/Joueur").inventaire.peut_recevoir(cle)


func _actualiser() -> void:
	var cle := choix.choisi()
	var plein := cle != "" and not _tient(cle)
	bouton_prendre.disabled = cle == ""
	phrase.text = SAC_PLEIN if plein else PHRASE
	phrase.add_theme_color_override("font_color", Color(1.0, 0.7, 0.4) if plein else Color.WHITE)


func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.theme_type_variation = &"FenetrePleine"  # la liste ne se lit pas au travers
	ThemeInterface.habiller(panneau, "coffre")
	panneau.add_to_group("panneaux")
	panneau.mouse_force_pass_scroll_events = false
	add_child(panneau)
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.offset_top = HAUT
	panneau.offset_bottom = HAUT
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 12)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 10)
	marge.add_child(contenu)
	var entete := Label.new()
	entete.text = titre
	entete.theme_type_variation = &"Titre"
	entete.add_theme_font_size_override("font_size", 20)
	contenu.add_child(entete)
	phrase = Label.new()
	contenu.add_child(phrase)
	choix = ChoixRecompense.new()
	choix.change.connect(_actualiser)
	contenu.add_child(choix)
	var boutons := HBoxContainer.new()
	boutons.alignment = BoxContainer.ALIGNMENT_END
	boutons.add_theme_constant_override("separation", 12)
	contenu.add_child(boutons)
	bouton_fermer = _bouton(boutons, "Plus tard", fermer)
	bouton_prendre = _bouton(boutons, "Prendre", _prendre)
	BoutonCadre.habiller([bouton_fermer, bouton_prendre])


func _bouton(parent: Control, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	parent.add_child(bouton)
	return bouton
