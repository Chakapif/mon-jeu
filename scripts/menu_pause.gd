extends CanvasLayer
## =============================================================================
## menu_pause.gd — Échap : reprendre, changer de carte ou quitter
## =============================================================================
## Créé par main.gd. Écrit aussi le nom de la carte, en petit, sous la minimap.
## Une page Options, là où il y a de quoi régler : le style de l'interface (système
## « themes_interface »), la qualité de l'image (« reglages_image ») et les volumes
## (« sons_provisoires »), les touches du joueur (« touches_du_joueur », page_touches.gd).
## Échap n'ouvre le menu que s'il n'a rien d'autre à faire : ni panneau, ni
## dialogue, ni carte, ni boutique ouverte, ni cible à lâcher. Le jeu est en
## pause tant qu'il est là.

const Cartes := preload("res://scripts/cartes.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const AfficheFps := preload("res://scripts/affiche_fps.gd")
const ReglagesImage := preload("res://scripts/reglages_image.gd")
const RelanceRendu := preload("res://scripts/relance_rendu.gd")
const Signaler := preload("res://scripts/signaler.gd")
const PageTouches := preload("res://scripts/page_touches.gd")
const SYSTEME_TOUCHES := "touches_du_joueur"
const MARGE_DES_OPTIONS := 140.0  # le cadre, « Retour » et un peu d'air, dans l'écran de 720 de haut
const Credits := preload("res://scripts/livraison/credits.gd")
## Une réglette par clé de sons.gd (BUS).
const VOLUMES := {"voix": "Voix", "bruitages": "Effets", "ambiance": "Ambiance", "musique": "Musique"}

var _carte: String
var _fond: ColorRect
var _reprendre: Button
var _page: VBoxContainer     # reprendre, changer de carte, quitter
var _options: VBoxContainer  # null s'il n'y a rien à régler sur cette carte
var _page_options: VBoxContainer  # ce qui se voit : les réglages qui défilent, « Retour » dessous
var _defile: ScrollContainer
var _page_touches: VBoxContainer  # Options > Touches ; null sans « touches_du_joueur »


func _init(carte := "jeu") -> void:
	_carte = carte
	name = "MenuPause"
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_to_group(&"moments_calmes")
	var nom := Label.new()
	nom.name = "NomCarte"
	nom.text = Cartes.CARTES[_carte]["nom"]
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nom.add_theme_font_size_override("font_size", 13)
	nom.add_theme_constant_override("outline_size", 3)
	nom.add_theme_color_override("font_outline_color", Color.BLACK)
	var zone := get_tree().get_first_node_in_group("zone_minimap")
	if zone != null:
		zone.add_child(nom)
		zone.move_child(nom, 1)  # juste sous la minimap, avant les boutons
	else:
		add_child(nom)

	_fond = ColorRect.new()
	_fond.name = "Fond"
	_fond.color = Color(0.0, 0.0, 0.0, 0.5)
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fond.visible = false  # arrête aussi les clics : on n'attaque pas à travers
	add_child(_fond)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fond.add_child(centre)
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = &"FenetreMenu"
	ThemeInterface.habiller(cadre, "menu")
	centre.add_child(cadre)
	_page = _colonne(cadre)
	_reprendre = _bouton(_page, "Reprendre", fermer)
	var image := get_tree().get_first_node_in_group(ReglagesImage.GROUPE)
	if ThemeInterface.actif() or image != null or Catalogue.systeme_actif(SYSTEME_TOUCHES):
		_bouton(_page, "Options", montrer_les_options.bind(true))
		_creer_les_options(cadre, image)
	var signaler := _bouton(_page, String(Signaler.donnees().get("bouton", "Signaler un problème")),
		func() -> void: Signaler.signaler(self, _fond, "Échap, carte %s" % _carte))
	signaler.name = "Signaler"
	_bouton(_page, "Changer de carte", changer_de_carte)
	_bouton(_page, "Crédits", _credits)
	_bouton(_page, "Quitter", _quitter)


func _colonne(cadre: Control) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = 260
	colonne.add_theme_constant_override("separation", 10)
	cadre.add_child(colonne)
	return colonne


# La page Options : le style de l'interface et la qualité de l'image, selon la carte. Plus haute
# que l'écran, elle défile ; « Retour » reste toujours en vue.
func _creer_les_options(cadre: Control, image: Node) -> void:
	_page_options = _colonne(cadre)
	_page_options.name = "PageOptions"
	_defile = ScrollContainer.new()
	_defile.name = "Defile"
	_defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_defile.follow_focus = true
	_page_options.add_child(_defile)
	_options = _colonne(_defile)
	_options.name = "Options"
	_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voir_les_options(false)
	if Catalogue.systeme_actif(SYSTEME_TOUCHES):
		_bouton(_options, "Touches", montrer_les_touches.bind(true)).name = "Touches"
	if ThemeInterface.actif():
		_creer_les_styles()
	if image != null:
		_creer_la_qualite(image)
		if ReglagesImage.listes.has("ombres"):
			_creer_les_ombres(image)
		_options.add_child(RelanceRendu.creer_le_reglage(get_node("/root/Debug")))
	if Catalogue.systeme_actif(AfficheFps.SYSTEME):
		_options.add_child(AfficheFps.case())
	if Catalogue.systeme_actif("noms_au_dessus"):
		_options.add_child(load("res://scripts/barres_plates.gd").case_des_noms())
	if Catalogue.systeme_actif("sons_provisoires"):
		_creer_les_volumes()
	_bouton(_page_options, "Retour", montrer_les_options.bind(false)).name = "Retour"
	if Catalogue.systeme_actif(SYSTEME_TOUCHES):
		_page_touches = PageTouches.new()
		_page_touches.visible = false
		cadre.add_child(_page_touches)
		_page_touches.retour.connect(montrer_les_touches.bind(false))


func _titre(texte: String) -> void:
	var titre := Label.new()
	titre.theme_type_variation = &"Titre"
	titre.add_theme_font_size_override("font_size", 20)
	titre.text = texte
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_options.add_child(titre)


# Un bouton par style ; celui qui est en place reste enfoncé.
func _creer_les_styles() -> void:
	_titre("Style de l'interface")
	var habillage: Node = get_parent().get_node("ThemeInterface")
	var groupe := ButtonGroup.new()
	for style: Dictionary in habillage.themes:
		var bouton := _bouton(_options, style["nom"], habillage.choisir.bind(style["id"]))
		bouton.name = "Style_" + style["id"]
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.set_pressed_no_signal(style["id"] == habillage.actuel())
		habillage.change.connect(func(id: String) -> void: bouton.set_pressed_no_signal(id == style["id"]))


# Les niveaux côte à côte, chacun avec ce qu'il fait ; F1 les propose aussi.
func _creer_la_qualite(image: Node) -> void:
	_titre("Qualité de l'image")
	var rangee := HBoxContainer.new()
	rangee.name = "Qualite"
	rangee.add_theme_constant_override("separation", 8)
	_options.add_child(rangee)
	var groupe := ButtonGroup.new()
	for niveau: Dictionary in ReglagesImage.listes["finesses"]:
		var bouton := _bouton(rangee, "%s\n%s" % [niveau["nom"], niveau["aide"]], image.choisir.bind("finesses", niveau["id"]))
		bouton.name = "Qualite_" + niveau["id"]
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.set_pressed_no_signal(niveau["id"] == image.choisi("finesses"))
		image.change.connect(func(sorte: String, id: String) -> void:
			if sorte == "finesses":
				bouton.set_pressed_no_signal(id == niveau["id"]))


# Les ombres : un seul réglage, à côté de la qualité.
func _creer_les_ombres(image: Node) -> void:
	_titre("Ombres")
	var rangee := HBoxContainer.new()
	rangee.name = "Ombres"
	rangee.add_theme_constant_override("separation", 8)
	_options.add_child(rangee)
	var groupe := ButtonGroup.new()
	for niveau: Dictionary in ReglagesImage.listes["ombres"]:
		var bouton := _bouton(rangee, "%s\n%s" % [niveau["nom"], niveau["aide"]], image.choisir.bind("ombres", niveau["id"]))
		bouton.name = "OmbresImage_" + niveau["id"]
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.set_pressed_no_signal(niveau["id"] == image.choisi("ombres"))
		image.change.connect(func(sorte: String, id: String) -> void:
			if sorte == "ombres":
				bouton.set_pressed_no_signal(id == niveau["id"]))


func _creer_les_volumes() -> void:
	var sons := get_node("/root/Sons")
	var grille := GridContainer.new()
	grille.name = "Volumes"
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 12)
	for nom: String in VOLUMES:
		var texte := Label.new()
		texte.text = VOLUMES[nom]
		grille.add_child(texte)
		var reglette := HSlider.new()
		reglette.name = "Volume_" + nom
		reglette.max_value = 1.0
		reglette.step = 0.05
		reglette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reglette.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		reglette.set_value_no_signal(sons.obtenir_volume(nom))
		reglette.value_changed.connect(func(valeur: float) -> void: sons.definir_volume(nom, valeur, false))
		grille.add_child(reglette)
	_options.add_child(grille)


