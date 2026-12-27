extends CanvasLayer
## Terminal de test (système "terminal" d'une carte, ou option --terminal : voir
## debug.gd). Entrée ouvre la saisie,
## Entrée envoie, Échap annule, flèche haut reprend la dernière ligne. Une ligne
## qui commence par "/" est une commande (commandes_terminal.gd), le reste est
## un message. Tout est ajouté à du_joueur.jsonl. Les réponses lues dans
## reponses.jsonl sont seulement affichées.
## L'action "capture" (F3) prend l'image du jeu, puis ouvre la saisie pour un
## commentaire : Entrée l'envoie, Échap envoie la capture sans lui.
## Les dernières lignes s'affichent 8 s. Saisie ouverte, le journal les garde
## toutes et la molette le fait défiler ; sur une ligne affichée, elle le rouvre.
## Le jeu est en pause tant que la saisie est ouverte ; ce nœud-ci continue.
## Un autre système demande une capture commentée avec capturer_et_commenter() :
##   get_tree().get_first_node_in_group("terminal").capturer_et_commenter({"vise": [x, y, z]})
## Godot n'a pas de console de jeu intégrée : LineEdit, Label et RichTextLabel
## suffisent.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const DUREE_AFFICHAGE := 8.0
const LIGNES_AFFICHEES := 8
const LIGNES_GARDEES := 300
const TAILLE_JOURNAL := Vector2(500, 240)  # à gauche du héros
const INVITE := "Message, ou /aide"
const INVITE_CAPTURE := "Capture prise. Commentaire facultatif : Entrée l'envoie, Échap envoie la capture seule"
const LARGEUR_CAPTURE := 1280
const CAPTURES_GARDEES := 30

static var _passe: Array[String] = []  # le journal, gardé quand la carte se recharge

var dossier := "user://messages"
var prendre_image: Callable = _image_ecran  # remplacée par le test

var _ligne: LineEdit
var _historique: VBoxContainer  # les dernières lignes, 8 s chacune
var _cadre: PanelContainer
var _journal: RichTextLabel     # tout, pendant la saisie ou la relecture
var _fin_relecture := 0         # instant où le journal rouvert à la molette se cache, en ms
var _minuterie: Timer
var _touches := {}  # actions du jeu retirées pendant la saisie
var _pause_posee := false  # vrai : la pause en cours est la nôtre
var _derniere := ""
var _numero := -1
var _lu := -1  # octets de reponses.jsonl déjà lus
var _tache := -1  # écriture de la capture, hors de l'image en cours
var _en_cours := {}   # la capture que _tache écrit
var _resultat := {}   # rempli par _tache, lu une fois qu'elle est finie
var _commentee := {}  # la capture dont le commentaire est attendu


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("terminal")
	var bas := VBoxContainer.new()
	bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bas.offset_left = 20
	bas.offset_right = -20
	bas.offset_bottom = -130
	bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bas)
	_creer_journal(bas)
	_historique = VBoxContainer.new()
	_historique.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bas.add_child(_historique)
	_ligne = LineEdit.new()
	_ligne.max_length = 500
	_ligne.context_menu_enabled = false
	_ligne.visible = false
	bas.add_child(_ligne)
	_minuterie = Timer.new()
	_minuterie.wait_time = 1.0
	_minuterie.autostart = true
	_minuterie.timeout.connect(lire_reponses)
	add_child(_minuterie)
	# Traitée par envoyer() : sa ligne s'écrit après l'image.
	Commandes.ajouter("print", "enregistrer une capture d'écran (un texte à la suite la commente) ; touche %s : tout de suite" \
		% _touche_de("capture"), Callable())
	Commandes.ajouter("p", "comme /print", Callable())
	Commandes.ajouter("aide", "liste les commandes", func(_arguments): return "\n".join(Commandes.lister()))


func _creer_journal(bas: Control) -> void:
	_cadre = PanelContainer.new()
	_cadre.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.visible = false
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	fond.set_content_margin_all(8)
	_cadre.add_theme_stylebox_override("panel", fond)
	bas.add_child(_cadre)
	_journal = RichTextLabel.new()
	_journal.custom_minimum_size = TAILLE_JOURNAL
	_journal.scroll_following = true  # sauf si le joueur est remonté
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE  # la molette passe par _input
	_cadre.add_child(_journal)
	for i in _passe.size():
		_ajouter_au_journal(_passe[i], i == 0)


# add_text : texte brut, le BBCode n'est pas interprété.
func _ajouter_au_journal(texte: String, premiere: bool) -> void:
	if not premiere:
		_journal.newline()
	_journal.add_text(texte)


func _touche_de(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode)
	return "?"


func est_ouvert() -> bool:
	return _ligne.visible


