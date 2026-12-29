extends CanvasLayer
## =============================================================================
## fenetre_metier.gd — La fenêtre d'un poste de métier : choisir à gauche, faire à droite
## =============================================================================
## La base de fenetre_forge.gd et fenetre_graveur.gd : le cadre, les deux colonnes, la
## liste des matières et le bouton du bas. Chaque métier remplit les colonnes dans
## _remplir(). Fermeture : Échap, l'éloignement, ou l'ouverture d'une autre fenêtre.

const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const Metiers := preload("res://scripts/metiers.gd")
const PanneauMetier := preload("res://scripts/panneau_metier.gd")

## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"
const TAILLE := Vector2(860.0, 470.0)
const HAUT := 70.0
const GAUCHE := 370.0
const TAILLE_TEXTE := 13
const PALE := Color("#a39a86")
const ASSEZ := Color("#cfe0b0")
const MANQUE := Color("#ff8f73")
const CHOISI := Color("#5a4526")

var titre := ""
var verbe := ""   # le mot du bouton
var id_metier := ""

var panneau: PanelContainer
var bouton_agir: Button
var bouton_fermer: Button
var liste: VBoxContainer
var _detail: VBoxContainer
var _rang: Label
var _raison: Label
var _donnees: FournisseurJoueur
var _relecture_prevue := false

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	layer = 3
	_donnees = FournisseurJoueur.new(_joueur)
	_construire()
	panneau.visible = false
	_joueur.inventaire.change.connect(_sur_changement)
	_joueur.personnage.equipement.change.connect(_sur_changement)


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir() -> void:
	if est_ouverte():
		return
	_fermer_les_autres()
	add_to_group(GROUPE)
	panneau.visible = true
	_choisir_au_depart()
	get_node("/root/Debug").noter("fenetre", "ouverte : " + titre.to_lower())
	_rafraichir()


func fermer() -> void:
	if not est_ouverte():
		return
	remove_from_group(GROUPE)
	panneau.visible = false


## Ce qui est choisi quand la fenêtre s'ouvre.
func _choisir_au_depart() -> void:
	pass


## Remplit « liste » et « _detail », et règle le bouton du bas.
func _remplir() -> void:
	pass


## Le bouton du bas.
func agir() -> void:
	pass


# Un seul panneau à la fois : les autres se ferment, et en ouvrir un ferme celui-ci.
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


# Avant le HUD et le ciblage : Échap ne ferme que cette fenêtre.
func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


# --- L'affichage --------------------------------------------------------------------

# Travailler retire plusieurs matières de suite : une seule relecture.
func _sur_changement() -> void:
	if est_ouverte() and not _relecture_prevue:
		_relecture_prevue = true
		_rafraichir.call_deferred()


func _rafraichir() -> void:
	_relecture_prevue = false
	if not est_ouverte():
		return
	for boite: Container in [liste, _detail]:
		for enfant in boite.get_children():
			boite.remove_child(enfant)
			enfant.queue_free()
	_remplir()
	var fiche := Metiers.fiche_du_rang(self, id_metier)
	_rang.text = "%s : %s. %s" % [Metiers.NOMS[id_metier], Metiers.texte(self, id_metier), fiche["dit"]]


