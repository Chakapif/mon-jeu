extends CanvasLayer
## =============================================================================
## fenetre_montreur.gd — Chez le montreur de l'arène : que veux-tu voir ?
## =============================================================================
## S'ouvre au clic droit sur un personnage « montreur » (dialogue.gd). Un onglet par thème
## (« onglets » de montrer.json), et dans chacun, ses groupes. Le premier est à la galerie :
## ce qui attend un choix, puis l'avant/après qui en attend un, puis ce qui est choisi. Le
## dernier onglet ouvert est retenu, même d'une partie à l'autre (user://). Un sujet sans
## modèle n'y est pas (exposition.gd). Un clic fait venir le sujet dans l'arène
## (exposition.gd) et ferme la fenêtre.
## Aucun modèle n'est chargé ici. Les petites images du jeu sont faites d'avance
## (outils/vignettes_montreur.gd). Celles de la galerie arrivent déjà réduites, une par une et
## seulement pour les lignes qu'on voit. Sans image, un cadre vide.
## Ferment aussi : Échap, l'éloignement, une autre fenêtre.

signal noter_demande   # le bouton « Noter les modèles » (fenetre_noter.gd)

const Mots := preload("res://scripts/mots_proches.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const Liaison := preload("res://scripts/galerie/liaison.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Montrer := preload("res://scripts/montrer.gd")
## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"
const PORTEE_FERMETURE := 5.0   # m
const TAILLE := Vector2(700.0, 500.0)  # entre le panneau de gauche et la liste « À tester » à droite, en 1280 de large
const BAS := 180.0              # au-dessus des phrases du récit (histoire.gd), elles-mêmes au-dessus des sorts
const VIGNETTE := Vector2(72.0, 54.0)
const TEXTE := 14
const ACCUEIL := "Bienvenue dans l'arène. Dis-moi ce que tu veux voir, je le fais venir. Rien ne te fera de mal ici."
const A_CHOISIR := "À toi de choisir"
const AVANT_APRES := "Avant, après"
const CHOISIS := "Déjà choisis"
const GALERIE := "À choisir"    # l'onglet de la galerie, toujours le premier
const AUTRES := "Autres"        # pour qui ne dit pas son thème, toujours le dernier
const RIEN_A_CHOISIR := "Rien à choisir pour l'instant. Tu peux revoir ce que tu as choisi, ou ce qui est déjà dans le jeu."
const VIDE := Color("#2b2723")

## Où est retenu le dernier onglet ouvert. Un test met le sien.
static var memoire := "user://montreur.cfg"

var panneau: PanelContainer
var recherche: LineEdit

var _arene: Node3D
var _pnj: Node3D
var _nom: Label
var _phrase: Label
var _mots: VBoxContainer     # ce que dit le montreur, au-dessus des onglets
var _onglets: TabContainer
var _retenu := ""            # le dernier onglet qu'il a ouvert
var _rangement := false      # les onglets se refont : ce n'est pas lui qui choisit
var _images := {}        # adresse -> texture : une image lue ne se relit pas
var _tour := 0           # change à chaque liste : les images en retard se jettent
var _pause_posee := false


func _init(arene: Node3D) -> void:
	_arene = arene
	name = "FenetreMontreur"
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var lu := ConfigFile.new()
	if lu.load(memoire) == OK:
		_retenu = str(lu.get_value("liste", "onglet", ""))
	_construire()
	panneau.visible = false
	_arene.exposition.sujets_lus.connect(_remplir)
	_brancher.call_deferred()


# Les autres fenêtres sont à la carte, qui n'est pas encore prête.
func _brancher() -> void:
	var carte := _arene.get_parent()
	if not carte.has_node("Dialogue"):
		return
	carte.get_node("Dialogue").montreur_demande.connect(ouvrir)
	carte.get_node("Dialogue").conversation_ouverte.connect(fermer)
	carte.get_node("Dialogue").commerce_demande.connect(fermer.unbind(1))
	if carte.has_node("Hud"):
		carte.get_node("Hud").panneau_ouvert_change.connect(fermer)
	if carte.has_node("Carte"):
		carte.get_node("Carte").ouverte.connect(fermer)


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir(pnj: Node3D) -> void:
	for nom in ["Dialogue", "Boutique", "Carte"]:
		var autre := _arene.get_parent().get_node_or_null(nom)
		if autre != null:
			autre.fermer()
	if _arene.get_parent().has_node("Hud"):
		_arene.get_parent().get_node("Hud")._fermer_tous_les_panneaux()
	_arene.exposition.fermer_le_panneau()
	_pnj = pnj
	add_to_group(GROUPE)
	_nom.text = Catalogue.obtenir_pnj(pnj.id_pnj)["nom"]
	_phrase.text = ACCUEIL
	recherche.text = ""
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : montreur, %s" % _nom.text)
	if _arene.exposition.sujets.is_empty():
		_mot("Un instant…")
	else:
		_remplir()
	_arene.exposition.relire()


## L'onglet qu'il trouvera en l'ouvrant, sans toucher à celui qu'il a retenu dans son fichier.
func ouvrir_sur(onglet: String) -> void:
	if not est_ouverte():
		_retenu = onglet


func fermer() -> void:
	if not est_ouverte():
		return
	recherche.release_focus()
	_tour += 1
	remove_from_group(GROUPE)
	panneau.visible = false
	_pnj = null


func _exit_tree() -> void:
	_lever_la_pause()


func _process(_delta: float) -> void:
	if not est_ouverte():
		return
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or not is_instance_valid(_pnj) \
			or heros.global_position.distance_to(_pnj.global_position) > PORTEE_FERMETURE:
		fermer()


# Avant le menu et le ciblage : Échap ne ferme que cette fenêtre. Cliquer hors de la
# recherche rend le clavier au héros.
func _input(evenement: InputEvent) -> void:
	if not est_ouverte():
		return
	if evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()
	elif recherche.has_focus():
		var clic := evenement as InputEventMouseButton
		var touche := evenement as InputEventKey
		if clic != null and clic.pressed and not recherche.get_global_rect().has_point(clic.position):
			recherche.release_focus()
		elif touche != null and touche.pressed and touche.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			recherche.release_focus()
			get_viewport().set_input_as_handled()


# Pendant qu'on écrit, le jeu attend : les lettres ne font pas marcher le héros.
func _poser_la_pause() -> void:
	if not get_tree().paused:
		_pause_posee = true
		get_tree().paused = true


func _lever_la_pause() -> void:
	if _pause_posee:
		_pause_posee = false
		get_tree().paused = false


# --- La liste ---------------------------------------------------------------------------------

## Les onglets dans l'ordre : [thème, [[groupe, [sujets]], …]]. Sans ceux qui sont vides.
func onglets() -> Array:
	var faits := {GALERIE: {}}
	for theme: String in Montrer.donnees().get("onglets", []):
		faits[theme] = {}
	for rubrique: Array in _rubriques():
		for sujet: Dictionary in rubrique[1]:
			var theme: String = GALERIE if not sujet.has("vitrine") else sujet.get("theme", "") if sujet.get("theme", "") != "" else AUTRES
			faits.get_or_add(theme, {}).get_or_add(rubrique[0], []).append(sujet)
	if faits.has(AUTRES):
		var autres: Dictionary = faits[AUTRES]
		faits.erase(AUTRES)
		faits[AUTRES] = autres
	return faits.keys().filter(func(theme: String) -> bool: return not faits[theme].is_empty()).map(
		func(theme: String) -> Array: return [theme, faits[theme].keys().map(
			func(groupe: String) -> Array: return [groupe, faits[theme][groupe]])])


## Les rubriques dans l'ordre des onglets : [titre, [sujets]]. Sans celles qui sont vides.
func rubriques() -> Array:
	var toutes := []
	for onglet: Array in onglets():
		toutes.append_array(onglet[1])
	return toutes


## L'onglet à l'écran.
func onglet_ouvert() -> String:
	var page := _onglets.get_current_tab_control()
	return page.get_meta("onglet") if page != null else ""


func _rubriques() -> Array:
	var cherche := Mots.simple(recherche.text)
	var retenus: Array = _arene.exposition.sujets.filter(func(sujet: Dictionary) -> bool:
		return cherche == "" or cherche in Mots.simple("%s %s" % [sujet["titre"],
			" ".join(sujet["candidats"].map(func(c: Dictionary) -> String: return c["nom"]))]))
	var ranges := {A_CHOISIR: [], AVANT_APRES: [], CHOISIS: []}
	for sujet: Dictionary in retenus:
		var ou: String = sujet["groupe"] if sujet.has("vitrine") else CHOISIS if sujet["complet"] \
			else AVANT_APRES if sujet.has("comparer") else A_CHOISIR
		ranges.get_or_add(ou, []).append(sujet)
	return ranges.keys().filter(func(titre: String) -> bool: return not ranges[titre].is_empty()).map(
		func(titre: String) -> Array: return [titre, ranges[titre]])


func _remplir() -> void:
	if not est_ouverte():
		return
	_rangement = true
	_vider()
	if _arene.exposition.manque != "":
		_mot(_arene.exposition.manque)
	var toutes := onglets()
	if toutes.is_empty():
		_mot("Rien de ce nom.")
	elif not VersionJoueurs.actif() and _arene.exposition.manque == "" and recherche.text == "" and toutes[0][0] != GALERIE:
		_mot(RIEN_A_CHOISIR)
	var ouvert := 0
	for onglet: Array in toutes:
		var page := ScrollContainer.new()
		page.name = onglet[0].validate_node_name()
		page.set_meta("onglet", onglet[0])
		page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var liste := VBoxContainer.new()
		liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_child(liste)
		var nombre := 0
		for rubrique: Array in onglet[1]:
			var titre := _mot("%s (%d)" % [rubrique[0], rubrique[1].size()], liste)
			titre.theme_type_variation = &"Rubrique"
			nombre += rubrique[1].size()
			for sujet: Dictionary in rubrique[1]:
				_ligne(sujet, liste)
		_onglets.add_child(page)
		_onglets.set_tab_title(page.get_index(), "%s (%d)" % [onglet[0], nombre])
		if onglet[0] == _retenu:
			ouvert = page.get_index()
	if _onglets.get_tab_count() > 0:
		_onglets.current_tab = ouvert
	_rangement = false
	_charger_les_images()


func _vider() -> void:
	_tour += 1
	for ancien in _mots.get_children() + _onglets.get_children():
		ancien.free()


# Il clique un onglet : on le retient, et il le retrouvera.
func _onglet_choisi(_rang: int) -> void:
	if _rangement:
		return
	_retenu = onglet_ouvert()
	var garde := ConfigFile.new()
	garde.set_value("liste", "onglet", _retenu)
	garde.save(memoire)
	get_node("/root/Debug").noter("fenetre", "montreur : onglet « %s »" % _retenu)


func _ligne(sujet: Dictionary, liste: VBoxContainer) -> void:
	var bouton := Button.new()
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.theme_type_variation = &"LigneObjet"
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.custom_minimum_size.y = VIGNETTE.y + 8.0
	bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bouton.add_theme_font_size_override("font_size", TEXTE)
	bouton.add_theme_constant_override("icon_max_width", int(VIGNETTE.x))
	bouton.icon = _cadre_vide()
	bouton.text = "%s%s" % [sujet["titre"], _reponse(sujet)]
	bouton.set_meta("sujet", sujet["id"])
	if sujet.has("image"):
		if ResourceLoader.exists(sujet["image"]):
			bouton.icon = load(sujet["image"])
	elif sujet.get("vignette", "") != "":
		bouton.set_meta("vignette", sujet["vignette"])
		if _images.has(sujet["vignette"]):
			bouton.icon = _images[sujet["vignette"]]
	bouton.pressed.connect(choisir.bind(sujet["id"]))
	liste.add_child(bouton)


# « , pris : le nez fort », pour un sujet déjà choisi.
static func _reponse(sujet: Dictionary) -> String:
	if sujet["aucun"]:
		return "  (aucun, cherche encore)"
	var pris: Array = sujet["candidats"].filter(func(c: Dictionary) -> bool: return c["reponse"] == "prends").map(
		func(c: Dictionary) -> String: return c["nom"])
	return "  (pris : %s)" % ", ".join(pris) if not pris.is_empty() else ""


## Un clic sur une ligne.
func choisir(id: String) -> void:
	fermer()
	_arene.exposition.montrer_sujet(id)


# Une à la fois, de haut en bas, et seulement ce qui est à l'écran : ouvrir la fenêtre ne
# coûte rien de plus que ses textes.
func _charger_les_images() -> void:
	var tour := _tour
	await get_tree().process_frame
	while tour == _tour and is_inside_tree():
		var suivante: Button = null
		var page := _onglets.get_current_tab_control()
		for ligne in page.get_child(0).get_children() if page != null else []:
			if ligne is Button and ligne.has_meta("vignette") and not _images.has(ligne.get_meta("vignette")) \
					and page.get_global_rect().intersects(ligne.get_global_rect()):
				suivante = ligne
				break
		if suivante == null:
			await get_tree().create_timer(0.2).timeout  # la suite, si on fait défiler
			continue
		var adresse: String = suivante.get_meta("vignette")
		var image := Liaison.lire_l_image(await _arene.exposition.liaison.fichier(adresse))
		_images[adresse] = ImageTexture.create_from_image(image) if image != null else _cadre_vide()
		if tour == _tour and is_instance_valid(suivante):
			suivante.icon = _images[adresse]


func _cadre_vide() -> Texture2D:
	if not _images.has(""):
		var gris := Image.create(int(VIGNETTE.x), int(VIGNETTE.y), false, Image.FORMAT_RGB8)
		gris.fill(VIDE)
		_images[""] = ImageTexture.create_from_image(gris)
	return _images[""]


func _mot(texte: String, dans: VBoxContainer = null) -> Label:
	var mot := Label.new()
	mot.text = texte
	mot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mot.add_theme_font_size_override("font_size", TEXTE)
	(dans if dans != null else _mots).add_child(mot)
	return mot


# --- Construction -------------------------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.theme_type_variation = &"FenetrePleine"
	panneau.mouse_force_pass_scroll_events = false  # la molette ne zoome pas derrière
	ThemeInterface.habiller(panneau, "montreur")
	panneau.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panneau.offset_left = -TAILLE.x / 2.0
	panneau.offset_right = TAILLE.x / 2.0
	panneau.offset_top = -BAS - TAILLE.y
	panneau.offset_bottom = -BAS
	add_child(panneau)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 8)
	panneau.add_child(colonne)
	var haut := HBoxContainer.new()
	colonne.add_child(haut)
	_nom = Label.new()
	_nom.theme_type_variation = &"Titre"
	_nom.add_theme_font_size_override("font_size", 20)
	_nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(_nom)
	var a_noter := Button.new()
	a_noter.name = "Noter"
	a_noter.text = "Noter les modèles"
	a_noter.theme_type_variation = &"BoutonCadre"
	a_noter.focus_mode = Control.FOCUS_NONE
	a_noter.pressed.connect(func() -> void:
		fermer()
		noter_demande.emit())
	haut.add_child(a_noter)
	var fermeture := Button.new()
	fermeture.text = "Fermer"
	fermeture.theme_type_variation = &"BoutonCadre"
	fermeture.focus_mode = Control.FOCUS_NONE
	fermeture.pressed.connect(fermer)
	haut.add_child(fermeture)
	_phrase = Label.new()
	_phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_phrase.add_theme_font_size_override("font_size", TEXTE)
	colonne.add_child(_phrase)
	recherche = LineEdit.new()
	recherche.placeholder_text = "Chercher un nom"
	recherche.focus_mode = Control.FOCUS_CLICK
	recherche.text_changed.connect(_remplir.unbind(1))
	recherche.focus_entered.connect(_poser_la_pause)
	recherche.focus_exited.connect(_lever_la_pause)
	colonne.add_child(recherche)
	_mots = VBoxContainer.new()
	colonne.add_child(_mots)
	_onglets = TabContainer.new()
	_onglets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_onglets.tab_focus_mode = Control.FOCUS_NONE
	_onglets.tab_changed.connect(_onglet_choisi)
	colonne.add_child(_onglets)