func montrer_les_options(oui: bool) -> void:
	if not oui and _options.has_node("Volumes"):
		get_node("/root/Sons").garder_les_volumes()
	if _page_touches != null:
		_page_touches.visible = false
	_page.visible = not oui
	_voir_les_options(oui)
	(_page_options.get_node("Retour") if oui else _reprendre).grab_focus()


# La page Options, pas plus haute que l'écran : ses réglages défilent au-dessus de « Retour ».
func _voir_les_options(oui: bool) -> void:
	_options.visible = oui
	_page_options.visible = oui
	if oui:
		_defile.custom_minimum_size.y = minf(_options.get_combined_minimum_size().y,
			get_viewport().get_visible_rect().size.y - MARGE_DES_OPTIONS)


## Options > Touches, ou le retour aux Options.
func montrer_les_touches(oui: bool) -> void:
	get_node("/root/Debug").noter("touches", "Options > Touches %s" % ("ouvert" if oui else "fermé"))
	_voir_les_options(not oui)
	_page_touches.visible = oui
	if not oui:
		(_options.get_node("Touches") as Button).grab_focus()


func est_ouvert() -> bool:
	return _fond != null and _fond.visible


## Le jeu est arrêté derrière : c'est un bon moment pour préparer les matières (matieres/preparation.gd).
func est_calme() -> bool:
	return est_ouvert() and Catalogue.systeme_actif("effets_prepares")


