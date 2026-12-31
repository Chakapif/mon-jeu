extends CanvasLayer
## =============================================================================
## panneau.gd — Devant un modèle de l'arène : sa fiche, ses gestes, la lumière, le choix
## =============================================================================
## À droite : le sujet, ses candidats, la fiche de celui qu'on examine, le choix.
## À gauche : la vue, la lumière, les gestes. Il ne décide de rien : chaque bouton émet un
## signal, et exposition.gd lui redonne ce qu'il faut montrer. Un clic droit sur un modèle
## l'ouvre ; Échap, « Fermer » ou la sortie de l'arène le ferment.
## Pendant qu'on écrit un commentaire, le jeu est en pause : les lettres ne font pas
## marcher le héros. Entrée enregistre, Échap laisse tomber.

signal sujet_demande(pas: int)
signal candidat_demande(lequel: int)
signal reponse_donnee(reponse: String)
signal commentaire_donne(texte: String)
signal vue_demandee(vue: String)
signal place_demandee
signal tour_demande(oui: bool)
signal quart_demande
signal geste_demande(geste: String, en_boucle: bool)
signal attaque_demandee(commande: String)
signal lumiere_demandee(nom: String)
signal fermeture_demandee

const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"
const LARGEUR_DROITE := 350.0
const LARGEUR_GAUCHE := 220.0
const HAUT_GAUCHE := 130.0      # sous les barres de vie
const BAS_GAUCHE := 90.0        # au-dessus des boutons Journal et Sac
const TEXTE := 13
const REPONSES := {"prends": "je prends", "peut-etre": "peut-être", "non": "non"}

var _reglages: Dictionary
var _titre: Label
var _question: Label
var _candidats: VBoxContainer
var _details: RichTextLabel
var _etat: Label
var _commentaire: LineEdit
var _gestes: ItemList
var _boucle: CheckBox
var _attaques: VBoxContainer     # ses attaques en boucle, s'il en a (exposition.gd)
var _lumieres := {}
var _choix: Array[Button] = []
var _gauche: PanelContainer
var _defilement: ScrollContainer   # la gauche défile quand elle ne tient pas sur l'écran
var _du_choix: Array[Control] = []  # cachés quand il n'y a rien à choisir
var _pause_posee := false
var _montre := ""                   # sujet et candidat affichés
var _enregistre := ""               # le commentaire tel que la galerie l'a


func _init(reglages: Dictionary) -> void:
	_reglages = reglages
	name = "Panneau"
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_faire_la_droite()
	_faire_la_gauche()
	lumiere_en_place("jeu")
	visible = false


func _exit_tree() -> void:
	_lever_la_pause()


func ouvrir() -> void:
	visible = true
	add_to_group(GROUPE)


func fermer() -> void:
	_commentaire.release_focus()
	visible = false
	if is_in_group(GROUPE):
		remove_from_group(GROUPE)


# --- Ce qu'il montre ------------------------------------------------------------------------

## [param choisir] : faux quand la galerie ne répond pas ; on regarde sans choisir.
func montrer(sujet: Dictionary, examine: int, etals: Array, choisir := true) -> void:
	for partie in _du_choix:
		partie.visible = choisir and not sujet.has("vitrine")
	_titre.text = sujet["titre"]
	_question.text = sujet["question"] + (" Tu as répondu : aucun, cherche encore." if sujet["aucun"] else "")
	# Les mêmes lignes servent toujours : c'est souvent le clic sur l'une d'elles qui
	# amène ici, et un bouton ne peut pas être détruit pendant son propre clic.
	while _candidats.get_child_count() < etals.size():
		var neuve := _bouton(_candidats, "", candidat_demande.emit.bind(_candidats.get_child_count()))
		neuve.alignment = HORIZONTAL_ALIGNMENT_LEFT
		neuve.clip_text = true
		neuve.toggle_mode = true
	for i in _candidats.get_child_count():
		var ligne: Button = _candidats.get_child(i)
		ligne.visible = i < etals.size() and not VersionJoueurs.actif()  # un joueur n'en regarde qu'un
		if not ligne.visible:
			continue
		var fiche: Dictionary = etals[i].candidat
		ligne.text = "%s. %s%s" % [fiche["numero"], fiche["nom"],
			"  (%s)" % REPONSES[fiche["reponse"]] if REPONSES.has(fiche["reponse"]) else ""]
		ligne.set_pressed_no_signal(i == examine)
	for bouton in _choix:
		bouton.disabled = examine < 0
	if examine >= 0:
		_montrer_le_candidat(sujet["id"], etals[examine])


