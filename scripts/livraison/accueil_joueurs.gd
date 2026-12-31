extends Node
## =============================================================================
## accueil_joueurs.gd — L'écran d'accueil de la version des joueurs
## =============================================================================
## Ajouté par accueil.gd quand joueurs.gd est actif : un grand bouton pour l'histoire
## (« Jouer », « Continuer » s'il y a une partie), et un bouton discret, « Autres mondes »,
## qui ouvre la liste de toutes les autres cartes. Rien n'est caché : ce qui se joue se
## trouve là. Les textes : data/joueurs.json, « accueil ». Il se met dans la colonne de
## l'accueil, à la place de nos boutons : ouvrir une carte reste l'affaire d'accueil.gd.
## « Nouvelle partie », à côté de « Continuer » : une question, puis l'histoire repart du début.
## L'ancienne partie n'est pas effacée, elle est rangée à côté (RANGEE). « Options » : les
## touches et le volume, comme dans Échap ; le reste (image, style) se règle en jeu.

const Cartes := preload("res://scripts/cartes.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const PageTouches := preload("res://scripts/page_touches.gd")
const Credits := preload("res://scripts/livraison/credits.gd")
const MenuPause := preload("res://scripts/menu_pause.gd")
const Liste := preload("res://scripts/liste_a_tester.gd")
## Le nom d'une partie remplacée : « sauvegarde.json.remplacee-1767160000 ». Pour la reprendre,
## jeu fermé : lui rendre son nom.
const RANGEE := ".remplacee-%d"
const DOUX := Color(0.75, 0.78, 0.84)
const ETAT := Color(0.95, 0.85, 0.5)

var _accueil: Control
var _textes: Dictionary
var _jouer: VBoxContainer
var _autres: VBoxContainer
var _question: VBoxContainer
var _options: VBoxContainer
var _touches: Control
var _bouton_jouer: Button
var _bouton_autres: Button


func _ready() -> void:
	name = "AccueilJoueurs"
	_accueil = get_parent()
	_textes = VersionJoueurs.donnees()["accueil"]
	var colonne: Control = _accueil.get_node("Centre/Panneau/Marge/Colonne")
	for enfant: Control in colonne.get_children():
		enfant.visible = enfant.name == "Titre"
	_jouer = _page(colonne, "Jouer")
	_autres = _page(colonne, "AutresMondes")
	_creer_jouer()
	_creer_les_autres()
	_question = _page(colonne, "Question")
	_creer_la_question()
	_options = _page(colonne, "Options")
	_creer_les_options()
	_touches = PageTouches.new()
	_touches.visible = false
	colonne.add_child(_touches)
	_touches.retour.connect(func() -> void: montrer(_options))
	montrer(_jouer)
	_noter("ouvert : « %s », %d autres mondes" % [_bouton_jouer.text, _autres.get_node("Liste").get_child_count()])


func _page(colonne: Control, nom: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = nom
	page.add_theme_constant_override("separation", 14)
	colonne.add_child(page)
	return page


## « Continuer » quand une partie attend, même finie par une mort en plein combat : l'état le dit.
static func mot_du_bouton(etat: String, textes: Dictionary) -> String:
	return textes["continuer"] if etat.begins_with("Niveau") or etat.begins_with("Quitté") else textes["jouer"]


func _creer_jouer() -> void:
	var histoire: String = _textes["histoire"]
	var etat := _etat(histoire)
	var mot := mot_du_bouton(etat, _textes)
	_bouton_jouer = _bouton(_jouer, mot, Vector2(420, 110), 36, _accueil.choisir.bind(histoire))
	_bouton_jouer.name = "Bouton"
	var continue_: bool = mot == _textes["continuer"]
	_texte(_jouer, etat if continue_ else str(_textes["jouer_texte"]), 460.0, ETAT if continue_ else DOUX)
	var ecart := Control.new()
	ecart.custom_minimum_size.y = 28.0
	_jouer.add_child(ecart)
	if continue_:
		_discret(_jouer, "Nouvelle", _textes["nouvelle"], func() -> void: montrer(_question))
	_bouton_autres = _discret(_jouer, "Autres", _textes["autres"], montrer_les_autres.bind(true))
	var deux := HBoxContainer.new()
	deux.name = "Deux"
	deux.alignment = BoxContainer.ALIGNMENT_CENTER
	_jouer.add_child(deux)
	_discret(deux, "Options", _textes["options"], func() -> void: montrer(_options)).custom_minimum_size.x = 140.0
	_discret(deux, "Credits", _textes["credits"], func() -> void: Credits.ouvrir(_accueil)).custom_minimum_size.x = 140.0
	_discret(_jouer, "Quitter", "Quitter", func() -> void:
		_noter("le jeu se ferme")
		load("res://scripts/dossier_de_test.gd").quitter(get_tree()))


func _discret(parent: Control, nom: String, texte: String, action: Callable) -> Button:
	var bouton := _bouton(parent, texte, Vector2(220, 36), 18, action)
	bouton.name = nom
	bouton.flat = true
	return bouton


# Une seule question ; le choix du clavier est sur « Garder ma partie ».
func _creer_la_question() -> void:
	var texte := _texte(_question, str(_textes["question"]).format({"etat": _etat(_textes["histoire"]).to_lower()}), 520.0, Color.WHITE)
	texte.name = "Texte"
	texte.add_theme_font_size_override("font_size", 22)
	_bouton(_question, _textes["garder"], Vector2(300, 56), 22, func() -> void: montrer(_jouer)).name = "Garder"
	_bouton(_question, _textes["recommencer"], Vector2(300, 56), 22, recommencer).name = "Recommencer"


## L'ancienne partie est rangée à côté, et l'histoire s'ouvre du début, premiers pas compris.
## Si elle ne peut pas être rangée, rien ne change et la partie reste.
func recommencer() -> void:
	var histoire: String = _textes["histoire"]
	var chemin: String = get_node("/root/Sauvegarde").chemin_de(histoire)
	if not ranger(chemin):
		_noter("nouvelle partie impossible : « %s » n'a pas pu être rangée, rien n'a changé" % chemin.get_file())
		montrer(_jouer)
		return
	ranger(Liste.ETAT_PREMIERS_PAS)
	_noter("nouvelle partie : l'ancienne est rangée à côté de « %s »" % chemin.get_file())
	_accueil.choisir(histoire)


## Donne à ce fichier son nom de partie remplacée ; vrai s'il n'est plus à sa place.
static func ranger(chemin: String) -> bool:
	if not FileAccess.file_exists(chemin):
		return true
	return DirAccess.rename_absolute(chemin, chemin + RANGEE % int(Time.get_unix_time_from_system())) == OK


# Les touches et le volume : ce qu'on règle avant de jouer.
func _creer_les_options() -> void:
	_bouton(_options, _textes["touches"], Vector2(300, 56), 22, func() -> void: montrer(_touches)).name = "Touches"
	var sons := get_node("/root/Sons")
	var grille := GridContainer.new()
	grille.name = "Volumes"
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 16)
	grille.add_theme_constant_override("v_separation", 10)
	grille.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for nom: String in MenuPause.VOLUMES:
		var texte := Label.new()
		texte.text = MenuPause.VOLUMES[nom]
		grille.add_child(texte)
		var reglette := HSlider.new()
		reglette.name = "Volume_" + nom
		reglette.max_value = 1.0
		reglette.step = 0.05
		reglette.custom_minimum_size.x = 260.0
		reglette.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		reglette.set_value_no_signal(sons.obtenir_volume(nom))
		reglette.value_changed.connect(func(valeur: float) -> void: sons.definir_volume(nom, valeur, false))
		grille.add_child(reglette)
	_options.add_child(grille)
	_bouton(_options, _textes["retour"], Vector2(220, 44), 18, func() -> void:
		sons.garder_les_volumes()
		montrer(_jouer)).name = "Retour"


func _creer_les_autres() -> void:
	var liste := VBoxContainer.new()
	liste.name = "Liste"
	liste.add_theme_constant_override("separation", 12)
	_autres.add_child(liste)
	if PartieDecouverte.proposee():
		var commencee := FileAccess.file_exists(PartieDecouverte.chemin("avancee.json"))
		_ligne(liste, "Decouverte", "Découverte guidée", _textes["decouverte"],
			"Reprendre où tu en étais" if commencee else "", _accueil.ouvrir_la_decouverte)
	for carte: String in _accueil.boutons:
		if carte != _textes["histoire"]:
			var fiche: Dictionary = VersionJoueurs.cartes({carte: Cartes.CARTES[carte]})[carte]
			var etat := _etat(carte)
			_ligne(liste, carte, fiche["nom"], fiche["explication"], "" if etat == "Nouvelle partie" else etat,
				_accueil.choisir.bind(carte))
	var retour := _bouton(_autres, _textes["retour"], Vector2(220, 44), 18, montrer_les_autres.bind(false))
	retour.name = "Retour"


# Le nom à gauche, sur son bouton ; ce que c'est, et la partie en cours, à droite.
func _ligne(liste: Control, id: String, nom: String, texte: String, etat: String, action: Callable) -> void:
	var rangee := HBoxContainer.new()
	rangee.name = id
	rangee.add_theme_constant_override("separation", 20)
	liste.add_child(rangee)
	_bouton(rangee, nom, Vector2(300, 64), 22, action).name = "Bouton"
	var droite := VBoxContainer.new()
	droite.alignment = BoxContainer.ALIGNMENT_CENTER
	rangee.add_child(droite)
	_texte(droite, texte, 560.0, DOUX).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if etat != "":
		_texte(droite, etat, 560.0, ETAT).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func montrer_les_autres(oui: bool) -> void:
	montrer(_autres if oui else _jouer)


## Une page à la fois, son premier bouton choisi au clavier.
func montrer(page: Control) -> void:
	for autre: Control in [_jouer, _autres, _question, _options, _touches]:
		autre.visible = autre == page
	if page != _jouer:
		_noter("page « %s »" % page.name)
	if page == _jouer:
		_bouton_jouer.grab_focus()
	elif page == _autres:
		(_autres.get_node("Liste").get_child(0).get_node("Bouton") as Button).grab_focus()
	elif page == _question:
		(_question.get_node("Garder") as Button).grab_focus()
	elif page == _options:
		(_options.get_node("Touches") as Button).grab_focus()


# Échap : la page d'avant. Pas pendant qu'une touche se choisit (page_touches.gd la prend).
func _unhandled_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("ui_cancel") or _jouer.is_visible_in_tree() or _accueil.chargement.visible:
		return
	if _options.is_visible_in_tree():
		get_node("/root/Sons").garder_les_volumes()
	montrer(_options if _touches.is_visible_in_tree() else _jouer)
	get_viewport().set_input_as_handled()


func _etat(carte: String) -> String:
	return _accueil.etat_sauvegarde(get_node("/root/Sauvegarde").chemin_de(carte))


func _bouton(parent: Control, texte: String, taille: Vector2, police: int, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.custom_minimum_size = taille
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bouton.add_theme_font_size_override("font_size", police)
	bouton.pressed.connect(action)
	parent.add_child(bouton)
	return bouton


func _texte(parent: Control, texte: String, largeur: float, couleur: Color) -> Label:
	var ligne := Label.new()
	ligne.text = texte
	ligne.custom_minimum_size.x = largeur
	ligne.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ligne.add_theme_color_override("font_color", couleur)
	parent.add_child(ligne)
	return ligne


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("carte", "accueil des joueurs, %s" % message)