func ouvrir() -> void:
	_fond.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_reprendre.grab_focus()


func fermer() -> void:
	if _page_touches != null and _page_touches.visible:
		montrer_les_touches(false)
	if _options != null and _options.visible:
		montrer_les_options(false)
	_fond.visible = false
	get_tree().paused = false


func changer_de_carte() -> void:
	get_node("/root/Debug").noter("carte", "retour à l'accueil, par le menu de pause (%s)" % _carte)
	fermer()
	get_node("/root/Sauvegarde").conclure()
	Cartes.aller(get_tree(), Cartes.ACCUEIL)


func _credits() -> void:
	get_node("/root/Debug").noter("interface", "bouton Crédits, menu de pause (%s)" % _carte)
	Credits.ouvrir(self)


func _quitter() -> void:
	get_node("/root/Debug").noter("carte", "le jeu se ferme, par le menu de pause (%s)" % _carte)
	fermer()
	get_node("/root/Sauvegarde").conclure()
	load("res://scripts/dossier_de_test.gd").quitter(get_tree())


func _input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("pause"):
		return
	if est_ouvert() and _page_touches != null and _page_touches.visible:
		montrer_les_touches(false)
	elif est_ouvert() and _options != null and _options.visible:
		montrer_les_options(false)
	elif est_ouvert():
		fermer()
	elif _libre():
		ouvrir()
	else:
		return
	get_viewport().set_input_as_handled()


# Vrai si Échap n'a rien à fermer ailleurs.
func _libre() -> bool:
	var ciblage := get_parent().get_node_or_null("Player/Ciblage")
	return not fenetre_ouverte() and (ciblage == null or ciblage.cible_actuelle() == null)


## Vrai si une fenêtre du jeu est ouverte (ce menu à part).
func fenetre_ouverte() -> bool:
	var monde := get_parent()
	var hud := monde.get_node_or_null("Hud")
	var dialogue := monde.get_node_or_null("Dialogue")
	var grande_carte := monde.get_node_or_null("Carte")
	var boutique := monde.get_node_or_null("Boutique")
	return ((hud != null and hud.panneau_ouvert != null)
		or (dialogue != null and dialogue.est_ouvert())
		or (grande_carte != null and grande_carte.est_ouverte())
		or (boutique != null and boutique.est_ouvert())
		or not get_tree().get_nodes_in_group("fenetres_ouvertes").is_empty())


func _bouton(parent: Control, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.custom_minimum_size.y = 40
	bouton.pressed.connect(action)
	BoutonCadre.habiller([bouton])
	parent.add_child(bouton)
	return bouton
