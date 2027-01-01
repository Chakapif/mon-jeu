extends CanvasLayer
## =============================================================================
## fenetre_coffre.gd — Le coffre personnel à gauche, le sac du joueur à droite
## =============================================================================
## Créée par coffre_personnel.gd. Un objet se glisse d'une case à l'autre, dans
## les deux sens (grille_sac.gd) ; un clic droit l'envoie de l'autre côté. Se
## ferme avec Échap, F, en s'éloignant ou en ouvrant un autre panneau.
##
## Avec le système « coffre_onglets » (onglets_coffre.gd) : quatre onglets de 25 cases,
## sans défilement, à gauche. Un objet glissé sur un onglet y va ; un clic droit dans
## le sac le range dans l'onglet ouvert, sinon ailleurs dans le coffre. Clic droit ou
## crayon sur un nom : le changer (Entrée garde, Échap annule). Pendant qu'on écrit,
## les touches du jeu ne répondent plus. « Ranger » trie l'onglet ouvert.

signal ouverture_change(ouverte: bool)

const CoffreDEssai := preload("res://scripts/coffre_d_essai.gd")
const GrilleSac := preload("res://scripts/grille_sac.gd")
const GrilleOnglet := preload("res://scripts/grille_onglet.gd")
const OngletsCoffre := preload("res://scripts/onglets_coffre.gd")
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
## Avec les onglets : 5 x 5 cases un peu plus grandes, et la colonne des noms. La fenêtre
## reste entre les barres de vie (à gauche) et la minimap (à droite).
const TAILLE_CASE_ONGLET := Vector2(44, 44)
const COLONNES_ONGLET := 5
const LARGEUR_NOM := 150.0
const ECART_ONGLETS := 16
## Un crayon dessiné ici : aucune image à importer.
const CRAYON_SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16">
<path d="M11.2 1.6 14.4 4.8 5.4 13.8 1.6 14.4 2.2 10.6Z" fill="#e8d9b0" stroke="#3a2c14" stroke-width="1"/>
<path d="M9.6 3.2 12.8 6.4" stroke="#3a2c14" stroke-width="1"/>
<path d="M2.2 10.6 5.4 13.8 1.6 14.4Z" fill="#3a2c14"/></svg>"""

var panneau: PanelContainer
var message: Label
var titre_coffre: Label
var titre_sac: Label
var grille_coffre: GrilleSac
var grille_sac: GrilleSac
var bouton_fermer: Button
## Avec les onglets seulement : celui qui est ouvert, ses boutons, et le champ du nom.
var onglet := 0
var boutons_onglets: Array[Button] = []
var crayons: Array[Button] = []
var nombres_onglets: Array[Label] = []
var champ_nom: LineEdit
var bouton_ranger: Button

var _avec_onglets := false
var _renomme := -1
var _touches := {}  # actions du jeu retirées pendant qu'on écrit un nom

var _donnees: FournisseurJoueur
var _relecture_prevue := false
var _au_coffre := {}  # clé d'objet -> quantité au dernier regard (fichier de partie)

@onready var _coffre: Inventaire = CoffreDEssai.new(COLONNES) if CoffreDEssai.actif() else get_node("/root/Sauvegarde").coffre
@onready var _sac: Inventaire = get_node("/root/Joueur").inventaire


func _ready() -> void:
	layer = 3
	_avec_onglets = OngletsCoffre.actif()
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
	if _avec_onglets and OngletsCoffre.remettre_en_onglets(_sauvegarde().compte, _coffre):
		_noter("rangé en %d onglets de %d cases (%d objets) : %s" % [OngletsCoffre.nombre(),
			OngletsCoffre.cases_par_onglet(_coffre), _coffre.places_prises(), ", ".join(noms())])
		_sauvegarde().demander_sauvegarde()
	message.text = ""
	if _coffre is CoffreDEssai:
		_coffre.remplir()
	_au_coffre = _coffre.vers_dictionnaire()
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : coffre personnel")
	_rafraichir()
	if _avec_onglets:
		_noter("ouvert sur %s" % _dire_onglet(onglet))
	ouverture_change.emit(true)


func fermer() -> void:
	if not est_ouverte():
		return
	finir_nom(false)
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


# Ce que le champ du nom n'a pas pris (une touche morte, F5...) ne va pas au jeu :
# certains raccourcis lisent la touche, pas une action.
func _unhandled_key_input(_evenement: InputEvent) -> void:
	if _renomme >= 0:
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_rendre_les_touches()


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
	var cases_coffre := _donnees.montrer_cases(_coffre, "Clic droit : reprendre")
	if _avec_onglets:
		_rafraichir_les_onglets()
		var taille := OngletsCoffre.cases_par_onglet(_coffre)
		grille_coffre.set("decalage", onglet * taille)
		grille_coffre.afficher(cases_coffre.slice(onglet * taille, (onglet + 1) * taille), taille)
	else:
		grille_coffre.afficher(cases_coffre, _coffre.nombre_de_cases())
	grille_sac.afficher(_donnees.montrer_cases(_sac, "Clic droit : mettre dans le coffre"),
		_sac.nombre_de_cases())
	titre_coffre.text = "%s — %d / %d" % ["Coffre d'essai" if _coffre is CoffreDEssai else "Coffre", _coffre.places_prises(), _coffre.nombre_de_cases()]
	titre_sac.text = "Sac — %d / %d" % [_sac.places_prises(), _sac.nombre_de_cases()]


func _envoyer(rang: int, depuis: Inventaire, vers: Inventaire) -> void:
	if _avec_onglets and vers == _coffre:
		var cle: String = depuis.cases()[rang].get("cle", "") if rang < depuis.cases().size() else ""
		var avant := _coffre.cases()
		var refus := OngletsCoffre.envoyer(depuis, rang, _coffre, onglet, true, noms()[onglet])
		message.text = refus  # après : chaque déplacement vide le message
		_noter_l_envoi("clic droit, case %d du sac" % (rang + 1), cle, onglet, avant, refus)
	else:
		message.text = depuis.envoyer(rang, vers)  # il vide lui-même l'ancien message
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _sauvegarde() -> Node:
	return get_node("/root/Sauvegarde")


# --- Les onglets ----------------------------------------------------------------

## Les noms des onglets, tels qu'enregistrés.
func noms() -> Array[String]:
	return OngletsCoffre.noms(_sauvegarde().compte)


## Ouvre [param numero] (0 pour le premier).
func choisir_onglet(numero: int) -> void:
	finir_nom(true)
	onglet = clampi(numero, 0, OngletsCoffre.nombre() - 1)
	_rafraichir()
	_noter("%s ouvert" % _dire_onglet(onglet))


## Trie l'onglet ouvert : emplacement, couleur, nom ; les piles se complètent.
func ranger_l_onglet() -> void:
	finir_nom(true)
	if OngletsCoffre.ranger(_coffre, onglet):
		var taille := OngletsCoffre.cases_par_onglet(_coffre)
		var piles := _coffre.cases().slice(onglet * taille, (onglet + 1) * taille).filter(
			func(pile: Dictionary) -> bool: return not pile.is_empty())
		_noter("bouton « Ranger » : %s rangé, %d piles : %s" % [_dire_onglet(onglet), piles.size(),
			", ".join(piles.map(func(pile: Dictionary) -> String: return "%s ×%d" % [pile["cle"], pile["quantite"]]))])
		_sauvegarde().demander_sauvegarde()
	else:
		_noter("bouton « Ranger » : %s déjà rangé" % _dire_onglet(onglet))


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("butin", "coffre personnel : " + texte)


# « onglet 2 « Potions » (3/25) »
func _dire_onglet(numero: int) -> String:
	return "onglet %d « %s » (%d/%d)" % [numero + 1, noms()[numero], OngletsCoffre.prises(_coffre, numero),
		OngletsCoffre.cases_par_onglet(_coffre)]


# Où est allé [param cle] (les cases du coffre où il a monté), ou pourquoi il est resté.
func _noter_l_envoi(geste: String, cle: String, vers_onglet: int, avant: Array, refus: String) -> void:
	var apres := _coffre.cases()
	var cases: Array = []
	for rang in apres.size():
		var la: Dictionary = apres[rang]
		var avant_la: Dictionary = avant[rang] if rang < avant.size() else {}
		var monte := int(la.get("quantite", 0)) - (int(avant_la.get("quantite", 0)) if avant_la.get("cle") == cle else 0)
		if la.get("cle") == cle and monte > 0:
			cases.append("case %d ×%d" % [rang + 1, monte])
	_noter("%s : %s vers %s -> %s%s" % [geste, cle, _dire_onglet(vers_onglet),
		", ".join(cases) if not cases.is_empty() else "rien n'a bougé", "" if refus == "" else " (" + refus + ")"])


## Le champ du nom prend la place du nom de [param numero].
func renommer(numero: int) -> void:
	finir_nom(true)
	_renomme = numero
	var ligne := boutons_onglets[numero].get_parent()
	champ_nom.reparent(ligne)
	ligne.move_child(champ_nom, 0)
	boutons_onglets[numero].visible = false
	champ_nom.text = noms()[numero]
	champ_nom.visible = true
	_retirer_les_touches()
	_noter("onglet %d : on écrit son nom (« %s »), les touches du jeu sont retirées" % [numero + 1, champ_nom.text])
	champ_nom.grab_focus()
	champ_nom.edit()
	champ_nom.select_all()


func est_renomme() -> bool:
	return _renomme >= 0


## [param garder] : Entrée ; sinon Échap, le nom d'avant revient.
func finir_nom(garder: bool) -> void:
	if _renomme < 0:
		return
	var numero := _renomme
	_renomme = -1  # d'abord : cacher le champ lui retire le focus
	var avant := noms()[numero]
	if garder:
		var garde := OngletsCoffre.renommer(_sauvegarde().compte, numero, champ_nom.text)
		_noter("onglet %d : nom gardé, « %s » -> « %s » (écrit : « %s »)" % [numero + 1, avant, garde, champ_nom.text])
		if garde != avant:
			_sauvegarde().demander_sauvegarde()
	else:
		_noter("onglet %d : nom annulé (Échap ou fermé), il reste « %s » (écrit : « %s »)" % [numero + 1, avant, champ_nom.text])
	champ_nom.visible = false
	boutons_onglets[numero].visible = true
	_rendre_les_touches()
	_rafraichir_les_onglets()


# Comme le terminal (terminal_test.gd) : sans leurs touches, les actions du jeu, la
# marche comprise, ne répondent plus. Celles de Godot (ui_*) restent au champ.
func _retirer_les_touches() -> void:
	if not _touches.is_empty():
		return
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			_touches[action] = InputMap.action_get_events(action)
			Input.action_release(action)
			InputMap.action_erase_events(action)


func _rendre_les_touches() -> void:
	for action in _touches:
		for evenement in _touches[action]:
			InputMap.action_add_event(action, evenement)
	_touches.clear()


func _rafraichir_les_onglets() -> void:
	var tous := noms()
	var taille := OngletsCoffre.cases_par_onglet(_coffre)
	for numero in boutons_onglets.size():
		var bouton := boutons_onglets[numero]
		bouton.text = tous[numero]
		bouton.set_pressed_no_signal(numero == onglet)
		bouton.tooltip_text = "%s\nClic droit ou crayon : changer le nom.\nY glisser un objet : l'y ranger." % tous[numero]
		nombres_onglets[numero].text = "%d/%d" % [OngletsCoffre.prises(_coffre, numero), taille]


func _sur_clic_onglet(evenement: InputEvent, numero: int) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.pressed and clic.button_index == MOUSE_BUTTON_RIGHT:
		renommer(numero)
		boutons_onglets[numero].accept_event()


func _sur_touche_du_nom(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche != null and touche.pressed and touche.keycode == KEY_ESCAPE:
		champ_nom.accept_event()
		finir_nom(false)


func _peut_deposer_sur(_ou: Vector2, donnees: Variant, numero: int) -> bool:
	return donnees is Dictionary and donnees.get("inventaire") in [_coffre, _sac] and donnees.has("rang") \
		and not (donnees["inventaire"] == _coffre and numero == onglet)


func _deposer_sur(_ou: Vector2, donnees: Variant, numero: int) -> void:
	var depuis: Inventaire = donnees["inventaire"]
	var piles := depuis.cases()
	# Bu, vendu ou perdu pendant le glissement : il n'y a plus rien à poser.
	if donnees["rang"] >= piles.size() or piles[donnees["rang"]].get("cle") != donnees["cle"]:
		return
	var avant := _coffre.cases()
	var refus := OngletsCoffre.envoyer(depuis, donnees["rang"], _coffre, numero, false, noms()[numero])
	message.text = refus
	_noter_l_envoi("glissé sur l'onglet %d, depuis la case %d %s" % [numero + 1, donnees["rang"] + 1,
		"du coffre" if depuis == _coffre else "du sac"], donnees["cle"], numero, avant, refus)
	_sauvegarde().demander_sauvegarde()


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
		if Catalogue.systeme_actif("coffre_perdu_a_la_mort") else "Ce qui est ici reste à toi, même après la mort." \
		if Catalogue.systeme_actif("tout_perdu_a_la_mort") else "Ce qui est ici ne se perd jamais."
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
	colonnes.add_theme_constant_override("separation", ECART_ONGLETS if _avec_onglets else 24)
	contenu.add_child(colonnes)
	if _avec_onglets:
		_construire_les_onglets(colonnes)
	titre_coffre = Label.new()
	grille_coffre = _colonne(colonnes, titre_coffre, _coffre, _sac)
	grille_coffre.s_elargit = false
	grille_coffre.columns = COLONNES_ONGLET if _avec_onglets else COLONNES
	grille_coffre.vers_barre = false
	titre_sac = Label.new()
	grille_sac = _colonne(colonnes, titre_sac, _sac, _coffre)
	grille_sac.s_elargit = false  # la fenêtre garde sa largeur : plus large, elle couvre la barre de vie


func _construire_les_onglets(parent: Control) -> void:
	var colonne := VBoxContainer.new()
	colonne.name = "Onglets"
	colonne.add_theme_constant_override("separation", 6)
	parent.add_child(colonne)
	var titre := Label.new()
	titre.text = "Onglets"
	colonne.add_child(titre)
	var groupe := ButtonGroup.new()
	var image := Image.new()
	image.load_svg_from_string(CRAYON_SVG, 1.25)
	var crayon := ImageTexture.create_from_image(image)
	for numero in OngletsCoffre.nombre():
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 4)
		colonne.add_child(ligne)
		var bouton := Button.new()
		bouton.name = "Onglet%d" % (numero + 1)
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.focus_mode = Control.FOCUS_NONE
		bouton.custom_minimum_size = Vector2(LARGEUR_NOM, 36)
		bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bouton.clip_text = true
		bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouton.pressed.connect(choisir_onglet.bind(numero))
		bouton.gui_input.connect(_sur_clic_onglet.bind(numero))
		bouton.set_drag_forwarding(Callable(), _peut_deposer_sur.bind(numero), _deposer_sur.bind(numero))
		ligne.add_child(bouton)
		boutons_onglets.append(bouton)
		var nombre := Label.new()
		nombre.custom_minimum_size.x = 34
		nombre.add_theme_font_size_override("font_size", 13)
		nombre.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		nombre.add_theme_color_override("font_color", Color(0.8, 0.78, 0.7))
		ligne.add_child(nombre)
		nombres_onglets.append(nombre)
		var bouton_crayon := Button.new()
		bouton_crayon.name = "Crayon%d" % (numero + 1)
		bouton_crayon.icon = crayon
		bouton_crayon.tooltip_text = "Changer le nom"
		bouton_crayon.focus_mode = Control.FOCUS_NONE
		bouton_crayon.custom_minimum_size = Vector2(30, 36)
		bouton_crayon.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bouton_crayon.pressed.connect(renommer.bind(numero))
		ligne.add_child(bouton_crayon)
		crayons.append(bouton_crayon)
		BoutonCadre.habiller([bouton, bouton_crayon])
	champ_nom = LineEdit.new()
	champ_nom.name = "NomOnglet"
	champ_nom.max_length = OngletsCoffre.longueur_max()
	champ_nom.context_menu_enabled = false
	champ_nom.custom_minimum_size = Vector2(LARGEUR_NOM, 36)
	champ_nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	champ_nom.placeholder_text = "Nom de l'onglet"
	champ_nom.visible = false
	colonne.add_child(champ_nom)
	champ_nom.text_submitted.connect(func(_texte: String) -> void: finir_nom(true))
	champ_nom.gui_input.connect(_sur_touche_du_nom)
	champ_nom.focus_exited.connect(finir_nom.bind(true))
	var vide := Control.new()
	vide.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonne.add_child(vide)
	bouton_ranger = Button.new()
	bouton_ranger.name = "Ranger"
	bouton_ranger.text = "Ranger cet onglet"
	bouton_ranger.tooltip_text = "Par emplacement, puis du plus rare au plus courant.\nLes piles d'un même objet se complètent."
	bouton_ranger.focus_mode = Control.FOCUS_NONE
	bouton_ranger.pressed.connect(ranger_l_onglet)
	BoutonCadre.habiller([bouton_ranger])
	colonne.add_child(bouton_ranger)


func _colonne(parent: Control, titre: Label, montre: Inventaire, autre: Inventaire) -> GrilleSac:
	var colonne := VBoxContainer.new()
	parent.add_child(colonne)
	colonne.add_child(titre)
	var defilement := ScrollContainer.new()
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.custom_minimum_size.y = LIGNES_VISIBLES * (TAILLE_CASE.y + ECART) - ECART
	colonne.add_child(defilement)
	var en_onglet := _avec_onglets and montre == _coffre
	if en_onglet:  # 25 cases, sans défilement
		defilement.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		defilement.custom_minimum_size.y = 0
	var grille: GrilleSac
	if en_onglet:
		grille = GrilleOnglet.new()
	else:
		grille = GrilleSac.new()
	grille.taille = TAILLE_CASE_ONGLET if en_onglet else TAILLE_CASE
	for sens in ["h_separation", "v_separation"]:
		grille.add_theme_constant_override(sens, ECART)
	grille.relier(montre)
	grille.case_choisie.connect(_envoyer.bind(montre, autre))
	grille.refuse.connect(func(raison: String) -> void:
		message.text = raison
		_noter("glissement refusé : " + raison))
	defilement.add_child(grille)
	return grille