func _process(_delta: float) -> void:
	if _cadre.visible and not est_ouvert() and Time.get_ticks_msec() >= _fin_relecture:
		_montrer_journal(false)
	# Dernier enfant de la racine : son _input passe avant celui du jeu.
	var racine := get_tree().root
	if get_parent() == racine and get_index() != racine.get_child_count() - 1:
		racine.move_child(self, -1)


func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton:
		if _molette(evenement):
			get_viewport().set_input_as_handled()  # ni zoom, ni autre panneau
		return
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed:
		return
	var entree := touche.keycode in [KEY_ENTER, KEY_KP_ENTER] and not touche.alt_pressed
	if not est_ouvert():
		if touche.echo or not _en_jeu():
			return
		if touche.is_action_pressed("capture"):
			capturer_et_commenter()
		elif entree:
			ouvrir()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if entree:
		if not touche.echo:
			var texte := _ligne.text
			fermer()  # d'abord : "/print" montre le jeu sans la ligne
			if _commentee.is_empty():
				envoyer(texte)
			else:
				_commenter(texte)
	elif touche.keycode == KEY_ESCAPE:
		fermer()
		_commenter("")
	elif touche.keycode == KEY_UP:
		_ligne.text = _derniere
		_ligne.caret_column = _derniere.length()
	elif touche.keycode != KEY_TAB and not (touche.keycode >= KEY_F1 and touche.keycode <= KEY_F12):
		return  # la frappe va au LineEdit, qui la consomme
	get_viewport().set_input_as_handled()


## La molette fait défiler le journal. Vrai si elle est prise : partout pendant la
## saisie, sinon seulement au-dessus d'une ligne affichée ou du journal rouvert.
func _molette(clic: InputEventMouseButton) -> bool:
	if clic.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	if not est_ouvert() and not _sur_le_texte(clic.position):
		return false
	if clic.pressed:
		if not est_ouvert():
			_fin_relecture = Time.get_ticks_msec() + int(DUREE_AFFICHAGE * 1000)
			if not _cadre.visible:
				_montrer_journal(true)
		var barre := _journal.get_v_scroll_bar()
		var sens := -1.0 if clic.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		barre.value += sens * barre.page / 4.0 * (clic.factor if clic.factor > 0.0 else 1.0)
	return true


# Le texte lui-même : à côté, la molette reste au zoom.
func _sur_le_texte(point: Vector2) -> bool:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		return false
	if _cadre.visible:
		return _cadre.get_global_rect().has_point(point)
	return _historique.get_children().any(func(message: Label) -> bool:
		var zone := message.get_global_rect()
		zone.size.x = minf(zone.size.x, message.get_theme_font("font").get_multiline_string_size(
			message.text, HORIZONTAL_ALIGNMENT_LEFT, -1, message.get_theme_font_size("font_size")).x)
		return zone.has_point(point))


func _montrer_journal(montrer: bool) -> void:
	_cadre.visible = montrer
	_historique.visible = not montrer
	if montrer:
		_aller_en_bas()
		_aller_en_bas.call_deferred()  # une fois le journal mis en page


func _aller_en_bas() -> void:
	var barre := _journal.get_v_scroll_bar()
	barre.value = barre.max_value


# Ce que le LineEdit n'a pas pris (touche morte, sans caractère) ne descend pas
# jusqu'au jeu : certains raccourcis lisent la touche, pas une action.
func _unhandled_key_input(_evenement: InputEvent) -> void:
	if est_ouvert():
		get_viewport().set_input_as_handled()


func _en_jeu() -> bool:
	var scene := get_tree().current_scene
	return not get_tree().paused and scene != null and scene.has_node("Player")


func ouvrir(invite := INVITE) -> void:
	_ligne.placeholder_text = invite
	if est_ouvert():
		return
	# Sans leurs touches, les actions du jeu (et la marche) ne répondent plus.
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			_touches[action] = InputMap.action_get_events(action)
			Input.action_release(action)
			InputMap.action_erase_events(action)
	# La caméra lâche la souris quand la pause arrive (camera_rig.gd).
	_pause_posee = not get_tree().paused
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ligne.text = ""
	_ligne.visible = true
	_ligne.grab_focus()
	_ligne.edit()
	_montrer_journal(true)


func fermer() -> void:
	if not est_ouvert():
		return
	if _ligne.is_inside_tree():  # pas quand le terminal quitte l'arbre
		_ligne.release_focus()
	_ligne.visible = false
	if _pause_posee:  # jamais celle du menu ou de l'écran de fin
		_pause_posee = false
		get_tree().paused = false
	for action in _touches:
		for e in _touches[action]:
			InputMap.action_add_event(action, e)
			# Une touche restée enfoncée agit de nouveau sans être relâchée.
			if e is InputEventKey and (Input.is_physical_key_pressed(e.physical_keycode) \
					or Input.is_key_pressed(e.keycode)):
				Input.action_press(action)
	_touches.clear()
	_montrer_journal(false)


