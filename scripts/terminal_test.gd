extends CanvasLayer
## Terminal de test (option --terminal, voir debug.gd). Entrée ouvre la saisie,
## Entrée envoie, Échap annule, flèche haut reprend la dernière ligne. Une ligne
## qui commence par "/" est une commande (commandes_terminal.gd), le reste est
## un message. Tout est ajouté à du_joueur.jsonl. Les réponses lues dans
## reponses.jsonl sont seulement affichées.
## Godot n'a pas de console de jeu intégrée : LineEdit et Label suffisent.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const DUREE_AFFICHAGE := 8.0
const LIGNES_AFFICHEES := 8

var dossier := "user://messages"

var _ligne: LineEdit
var _historique: VBoxContainer
var _minuterie: Timer
var _touches := {}  # actions du jeu retirées pendant la saisie
var _souris := Input.MOUSE_MODE_VISIBLE
var _derniere := ""
var _numero := -1
var _lu := -1  # octets de reponses.jsonl déjà lus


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
			envoyer(_ligne.text)
			fermer()
	elif touche.keycode == KEY_ESCAPE:
		fermer()
	elif touche.keycode == KEY_UP:
		_ligne.text = _derniere
		_ligne.caret_column = _derniere.length()
	elif touche.keycode != KEY_TAB and not (touche.keycode >= KEY_F1 and touche.keycode <= KEY_F12):
		return  # la frappe va au LineEdit, qui la consomme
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
	_ligne.release_focus()
	_ligne.visible = false
	Input.mouse_mode = _souris
	for action in _touches:
		for e in _touches[action]:
			InputMap.action_add_event(action, e)
	_touches.clear()
	for message in _historique.get_children():
		message.visible = Time.get_ticks_msec() < message.get_meta("fin")


## Ce que le joueur a tapé : seul chemin qui peut lancer une commande.
func envoyer(texte: String) -> void:
	texte = texte.strip_edges()
	if texte.is_empty():
		return
	_derniere = texte
	afficher("> " + texte)
	var ligne := _contexte()  # avant la commande : d'où elle a été tapée
	ligne["texte"] = texte
	if texte.begins_with("/"):
		var resultat := Commandes.executer(texte)
		ligne["resultat"] = resultat
		afficher(resultat)
	_ecrire(ligne)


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


func _ecrire(ligne: Dictionary) -> void:
	var chemin := dossier.path_join("du_joueur.jsonl")
	DirAccess.make_dir_recursive_absolute(dossier)
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(chemin) else FileAccess.WRITE
	var fichier := FileAccess.open(chemin, mode)
	if fichier == null:
		afficher("Message non écrit : %s" % error_string(FileAccess.get_open_error()))
		return
	fichier.seek_end()
	fichier.store_line(JSON.stringify(ligne))
	fichier.flush()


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
