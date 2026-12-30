extends CanvasLayer
## =============================================================================
## fenetre_coffre.gd — Le coffre personnel à gauche, le sac du joueur à droite
## =============================================================================
## Créée par coffre_personnel.gd. Un objet se glisse d'une case à l'autre, dans
## les deux sens (grille_sac.gd) ; un clic droit l'envoie de l'autre côté. Se
## ferme avec Échap, F, en s'éloignant ou en ouvrant un autre panneau.

signal ouverture_change(ouverte: bool)

const CoffreDEssai := preload("res://scripts/coffre_d_essai.gd")
const GrilleSac := preload("res://scripts/grille_sac.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")

## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"
## Plus petites que dans le sac : les 100 cases tiennent à l'écran au-dessus de
## la barre d'objets (1280 x 720). Avec plus de lignes, le coffre défile.
const TAILLE_CASE := Vector2(40, 40)
const ECART := 4
const COLONNES := 10
const LIGNES_VISIBLES := 10
const HAUT := 62.0

var panneau: PanelContainer
var message: Label
var titre_coffre: Label
var titre_sac: Label
var grille_coffre: GrilleSac
var grille_sac: GrilleSac
var bouton_fermer: Button

var _donnees: FournisseurJoueur
var _relecture_prevue := false
var _au_coffre := {}  # clé d'objet -> quantité au dernier regard (fichier de partie)

@onready var _coffre: Inventaire = CoffreDEssai.new(COLONNES) if CoffreDEssai.actif() else get_node("/root/Sauvegarde").coffre
@onready var _sac: Inventaire = get_node("/root/Joueur").inventaire


func _ready() -> void:
	layer = 3
	_donnees = FournisseurJoueur.new(get_node("/root/Joueur"))
	_construire()
	panneau.visible = false
	for inventaire: Inventaire in [_coffre, _sac]:
		inventaire.change.connect(_sur_changement)


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir() -> void:
	if est_ouverte():
		return
	_fermer_les_autres()
	add_to_group(GROUPE)
	message.text = ""
	if _coffre is CoffreDEssai:
		_coffre.remplir()
	_au_coffre = _coffre.vers_dictionnaire()
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : coffre personnel")
	_rafraichir()
	ouverture_change.emit(true)


func fermer() -> void:
	if not est_ouverte():
		return
	# Un objet au bout de la souris reste où il était.
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	remove_from_group(GROUPE)
	panneau.visible = false
	ouverture_change.emit(false)


# Un seul panneau à la fois : ceux de la carte se ferment, et ouvrir l'un d'eux
# ferme le coffre.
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


# Avant le HUD et le ciblage : Échap ne ferme que le coffre.
func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


# Un déplacement change le sac et le coffre : une seule relecture.
func _sur_changement() -> void:
	message.text = ""
	if not est_ouverte():
		return
	_noter_les_echanges()
	if not _relecture_prevue:
		_relecture_prevue = true
		_rafraichir.call_deferred()


# Les deux journaux : ce qui est entré au coffre ou en est sorti, glissé ou au clic
# droit. Changer un objet de case ne change pas le compte : rien n'est noté.
func _noter_les_echanges() -> void:
	var avant := _au_coffre
	_au_coffre = _coffre.vers_dictionnaire()
	for cle: String in _au_coffre.merged(avant):
		var ecart: int = _au_coffre.get(cle, 0) - avant.get(cle, 0)
		if ecart > 0:
			get_node("/root/Debug").noter_objet("rangé", cle, ecart, "dans le coffre personnel")
			JournalObjets.noter({cle: ecart}, "coffre personnel", JournalObjets.RANGE)
		elif ecart < 0:
			get_node("/root/Debug").noter_objet("repris", cle, -ecart, "dans le coffre personnel")
			JournalObjets.noter({cle: -ecart}, "repris au coffre personnel")