# Une ligne à choisir ; son texte est coupé s'il est trop long.
func _ligne(boite: Container, texte: String, couleur: Color, icone: String, choisie: bool, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.text = texte
	bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bouton.add_theme_font_size_override("font_size", TAILLE_TEXTE + 1)
	bouton.add_theme_constant_override("icon_max_width", 22)
	PanneauMetier.habiller(bouton, &"LigneObjet")
	for etat: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		bouton.add_theme_color_override(etat, couleur)
	if icone != "" and ResourceLoader.exists(icone):
		bouton.icon = load(icone)
	if choisie:
		var fond := StyleBoxFlat.new()
		fond.bg_color = CHOISI
		fond.border_color = PanneauMetier.TITRE
		fond.set_border_width_all(1)
		fond.set_corner_radius_all(3)
		fond.set_content_margin_all(5.0)
		for etat: String in ["normal", "hover", "pressed"]:
			bouton.add_theme_stylebox_override(etat, fond)
	bouton.pressed.connect(action)
	boite.add_child(bouton)
	return bouton


func _matiere(id: String, voulu: int) -> void:
	var objet := Catalogue.obtenir_objet(id)
	var possede: int = _joueur.inventaire.compter(id)
	var rangee := HBoxContainer.new()
	rangee.tooltip_text = str(objet["description"])
	rangee.mouse_filter = Control.MOUSE_FILTER_PASS
	rangee.add_theme_constant_override("separation", 8)
	_detail.add_child(rangee)
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(20, 20)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(str(objet["icone"])):
		image.texture = load(objet["icone"])
	rangee.add_child(image)
	var couleur := ASSEZ if possede >= voulu else MANQUE
	_mot(rangee, "%d / %d" % [possede, voulu], couleur).custom_minimum_size.x = 56.0
	_mot(rangee, objet["nom"], couleur)
	var ou := _mot(rangee, _d_ou_vient(id), PALE, TAILLE_TEXTE - 1)
	ou.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ou.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


# Comment l'obtenir, en trois mots : la recette dit aussi quoi aller faire.
func _d_ou_vient(id: String) -> String:
	if id == Metiers.reglages("prospecteur")["matiere"]:
		return "filon"
	var reglages := Metiers.reglages("equarrisseur")
	if id == reglages["unique"]["matiere"]:
		return "gardien, dragon ou boss"
	if id == reglages["acquis"]["matiere"]:
		return "tout corps dépecé"
	for facon: String in reglages["facons"]:
		if reglages["facons"][facon]["matiere"] == id:
			return "ennemi " + str(reglages["facons"][facon]["dit"])
	return {"pierre": "gros rocher", "buche": "arbre"}.get(id, "")


func _rubrique(texte: String) -> void:
	var titre := Label.new()
	titre.text = texte
	PanneauMetier.habiller(titre, &"Rubrique")
	_detail.add_child(titre)


func _mot(boite: Container, texte: String, couleur: Color, taille := TAILLE_TEXTE) -> Label:
	var mot := Label.new()
	mot.text = texte
	mot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mot.add_theme_font_size_override("font_size", taille)
	mot.add_theme_color_override("font_color", couleur)
	if boite is VBoxContainer:
		mot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boite.add_child(mot)
	return mot


# --- Construction ----------------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.name = "Panneau"
	panneau.add_to_group("panneaux")
	PanneauMetier.habiller(panneau, &"FenetrePleine")
	add_child(panneau)
	panneau.mouse_force_pass_scroll_events = false  # la molette ne zoome pas derrière
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panneau.custom_minimum_size = TAILLE
	panneau.offset_left = -TAILLE.x / 2.0
	panneau.offset_right = TAILLE.x / 2.0
	panneau.offset_top = HAUT
	panneau.offset_bottom = HAUT + TAILLE.y
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 14)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 8)
	marge.add_child(contenu)

	var entete := HBoxContainer.new()
	contenu.add_child(entete)
	var nom := Label.new()
	nom.text = titre
	nom.add_theme_font_size_override("font_size", 20)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PanneauMetier.habiller(nom, &"Titre")
	entete.add_child(nom)
	bouton_fermer = _bouton("Fermer", fermer)
	entete.add_child(bouton_fermer)

	var colonnes := HBoxContainer.new()
	colonnes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonnes.add_theme_constant_override("separation", 22)
	contenu.add_child(colonnes)
	liste = _colonne(colonnes, GAUCHE)
	_detail = _colonne(colonnes, TAILLE.x - GAUCHE - 50.0)
	_detail.add_theme_constant_override("separation", 5)

	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 16)
	contenu.add_child(bas)
	var textes := VBoxContainer.new()
	textes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bas.add_child(textes)
	_raison = _mot(textes, "", MANQUE)
	_rang = _mot(textes, "", PALE)
	bouton_agir = _bouton(verbe, agir)
	bouton_agir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bas.add_child(bouton_agir)
	BoutonCadre.habiller([bouton_fermer, bouton_agir] as Array[Button])


func _bouton(texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	return bouton


func _colonne(parent: Control, largeur: float) -> VBoxContainer:
	var defilement := ScrollContainer.new()
	defilement.custom_minimum_size.x = largeur
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(defilement)
	var colonne := VBoxContainer.new()
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	colonne.add_theme_constant_override("separation", 2)
	defilement.add_child(colonne)
	return colonne