func _montrer_le_candidat(sujet: String, etal: Node3D) -> void:
	var fiche: Dictionary = etal.candidat
	_details.clear()
	_details.add_text(fiche["explication"])
	for paire: Array in fiche["fiche"]:
		_details.add_text("\n%s : %s" % paire)
	if etal.est_un_corps() or etal.candidat.get("modele") is Dictionary or etal.candidat.has("cote"):
		_details.add_text("\nTaille : %s m" % str(snappedf(etal.taille, 0.01)).replace(".", ","))
	if not VersionJoueurs.actif():  # chez les joueurs, les auteurs sont dans les Crédits
		_details.add_text("\nAuteur : %s\nLicence : %s" % [fiche["auteur"], fiche["licence"]])
	var montre := "%s %s %d" % [sujet, fiche["numero"], etal.gestes().size()]
	if montre == _montre:
		return
	_montre = montre
	_enregistre = fiche["commentaire"]
	_commentaire.text = _enregistre
	_gestes.clear()
	for geste: String in etal.gestes():
		var nom := nom_du_geste(geste, _reglages)
		_gestes.add_item(nom if nom != "" else geste.get_file())
		_gestes.set_item_metadata(-1, geste)
	if _gestes.item_count == 0:
		_gestes.add_item("Aucun geste", null, false)


## En français, sans le nom de sa bibliothèque ; "" s'il n'est pas dans les réglages.
static func nom_du_geste(geste: String, reglages: Dictionary) -> String:
	return reglages["gestes"].get(geste.get_file(), "")


func dire(texte: String) -> void:
	_etat.text = texte


func lumiere_en_place(nom: String) -> void:
	for sienne: String in _lumieres:
		_lumieres[sienne].set_pressed_no_signal(sienne == nom)


# --- Les deux colonnes ------------------------------------------------------------------------

func _faire_la_droite() -> void:
	var cadre := _cadre(LARGEUR_DROITE)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var colonne := cadre.get_child(0)
	_titre = _texte(colonne, &"Titre", 17)
	_question = _texte(colonne)
	var pages := _rangee(colonne)
	_bouton(pages, "Le précédent" if VersionJoueurs.actif() else "Sujet d'avant", sujet_demande.emit.bind(-1))
	_bouton(pages, "Le suivant" if VersionJoueurs.actif() else "Sujet suivant", sujet_demande.emit.bind(1))
	_candidats = VBoxContainer.new()
	_candidats.add_theme_constant_override("separation", 2)
	colonne.add_child(_candidats)
	_details = RichTextLabel.new()
	_details.custom_minimum_size.y = 150
	_details.add_theme_font_size_override("normal_font_size", TEXTE)
	colonne.add_child(_details)
	var choix := _rangee(colonne)
	for reponse: Array in [["Je prends", "prends"], ["Peut-être", "peut-etre"], ["Aucun", "aucun"]]:
		_choix.append(_bouton(choix, reponse[0], reponse_donnee.emit.bind(reponse[1])))
	_commentaire = LineEdit.new()
	_commentaire.placeholder_text = "Un commentaire, puis Entrée"
	_commentaire.max_length = 1000
	_commentaire.focus_mode = Control.FOCUS_CLICK
	_commentaire.focus_entered.connect(_ecrire)
	_commentaire.focus_exited.connect(_lever_la_pause)
	colonne.add_child(_commentaire)
	_du_choix = [choix, _commentaire]
	_etat = _texte(colonne)
	_bouton(colonne, "Fermer", fermeture_demandee.emit)


func _faire_la_gauche() -> void:
	_gauche = _cadre(LARGEUR_GAUCHE)
	_gauche.position = Vector2(12.0, HAUT_GAUCHE)
	var colonne := _gauche.get_child(0)
	_defilement = ScrollContainer.new()
	_defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gauche.remove_child(colonne)
	_gauche.add_child(_defilement)
	_defilement.add_child(colonne)
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	colonne.minimum_size_changed.connect(_ajuster_la_gauche, CONNECT_DEFERRED)
	get_viewport().size_changed.connect(_ajuster_la_gauche)
	_texte(colonne, &"Rubrique").text = "Regarder"
	var vues := _rangee(colonne)
	_bouton(vues, "De près", vue_demandee.emit.bind("pres"))
	_bouton(vues, "Entier", vue_demandee.emit.bind("entier"))
	_bouton(vues, "Du jeu", vue_demandee.emit.bind("heros"))
	_bouton(colonne, "Mon héros à côté", place_demandee.emit)
	var tours := _rangee(colonne)
	var tourner := _bouton(tours, "Tourner", Callable())
	tourner.toggle_mode = true
	tourner.toggled.connect(tour_demande.emit)
	_bouton(tours, "Un quart", quart_demande.emit)
	_texte(colonne, &"Rubrique").text = "Lumière"
	var lumieres := _rangee(colonne)
	for nom: String in _reglages["lumieres"]:
		_lumieres[nom] = _bouton(lumieres, _reglages["lumieres"][nom]["nom"], lumiere_demandee.emit.bind(nom))
		_lumieres[nom].toggle_mode = true
	_texte(colonne, &"Rubrique").text = "Ses gestes"
	_gestes = ItemList.new()
	_gestes.custom_minimum_size.y = 120
	_gestes.focus_mode = Control.FOCUS_NONE
	_gestes.add_theme_font_size_override("font_size", TEXTE)
	_gestes.item_clicked.connect(func(_lequel: int, _ou: Vector2, _bouton_souris: int) -> void: _jouer())
	colonne.add_child(_gestes)
	_boucle = CheckBox.new()
	_boucle.text = "En boucle"
	_boucle.button_pressed = true
	_boucle.focus_mode = Control.FOCUS_NONE
	_boucle.pressed.connect(_jouer)
	colonne.add_child(_boucle)
	_attaques = VBoxContainer.new()
	_attaques.add_theme_constant_override("separation", 2)
	_attaques.visible = false
	colonne.add_child(_attaques)
	_ajuster_la_gauche.call_deferred()


