extends CanvasLayer
## Terminal de test (système "terminal" d'une carte, ou option --terminal : voir
## debug.gd). Entrée ouvre la saisie,
## Entrée envoie, Échap annule, flèche haut reprend la dernière ligne. Une ligne
## qui commence par "/" est une commande (commandes_terminal.gd), le reste est
## un message. Tout est ajouté à du_joueur.jsonl. Les réponses lues dans
## reponses.jsonl sont seulement affichées.
## Godot n'a pas de console de jeu intégrée : LineEdit et Label suffisent.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const DUREE_AFFICHAGE := 8.0
const LIGNES_AFFICHEES := 8
const LARGEUR_CAPTURE := 1280
const CAPTURES_GARDEES := 30

var dossier := "user://messages"
var prendre_image: Callable = _image_ecran  # remplacée par le test

var _ligne: LineEdit
var _historique: VBoxContainer
var _minuterie: Timer
var _touches := {}  # actions du jeu retirées pendant la saisie
var _souris := Input.MOUSE_MODE_VISIBLE
var _derniere := ""
var _numero := -1
var _lu := -1  # octets de reponses.jsonl déjà lus
var _tache := -1  # écriture de la capture, hors de l'image en cours


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bas := VBoxContainer.new()
	bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bas.offset_left = 20
	bas.offset_right = -20
	bas.offset_bottom = -130
	bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bas)
	_historique = VBoxContainer.new()
	_historique.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bas.add_child(_historique)
	_ligne = LineEdit.new()
	_ligne.placeholder_text = "Message, ou /aide"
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
	Commandes.ajouter("print", "enregistrer une capture d'écran (un texte à la suite la commente)", Callable())
	Commandes.ajouter("aide", "liste les commandes", func(_arguments): return "\n".join(Commandes.lister()))


func est_ouvert() -> bool:
	return _ligne.visible


func _process(_delta: float) -> void:
	# Dernier enfant de la racine : son _input passe avant celui du jeu.
	var racine := get_tree().root
	if get_parent() == racine and get_index() != racine.get_child_count() - 1:
		racine.move_child(self, -1)


func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed:
		return
	var entree := touche.keycode in [KEY_ENTER, KEY_KP_ENTER] and not touche.alt_pressed
	if not est_ouvert():
		if entree and not touche.echo and _en_jeu():
			ouvrir()
			get_viewport().set_input_as_handled()
		return
	if entree:
		if not touche.echo:
			var texte := _ligne.text
			fermer()  # d'abord : "/print" montre le jeu sans la ligne
			envoyer(texte)
	elif touche.keycode == KEY_ESCAPE:
		fermer()
	elif touche.keycode == KEY_UP:
		_ligne.text = _derniere
		_ligne.caret_column = _derniere.length()
	elif touche.keycode != KEY_TAB and not (touche.keycode >= KEY_F1 and touche.keycode <= KEY_F12):
		return  # la frappe va au LineEdit, qui la consomme
	get_viewport().set_input_as_handled()


# Ce que le LineEdit n'a pas pris (touche morte, sans caractère) ne descend pas
# jusqu'au jeu : certains raccourcis lisent la touche, pas une action.
func _unhandled_key_input(_evenement: InputEvent) -> void:
	if est_ouvert():
		get_viewport().set_input_as_handled()


func _en_jeu() -> bool:
	var scene := get_tree().current_scene
	return not get_tree().paused and scene != null and scene.has_node("Player")


func ouvrir() -> void:
	# Sans leurs touches, les actions du jeu (et la marche) ne répondent plus.
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			_touches[action] = InputMap.action_get_events(action)
			Input.action_release(action)
			InputMap.action_erase_events(action)
	_souris = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ligne.text = ""
	_ligne.visible = true
	_ligne.grab_focus()
	_ligne.edit()
	for message in _historique.get_children():
		message.visible = true