## Prend l'image tout de suite, puis ouvre la saisie pour un commentaire
## facultatif. [param en_plus] s'ajoute à la ligne envoyée (un point visé, par
## exemple). Renvoie false si une autre saisie est en cours ou le jeu en pause.
func capturer_et_commenter(en_plus := {}) -> bool:
	if est_ouvert() or not _commentee.is_empty() or not _en_jeu():
		return false
	var ligne := _contexte()
	ligne.merge(en_plus)
	_capturer(ligne, true)
	return true


## L'image du jeu une fois la ligne refermée. La ligne du fichier n'est ajoutée
## qu'après l'image, écrite en entier, et après le commentaire s'il est attendu
## ([param a_commenter] : la saisie s'ouvre dès que l'image est prise).
func _capturer(ligne: Dictionary, a_commenter := false) -> void:
	var capture := {"ligne": ligne, "chemin": "", "erreur": OK, "image_finie": false}
	if a_commenter:
		_commentee = capture
	visible = false  # l'image montre le jeu, sans les lignes du terminal
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	var image: Image = prendre_image.call()
	visible = true
	if a_commenter:
		ouvrir(INVITE_CAPTURE)
	if image == null or image.is_empty():
		capture["erreur"] = ERR_UNAVAILABLE
		_image_finie(capture)
		return
	_finir_capture()
	var maintenant := Time.get_unix_time_from_system()
	capture["chemin"] = dossier.path_join(
		"capture_%d_%03d.png" % [int(maintenant), int(fmod(maintenant, 1.0) * 1000.0)])
	_en_cours = capture
	_resultat = {"erreur": OK}
	_tache = WorkerThreadPool.add_task(_ecrire_capture.bind(image, capture["chemin"], _resultat))


func _image_ecran() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	return get_viewport().get_texture().get_image()


# Hors de l'image en cours, pour ne pas figer le jeu.
func _ecrire_capture(image: Image, chemin: String, resultat: Dictionary) -> void:
	if image.get_width() > LARGEUR_CAPTURE:
		image.resize(LARGEUR_CAPTURE, image.get_height() * LARGEUR_CAPTURE / image.get_width())
	DirAccess.make_dir_recursive_absolute(dossier)
	var erreur := image.save_png(chemin + ".tmp")
	if erreur == OK:
		erreur = DirAccess.rename_absolute(chemin + ".tmp", chemin)
	var captures := Array(DirAccess.get_files_at(dossier)).filter(
		func(f): return f.begins_with("capture_") and f.ends_with(".png"))
	captures.sort()
	for ancienne in captures.slice(0, maxi(captures.size() - CAPTURES_GARDEES, 0)):
		DirAccess.remove_absolute(dossier.path_join(ancienne))
	resultat["erreur"] = erreur
	_sur_image_ecrite.call_deferred(resultat)


func _sur_image_ecrite(resultat: Dictionary) -> void:
	if is_same(resultat, _resultat):  # sinon, déjà terminée par la capture suivante
		_finir_capture()


func _finir_capture() -> void:
	if _tache < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	var capture := _en_cours
	_en_cours = {}
	capture["erreur"] = _resultat["erreur"]
	_image_finie(capture)


func _image_finie(capture: Dictionary) -> void:
	capture["image_finie"] = true
	if capture["erreur"] == OK:
		capture["ligne"]["image"] = ProjectSettings.globalize_path(capture["chemin"])
	_envoyer_capture(capture)


## Fin de la saisie ouverte par la touche de capture.
func _commenter(texte: String) -> void:
	if _commentee.is_empty():
		return
	var capture := _commentee
	_commentee = {}
	texte = texte.strip_edges()
	if not texte.is_empty():
		_derniere = texte
	var apres_commande = Commandes.commentaire_de_capture(texte)  # "/p" tapé par habitude
	capture["ligne"]["texte"] = texte if apres_commande == null else apres_commande
	_envoyer_capture(capture)


# Appelée après l'image et après le commentaire : la dernière des deux écrit.
func _envoyer_capture(capture: Dictionary) -> void:
	if not capture["image_finie"] or is_same(capture, _commentee):
		return
	var ligne: Dictionary = capture["ligne"]
	if not _ecrire(ligne):
		return
	if ligne["texte"] != "":
		afficher("> " + ligne["texte"])
	afficher("Capture enregistrée" if capture["erreur"] == OK \
		else "Capture impossible : %s" % error_string(capture["erreur"]))