func _rafraichir() -> void:
	_relecture_prevue = false
	grille_coffre.afficher(_donnees.montrer_cases(_coffre, "Clic droit : reprendre"),
		_coffre.nombre_de_cases())
	grille_sac.afficher(_donnees.montrer_cases(_sac, "Clic droit : mettre dans le coffre"),
		_sac.nombre_de_cases())
	titre_coffre.text = "%s — %d / %d" % ["Coffre d'essai" if _coffre is CoffreDEssai else "Coffre", _coffre.places_prises(), _coffre.nombre_de_cases()]
	titre_sac.text = "Sac — %d / %d" % [_sac.places_prises(), _sac.nombre_de_cases()]


func _envoyer(rang: int, depuis: Inventaire, vers: Inventaire) -> void:
	message.text = depuis.envoyer(rang, vers)  # il vide lui-même l'ancien message
	get_node("/root/Sauvegarde").demander_sauvegarde()


# --- Construction -------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.theme_type_variation = &"Fenetre"
	panneau.theme = GrilleSac.theme_des_infobulles()
	ThemeInterface.habiller(panneau, "coffre")
	panneau.add_to_group("panneaux")
	add_child(panneau)
	# La molette reste ici : elle ne zoome pas la caméra derrière.
	panneau.mouse_force_pass_scroll_events = false
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.offset_top = HAUT
	panneau.offset_bottom = HAUT
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 8)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	marge.add_child(contenu)

	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", 16)
	contenu.add_child(entete)
	var titre := Label.new()
	titre.text = "Ton coffre"
	titre.theme_type_variation = &"Titre"
	titre.tooltip_text = "Ce qui est ici reste à toi jusqu'à la fin de la partie." \
		if Catalogue.systeme_actif("coffre_perdu_a_la_mort") else "Ce qui est ici reste à toi, même après la mort."
	if _coffre is CoffreDEssai:
		titre.tooltip_text = "Tous les objets du jeu, pour essayer. Il se remplit de nouveau quand tu le rouvres : ce que tu y ranges n'est pas gardé."
	titre.mouse_filter = Control.MOUSE_FILTER_PASS
	titre.add_theme_font_size_override("font_size", 20)
	entete.add_child(titre)
	message = Label.new()
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_color_override("font_color", Color(1.0, 0.7, 0.4))
	entete.add_child(message)
	bouton_fermer = Button.new()
	bouton_fermer.text = "Fermer"
	bouton_fermer.focus_mode = Control.FOCUS_NONE
	bouton_fermer.pressed.connect(fermer)
	BoutonCadre.habiller([bouton_fermer])
	entete.add_child(bouton_fermer)

	var colonnes := HBoxContainer.new()
	colonnes.add_theme_constant_override("separation", 24)
	contenu.add_child(colonnes)
	titre_coffre = Label.new()
	grille_coffre = _colonne(colonnes, titre_coffre, _coffre, _sac)
	grille_coffre.s_elargit = false
	grille_coffre.columns = COLONNES
	grille_coffre.vers_barre = false
	titre_sac = Label.new()
	grille_sac = _colonne(colonnes, titre_sac, _sac, _coffre)
	grille_sac.s_elargit = false  # la fenêtre garde sa largeur : plus large, elle couvre la barre de vie


func _colonne(parent: Control, titre: Label, montre: Inventaire, autre: Inventaire) -> GrilleSac:
	var colonne := VBoxContainer.new()
	parent.add_child(colonne)
	colonne.add_child(titre)
	var defilement := ScrollContainer.new()
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.custom_minimum_size.y = LIGNES_VISIBLES * (TAILLE_CASE.y + ECART) - ECART
	colonne.add_child(defilement)
	var grille := GrilleSac.new()
	grille.taille = TAILLE_CASE
	for sens in ["h_separation", "v_separation"]:
		grille.add_theme_constant_override(sens, ECART)
	grille.relier(montre)
	grille.case_choisie.connect(_envoyer.bind(montre, autre))
	grille.refuse.connect(func(raison: String) -> void: message.text = raison)
	defilement.add_child(grille)
	return grille