func fermer() -> void:
	if not est_ouvert():
		return
	if _ligne.is_inside_tree():  # pas quand le terminal quitte l'arbre
		_ligne.release_focus()
	_ligne.visible = false
	Input.mouse_mode = _souris
	for action in _touches:
		for e in _touches[action]:
			InputMap.action_add_event(action, e)
			# Une touche restée enfoncée agit de nouveau sans être relâchée.
			if e is InputEventKey and (Input.is_physical_key_pressed(e.physical_keycode) \
					or Input.is_key_pressed(e.keycode)):
				Input.action_press(action)
	_touches.clear()
	for message in _historique.get_children():
		message.visible = Time.get_ticks_msec() < message.get_meta("fin")


## "/print [texte]" : l'image du jeu une fois la ligne refermée. La ligne du
## fichier n'est ajoutée qu'après l'image, écrite en entier.
func _capturer(ligne: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	var image: Image = prendre_image.call()
	if image == null or image.is_empty():
		_apres_capture(ligne, "", ERR_UNAVAILABLE)
		return
	_finir_capture()
	var maintenant := Time.get_unix_time_from_system()
	var nom := "capture_%d_%03d.png" % [int(maintenant), int(fmod(maintenant, 1.0) * 1000.0)]
	_tache = WorkerThreadPool.add_task(_ecrire_capture.bind(image, ligne, nom))


func _image_ecran() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	return get_viewport().get_texture().get_image()


# Hors de l'image en cours, pour ne pas figer le jeu.
func _ecrire_capture(image: Image, ligne: Dictionary, nom: String) -> void:
	if image.get_width() > LARGEUR_CAPTURE:
		image.resize(LARGEUR_CAPTURE, image.get_height() * LARGEUR_CAPTURE / image.get_width())
	DirAccess.make_dir_recursive_absolute(dossier)
	var chemin := dossier.path_join(nom)
	var erreur := image.save_png(chemin + ".tmp")
	if erreur == OK:
		erreur = DirAccess.rename_absolute(chemin + ".tmp", chemin)
	var captures := Array(DirAccess.get_files_at(dossier)).filter(
		func(f): return f.begins_with("capture_") and f.ends_with(".png"))
	captures.sort()
	for ancienne in captures.slice(0, maxi(captures.size() - CAPTURES_GARDEES, 0)):
		DirAccess.remove_absolute(dossier.path_join(ancienne))
	_apres_capture.call_deferred(ligne, chemin, erreur)


func _apres_capture(ligne: Dictionary, chemin: String, erreur: Error) -> void:
	if erreur == OK:
		ligne["image"] = ProjectSettings.globalize_path(chemin)
	if _ecrire(ligne):
		afficher("Capture enregistrée" if erreur == OK else "Capture impossible : %s" % error_string(erreur))


func _finir_capture() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1


## Ce que le joueur a tapé : seul chemin qui peut lancer une commande.
func envoyer(texte: String) -> void:
	texte = texte.strip_edges()
	if texte.is_empty():
		return
	_derniere = texte
	var ligne := _contexte()  # avant la commande : d'où elle a été tapée
	if texte.get_slice(" ", 0).to_lower() == "/print":
		ligne["texte"] = texte.substr("/print".length()).strip_edges()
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


## Une ligne à l'écran, texte brut (un Label n'interprète pas le BBCode).
func afficher(texte: String) -> void:
	var message := Label.new()
	message.text = texte
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	message.add_theme_constant_override("outline_size", 6)
	message.set_meta("fin", Time.get_ticks_msec() + int(DUREE_AFFICHAGE * 1000))
	_historique.add_child(message)
	if _historique.get_child_count() > LIGNES_AFFICHEES:
		var ancien := _historique.get_child(0)
		_historique.remove_child(ancien)
		ancien.queue_free()
	get_tree().create_timer(DUREE_AFFICHAGE).timeout.connect(func():
		if is_instance_valid(message) and not est_ouvert():
			message.visible = false)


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
	_finir_capture()
