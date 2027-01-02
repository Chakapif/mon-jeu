extends CanvasLayer
## =============================================================================
## fenetre.gd — Parler à quelqu'un de la carte des châteaux : une note, et un mot si l'on veut
## =============================================================================
## S'ouvre au clic droit sur lui. Il dit le nom, la place du moment et ses voisins, et rappelle la dernière note
## donnée. On répond par une note de 0 à 9 (clic, ou touche de la rangée du haut ou du pavé, par sa place sur le
## clavier : en QWERTZ aussi), par « mieux » ou « moins bien » que le voisin, et par un commentaire au clavier.
## Chaque réponse est écrite aussitôt (reponses.gd) ; revenir et répondre encore la change.
## Pendant qu'on écrit, le jeu est en pause : les lettres ne font pas marcher le héros. Entrée ou un clic ailleurs
## enregistre, Échap annule. Sinon, Échap, l'éloignement ou une autre fenêtre la ferment.

signal repondu(place: Node3D)

const Classement := preload("res://scripts/carte_chateaux/classement.gd")
const Reponses := preload("res://scripts/carte_chateaux/reponses.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const GROUPE := &"fenetres_ouvertes"  # Échap n'ouvre pas le menu (menu_pause.gd)
const PORTEE_FERMETURE := 6.0  # m
const LARGEUR := 430.0
const TEXTE := 15
const CHOISIE := Color("#ffd76a")
const RANGS := ["Premier", "Deuxième", "Troisième", "Quatrième", "Cinquième", "Sixième", "Septième", "Huitième", "Neuvième", "Dixième"]
const NOMBRES := ["zéro", "un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix"]

var reponses := Reponses.new()
var panneau: PanelContainer
var commentaire: LineEdit
var place: Node3D

var _allee: Node3D
var _qui: Node3D
var _nom: Label
var _phrase: Label
var _etat: Label
var _credit: Label
var _notes: Array[Button] = []
var _mieux: Button
var _moins: Button
var _enregistre := ""
var _pause_posee := false


func _init(allee: Node3D) -> void:
	_allee = allee
	name = "FenetreChateaux"
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_construire()
	panneau.visible = false


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir(pnj: Node3D) -> void:
	if pnj.get("place") == null:
		return
	fermer()  # ce qu'il écrivait va au modèle d'avant
	_qui = pnj
	place = pnj.place
	_allee.regarder(place)
	var fiche: Dictionary = place.fiche
	_nom.text = str(fiche["nom"])
	_phrase.text = dire(fiche, _nom_du(-1), _nom_du(1), reponses.note(_identifiant()))
	_credit.text = "%s, %s. Il mesure %s m ici." % [fiche.get("auteur", "auteur inconnu"), fiche.get("licence", "licence inconnue"),
		("%.1f" % fiche["taille"].y).replace(".", ",")]
	_enregistre = reponses.commentaire(_identifiant())
	commentaire.text = _enregistre
	_etat.text = ""
	_comparer(_mieux, "Mieux que ", -1)
	_comparer(_moins, "Moins bien que ", 1)
	_allumer()
	add_to_group(GROUPE)
	panneau.visible = true
	get_node("/root/Debug").noter("chateaux", "conversation : %s, place %d sur %d" % [fiche["nom"], int(fiche["place"]), int(fiche["total"])])


func fermer() -> void:
	if not est_ouverte():
		return
	_finir_d_ecrire()
	remove_from_group(GROUPE)
	panneau.visible = false
	_qui = null


## Ce qu'il dit. [param avant] et [param apres] : les voisins montrés, "" au bout ; [param note] : la dernière, ou -1.
static func dire(fiche: Dictionary, avant: String, apres: String, note: int) -> String:
	var rang := int(fiche["place"])
	var total := int(fiche["total"])
	var phrase: String = "%s sur %s" % [RANGS[rang - 1] if rang >= 1 and rang <= RANGS.size() else "Numéro %d" % rang,
		NOMBRES[total] if total < NOMBRES.size() else str(total)]
	if avant != "" and apres != "":
		phrase += ", entre « %s » et « %s »" % [avant, apres]
	elif avant != "":
		phrase += ", après « %s »" % avant
	elif apres != "":
		phrase += ", devant « %s »" % apres
	phrase += "."
	if fiche.get("pris", false):
		phrase += " Tu l'as déjà pris."
	return phrase + (" Ta dernière note : %d. Tu peux la changer." % note if note >= 0 else " Quelle note lui donnes-tu, de 0 à 9 ?")


func noter(note: int) -> void:
	_repondre({"note": note}, "Noté : %d." % note, "note %d" % note)
	_allumer()


func comparer(sens: int) -> void:
	var autre: Node3D = _allee.voisin(place, sens)
	if autre == null:
		return
	var nom := str(autre.fiche["nom"])
	_repondre({"mieux_que" if sens < 0 else "moins_bien_que": str(autre.fiche.get("identifiant", autre.fiche["id"]))},
		"Retenu : %s que « %s »." % ["mieux" if sens < 0 else "moins bien", nom], "%s que %s" % ["mieux" if sens < 0 else "moins bien", nom])


func _repondre(dit: Dictionary, merci: String, au_journal: String) -> void:
	if place == null:
		return
	var ecrit := reponses.repondre(place.fiche, dit)
	_etat.text = merci if ecrit else "Pas encore écrit sur le disque (%s). Je réessaie à ta prochaine réponse." % reponses.erreur
	get_node("/root/Debug").noter("chateaux", "%s : %s%s" % [place.fiche["nom"], au_journal, "" if ecrit else ", PAS ÉCRIT (%s)" % reponses.erreur])
	repondu.emit(place)


func _identifiant() -> String:
	return str(place.fiche.get("identifiant", place.fiche["id"]))


func _nom_du(sens: int) -> String:
	var autre: Node3D = _allee.voisin(place, sens)
	return str(autre.fiche["nom"]) if autre != null else ""


func _comparer(bouton: Button, debut: String, sens: int) -> void:
	bouton.visible = _nom_du(sens) != ""
	bouton.text = "%s« %s »" % [debut, _nom_du(sens)]


func _allumer() -> void:
	var la_sienne := reponses.note(_identifiant())
	for i in _notes.size():
		_notes[i].modulate = CHOISIE if i == la_sienne else Color.WHITE


func _process(_delta: float) -> void:
	if not est_ouverte():
		return
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or not is_instance_valid(_qui) or heros.global_position.distance_to(_qui.global_position) > PORTEE_FERMETURE:
		fermer()


# Avant le menu, qui prendrait Échap, et avant les sorts, qui prendraient les chiffres.
func _input(evenement: InputEvent) -> void:
	if not est_ouverte():
		return
	if commentaire.has_focus():
		_pendant_qu_il_ecrit(evenement)
		return
	if evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()
		return
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or touche.echo or get_viewport().gui_get_focus_owner() is LineEdit:
		return  # le chat est ouvert : ses chiffres sont à lui
	var code := touche.physical_keycode if touche.physical_keycode != KEY_NONE else touche.keycode
	if code >= KEY_0 and code <= KEY_9:
		noter(code - KEY_0)
	elif code >= KEY_KP_0 and code <= KEY_KP_9:
		noter(code - KEY_KP_0)
	else:
		return
	get_viewport().set_input_as_handled()


func _pendant_qu_il_ecrit(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.pressed and not commentaire.get_global_rect().has_point(clic.position):
		_finir_d_ecrire()
		return
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed:
		return
	if touche.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_finir_d_ecrire()
	elif touche.keycode == KEY_ESCAPE:
		commentaire.text = _enregistre
		commentaire.release_focus()
	else:
		return
	get_viewport().set_input_as_handled()


func _finir_d_ecrire() -> void:
	commentaire.release_focus()
	var dit := commentaire.text.strip_edges()
	if dit == "":
		commentaire.text = _enregistre  # on ne retire pas un commentaire, on en écrit un autre
	elif dit != _enregistre:
		_enregistre = dit
		# Son texte reste dans son fichier : le journal de partie dit seulement qu'il y en a un.
		_repondre({"commentaire": dit}, "Commentaire gardé.", "commentaire de %d lettres" % dit.length())


func _poser_la_pause() -> void:
	if not get_tree().paused:
		_pause_posee = true
		get_tree().paused = true


func _lever_la_pause() -> void:
	if _pause_posee:
		_pause_posee = false
		get_tree().paused = false


func _exit_tree() -> void:
	_lever_la_pause()


# --- Construction -------------------------------------------------------------------------------

# À gauche, au-dessus du chat et de la barre : le modèle reste visible à droite.
func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.theme_type_variation = &"FenetrePleine"
	panneau.mouse_force_pass_scroll_events = false  # la molette ne zoome pas derrière
	panneau.custom_minimum_size.x = LARGEUR
	ThemeInterface.habiller(panneau, "montreur")
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	panneau.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panneau)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 10)
	panneau.add_child(colonne)
	_nom = _texte(colonne, 20, &"Titre")
	_phrase = _texte(colonne, TEXTE)
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", 4)
	colonne.add_child(rangee)
	for note in Reponses.NOTE_MAX + 1:
		_notes.append(_bouton(rangee, str(note), noter.bind(note)))
	_mieux = _bouton(colonne, "", comparer.bind(-1))
	_moins = _bouton(colonne, "", comparer.bind(1))
	commentaire = LineEdit.new()
	commentaire.placeholder_text = "Un commentaire, puis Entrée"
	commentaire.max_length = 1000
	commentaire.focus_mode = Control.FOCUS_CLICK
	commentaire.focus_entered.connect(_poser_la_pause)
	commentaire.focus_exited.connect(_lever_la_pause)
	colonne.add_child(commentaire)
	_etat = _texte(colonne, TEXTE)
	_credit = _texte(colonne, 12)
	_bouton(colonne, "Fermer", fermer)


func _texte(ou: Node, taille: int, sorte := &"") -> Label:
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
	bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bouton.add_theme_font_size_override("font_size", TEXTE)
	bouton.pressed.connect(action)
	ou.add_child(bouton)
	return bouton