## Un bouton par attaque : [{"texte", "commande"}]. Sans attaque, rien ne se voit.
func montrer_les_attaques(attaques: Array) -> void:
	for vieux in _attaques.get_children():
		vieux.queue_free()
		_attaques.remove_child(vieux)
	_attaques.visible = not attaques.is_empty()
	if attaques.is_empty():
		return
	_texte(_attaques, &"Rubrique").text = "Ses attaques, en boucle"
	for attaque: Dictionary in attaques:
		var bouton := _bouton(_attaques, attaque["texte"], attaque_demandee.emit.bind(attaque["commande"]))
		bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bouton.tooltip_text = attaque["commande"]


## Haute comme ce qu'elle contient, sans passer sous HAUT_GAUCHE + BAS_GAUCHE : au-delà, elle défile.
func _ajuster_la_gauche() -> void:
	var colonne: Control = _defilement.get_child(0)
	var bords := _gauche.get_combined_minimum_size().y - _defilement.get_combined_minimum_size().y
	var place := get_viewport().get_visible_rect().size.y - HAUT_GAUCHE - BAS_GAUCHE - bords
	var contenu := colonne.get_combined_minimum_size().y
	_defilement.custom_minimum_size.y = maxf(minf(contenu, place), 100.0)
	_gauche.reset_size()
	var defile := contenu > place
	if defile != _defile_note and is_inside_tree() and has_node("/root/Debug"):
		_defile_note = defile
		get_node("/root/Debug").noter("galerie", "le panneau de gauche %s : %d px de contenu, %d de place" % [
			"défile" if defile else "tient sans défiler", contenu, place])


var _defile_note := false


func _jouer() -> void:
	var choisis := _gestes.get_selected_items()
	if not choisis.is_empty() and _gestes.get_item_metadata(choisis[0]) != null:
		geste_demande.emit(_gestes.get_item_metadata(choisis[0]), _boucle.button_pressed)


func _cadre(largeur: float) -> PanelContainer:
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = &"Fenetre"
	cadre.custom_minimum_size.x = largeur
	ThemeInterface.habiller(cadre, "galerie")
	add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 6)
	cadre.add_child(colonne)
	return cadre


func _rangee(ou: Node) -> HBoxContainer:
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", 6)
	ou.add_child(rangee)
	return rangee


func _texte(ou: Node, sorte := &"", taille := TEXTE) -> Label:
	var texte := Label.new()
	texte.theme_type_variation = sorte
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.add_theme_font_size_override("font_size", taille)
	ou.add_child(texte)
	return texte


# Sans prise du clavier : Espace saute, il n'appuie pas sur le dernier bouton.
func _bouton(ou: Node, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.theme_type_variation = &"BoutonCadre"
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bouton.add_theme_font_size_override("font_size", TEXTE)
	if action.is_valid():
		bouton.pressed.connect(action)
	ou.add_child(bouton)
	return bouton


# --- Écrire -------------------------------------------------------------------------------------

func _ecrire() -> void:
	if not get_tree().paused:
		_pause_posee = true
		get_tree().paused = true


func _lever_la_pause() -> void:
	if _pause_posee:
		_pause_posee = false
		get_tree().paused = false


# Avant le menu, qui prendrait Échap, et avant les boutons : cliquer ailleurs enregistre.
func _input(evenement: InputEvent) -> void:
	if not visible:
		return
	if not _commentaire.has_focus():
		if evenement.is_action_pressed("pause"):
			fermeture_demandee.emit()
			get_viewport().set_input_as_handled()
		return
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.pressed and not _commentaire.get_global_rect().has_point(clic.position):
		_finir_d_ecrire()
		return
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed:
		return
	if touche.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_finir_d_ecrire()
	elif touche.keycode == KEY_ESCAPE:
		_commentaire.text = _enregistre
		_commentaire.release_focus()
	else:
		return
	get_viewport().set_input_as_handled()


func _finir_d_ecrire() -> void:
	_commentaire.release_focus()
	if _commentaire.text.strip_edges() != _enregistre:
		_enregistre = _commentaire.text.strip_edges()
		commentaire_donne.emit(_enregistre)