## Ce que le joueur a tapé : seul chemin qui peut lancer une commande.
func envoyer(texte: String) -> void:
	texte = texte.strip_edges()
	if texte.is_empty():
		return
	_derniere = texte
	var ligne := _contexte()  # avant la commande : d'où elle a été tapée
	var commentaire = Commandes.commentaire_de_capture(texte)
	if commentaire != null:
		ligne["texte"] = commentaire
		_capturer(ligne)
		return
	afficher("> " + texte)
	ligne["texte"] = texte
	if texte.begins_with("/"):
		var resultat := Commandes.executer(texte)
		ligne["resultat"] = resultat
		afficher(resultat)
		_ecrire(ligne)
	elif _ecrire(ligne):
		# Personne ne lit forcément en face : ne rien promettre.
		afficher("Message enregistré")


## Une ligne dans le journal et, pour 8 s, à l'écran. Texte brut.
func afficher(texte: String) -> void:
	_passe.append(texte)
	_ajouter_au_journal(texte, _passe.size() == 1)
	if _passe.size() > LIGNES_GARDEES:
		for i in _passe.pop_front().count("\n") + 1:
			_journal.remove_paragraph(0)
	var message := Label.new()
	message.text = texte
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	message.add_theme_constant_override("outline_size", 6)
	_historique.add_child(message)
	if _historique.get_child_count() > LIGNES_AFFICHEES:
		var ancien := _historique.get_child(0)
		_historique.remove_child(ancien)
		ancien.queue_free()
	get_tree().create_timer(DUREE_AFFICHAGE).timeout.connect(message.queue_free)


func _contexte() -> Dictionary:
	var chemin := dossier.path_join("du_joueur.jsonl")
	if _numero < 0:
		_numero = FileAccess.get_file_as_string(chemin).count("\n") if FileAccess.file_exists(chemin) else 0
	_numero += 1
	var contexte := {
		"numero": _numero,
		"heure": Time.get_datetime_string_from_system(false, true),
		"texte": "",
		"carte": null,
		"position": null,
		"images_par_seconde": Engine.get_frames_per_second(),
		"cible": null,
		"version": _version(),
		"image": null,
	}
	var scene := get_tree().current_scene
	if scene != null and scene.has_node("Player"):
		contexte["carte"] = scene.get("carte")  # "jeu" ou "essai" (main.gd)
		var p: Vector3 = scene.get_node("Player").global_position
		contexte["position"] = [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]
		var ciblage := scene.find_child("Ciblage", true, false)
		if ciblage != null and ciblage.cible_actuelle() != null:
			contexte["cible"] = ciblage.cible_actuelle().personnage.obtenir_nom()
	for noeud in get_tree().get_nodes_in_group("contexte_terminal"):
		contexte.merge(noeud.contexte_terminal())  # longue_vue.gd : le point visé
	return contexte


func _ecrire(ligne: Dictionary) -> bool:
	var chemin := dossier.path_join("du_joueur.jsonl")
	DirAccess.make_dir_recursive_absolute(dossier)
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(chemin) else FileAccess.WRITE
	var fichier := FileAccess.open(chemin, mode)
	if fichier == null:
		afficher("Message non écrit : %s" % error_string(FileAccess.get_open_error()))
		return false
	fichier.seek_end()
	fichier.store_line(JSON.stringify(ligne))
	fichier.flush()
	return true


## Affiche les lignes complètes {"texte": "..."} ajoutées depuis la dernière
## lecture. Une ligne abîmée est ignorée.
func lire_reponses() -> void:
	var fichier := FileAccess.open(dossier.path_join("reponses.jsonl"), FileAccess.READ)
	if fichier == null:
		_lu = 0  # pas encore de fichier : tout ce qui viendra est nouveau
		return
	var taille := fichier.get_length()
	if _lu < 0:
		_lu = taille  # les réponses d'une partie précédente
	elif taille < _lu:
		_lu = 0  # fichier recommencé
	if taille == _lu:
		return
	fichier.seek(_lu)
	var octets := fichier.get_buffer(taille - _lu)
	var fin := octets.rfind(10)  # la ligne en cours d'écriture attendra
	if fin < 0:
		return
	_lu += fin + 1
	for ligne in octets.slice(0, fin).get_string_from_utf8().split("\n", false):
		var json := JSON.new()
		if json.parse(ligne) == OK and json.data is Dictionary and json.data.get("texte") is String:
			afficher(json.data["texte"])


func _version() -> String:
	var tete := FileAccess.get_file_as_string("res://.git/HEAD").strip_edges() \
		if FileAccess.file_exists("res://.git/HEAD") else ""
	if tete.begins_with("ref: "):
		var ref := "res://.git/" + tete.substr(5)
		tete = FileAccess.get_file_as_string(ref).strip_edges() if FileAccess.file_exists(ref) else tete.substr(5)
	return tete.left(12) if tete != "" else "inconnue"


func _exit_tree() -> void:
	fermer()
	_commenter(_ligne.text)  # la capture part avec ce qui était déjà tapé
	_finir_capture()
