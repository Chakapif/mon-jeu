extends CanvasLayer
## =============================================================================
## ecran_choix.gd — Trois cartes, on en choisit une (#47, #239)
## =============================================================================
## Créé par main.gd si le système "ameliorations" est actif sur la carte. Sert aux
## améliorations (ameliorations.gd), dès qu'un choix est dû, et à toute autre
## question posée par demander() : la récompense de Maëlle. Le jeu est en pause.
## Choix à la souris ou avec 1, 2, 3. Une question suit l'autre.
##
## 1 est aussi la touche d'attaque, et on clique et on tape sans arrêt pendant un
## combat. Rien ne se choisit donc pendant ATTENTE_S, et une touche ne compte
## qu'après CALME_S sans toucher à 1, 2 ni 3 : qui martèle ne prend rien sans
## l'avoir lu. Les cartes restent pâles jusque-là.
##
## La pause fait lâcher la souris à la caméra (camera_rig.gd) : le curseur est
## libre ici, et le reste ensuite, même si un bouton était tenu.

const GROUPE := &"ecran_choix"
const NOMBRE_CARTES := 3
const ATTENTE_S := 1.0
const CALME_S := 0.8
const TOUCHES := [KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3]
const PALEUR := 0.45
const FONDU_S := 0.2
const TAILLE_CARTE := Vector2(270, 350)
const OR := Color(1.0, 0.82, 0.35)
const GRIS := Color(0.75, 0.75, 0.75)
const VERT := Color(0.6, 0.9, 0.55)
const FOND_CARTE := Color(0.12, 0.11, 0.14, 0.97)

var _ameliorations: Ameliorations
var _file: Array = []       # questions en attente
var _question := {}         # celle qui est affichée
var _ouvert_depuis := 0.0
var _calme := 0.0           # temps passé sans toucher à 1, 2 ni 3
var _fond: ColorRect
var _titre: Label
var _sous_titre: Label
var _aide: Label
var _cartes: HBoxContainer


func _ready() -> void:
	name = "EcranChoix"
	layer = 50
	add_to_group(GROUPE)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_construire()
	# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
	_ameliorations = get_node("/root/Joueur").ameliorations
	# Différé : plusieurs niveaux gagnés d'un coup n'ouvrent l'écran qu'une fois, et
	# une tenue qu'on enfile est prise en compte avant le tirage.
	_ameliorations.change.connect(_actualiser, CONNECT_DEFERRED)
	_actualiser.call_deferred()  # choix restés en attente dans la sauvegarde


## Pose une question : {"titre", "cartes": [{"nom", "effet", "phrase", "icone",
## "note" (facultative)}], "choisir": Callable(numéro de la carte)}, et au besoin
## "sous_titre".
func demander(question: Dictionary) -> void:
	_file.append(question)
	_actualiser()


func est_ouvert() -> bool:
	return _fond.visible


## Les cartes affichées, dans l'ordre (tests).
func cartes_affichees() -> Array:
	return _question.get("cartes", [])


func _process(delta: float) -> void:
	if not est_ouvert():
		return
	_ouvert_depuis += delta
	_calme = 0.0 if TOUCHES.any(Input.is_physical_key_pressed) else _calme + delta
	# Invisible pour la souris plutôt que désactivée : un bouton réactivé prendrait le
	# relâchement d'un clic commencé trop tôt.
	for carte: Button in _cartes.get_children():
		carte.mouse_filter = Control.MOUSE_FILTER_IGNORE if _ouvert_depuis < ATTENTE_S else Control.MOUSE_FILTER_STOP
	_cartes.modulate.a = move_toward(_cartes.modulate.a, 1.0 if _touches_pretes() else PALEUR, delta / FONDU_S)


func _touches_pretes() -> bool:
	return _ouvert_depuis >= ATTENTE_S and _calme >= CALME_S


# Avant tout le monde : Échap n'ouvre pas le menu, 1 à 3 ne lancent pas de coup.
func _input(evenement: InputEvent) -> void:
	if not est_ouvert() or not evenement is InputEventKey:
		return
	var touche := evenement as InputEventKey
	var rang := TOUCHES.find(touche.physical_keycode)
	if rang >= 0 and touche.pressed and not touche.echo:
		var pretes := _touches_pretes()
		_calme = 0.0
		if pretes:
			choisir(rang % NOMBRE_CARTES)
	get_viewport().set_input_as_handled()


func _actualiser() -> void:
	if est_ouvert():
		return
	if not _file.is_empty():
		_ouvrir(_file.pop_front())
	elif _ameliorations.choix_dus() > 0 and _joueur_debout():
		_ouvrir(_question_d_amelioration())


# Pas de carte pendant la scène de la mort : tout y est remis à zéro.
func _joueur_debout() -> bool:
	return _ameliorations.get_parent().personnage.est_vivant()


func _question_d_amelioration() -> Dictionary:
	var tirage := _ameliorations.tirer(NOMBRE_CARTES)
	var palier := _ameliorations.palier_du_choix()
	var cartes := tirage.map(func(a: Dictionary) -> Dictionary:
		var notes: PackedStringArray = []
		var style := Ameliorations.texte_style(a)
		if style != "":
			notes.append(style)
		if a["maximum"] > 1:
			notes.append("%d / %d" % [_ameliorations.nombre(a["id"]), a["maximum"]])
		return {"nom": a["nom"], "effet": Ameliorations.texte_effet(a), "phrase": a["phrase"],
			"icone": a["icone"], "note": "   ".join(notes)})
	return {
		"titre": "Niveau %d ! Choisis une amélioration" % palier if palier > 0 else "Un cadeau. Choisis une amélioration",
		"cartes": cartes,
		"choisir": func(i: int) -> void: _ameliorations.choisir(tirage[i]["id"]),
	}


func _ouvrir(question: Dictionary) -> void:
	_question = question
	_ouvert_depuis = 0.0
	_calme = 0.0
	_titre.text = question["titre"]
	_sous_titre.text = question.get("sous_titre", "")
	_sous_titre.visible = _sous_titre.text != ""
	_sous_titre.add_theme_color_override("font_color", question.get("couleur", Color.WHITE))
	_aide.text = "Clique sur une carte, ou touche 1, 2, 3"
	for ancienne in _cartes.get_children():
		_cartes.remove_child(ancienne)
		ancienne.queue_free()
	for i in cartes_affichees().size():
		_cartes.add_child(_creer_carte(i, cartes_affichees()[i]))
	_fond.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cartes.modulate.a = 0.0


## Prend la carte [param index]. Sans effet pendant ATTENTE_S après l'ouverture.
func choisir(index: int) -> void:
	if not est_ouvert() or _ouvert_depuis < ATTENTE_S or index >= cartes_affichees().size():
		return
	var action: Callable = _question["choisir"]
	_question = {}
	_fond.visible = false
	get_tree().paused = false
	action.call(index)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("amelioration")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_actualiser()


# --- Construction --------------------------------------------------------------

func _construire() -> void:
	_fond = ColorRect.new()
	_fond.name = "Fond"
	_fond.color = Color(0.0, 0.0, 0.0, 0.75)
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fond.visible = false
	add_child(_fond)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fond.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 18)
	centre.add_child(colonne)
	_titre = _texte(colonne, "", 34, OR)
	_sous_titre = _texte(colonne, "", 22, Color.WHITE)
	_cartes = HBoxContainer.new()
	_cartes.alignment = BoxContainer.ALIGNMENT_CENTER
	_cartes.add_theme_constant_override("separation", 24)
	colonne.add_child(_cartes)
	_aide = _texte(colonne, "", 18, Color.WHITE)


func _creer_carte(index: int, contenu: Dictionary) -> Button:
	var carte := Button.new()
	carte.custom_minimum_size = TAILLE_CARTE
	carte.focus_mode = Control.FOCUS_NONE  # la barre d'espace ne doit rien choisir
	carte.mouse_filter = Control.MOUSE_FILTER_IGNORE  # voir _process
	carte.add_theme_stylebox_override("normal", _cadre(Color(0.45, 0.4, 0.3), 2))
	carte.add_theme_stylebox_override("hover", _cadre(OR, 5))
	carte.add_theme_stylebox_override("pressed", _cadre(Color.WHITE, 5))
	carte.pressed.connect(choisir.bind(index))
	var marge := MarginContainer.new()
	marge.set_anchors_preset(Control.PRESET_FULL_RECT)
	marge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cote in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, 14)
	carte.add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 8)
	marge.add_child(colonne)

	_texte(colonne, str(index + 1), 20, GRIS)
	var icone := TextureRect.new()
	icone.texture = load(contenu["icone"])
	icone.custom_minimum_size.y = 84
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_child(icone)
	_texte(colonne, contenu["nom"], 22, Color.WHITE)
	_texte(colonne, contenu["effet"], 20, OR)
	_texte(colonne, contenu["phrase"], 15, GRIS).size_flags_vertical = Control.SIZE_EXPAND_FILL
	if str(contenu.get("note", "")) != "":
		_texte(colonne, contenu["note"], 15, VERT)
	return carte


func _texte(parent: Control, contenu: String, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.text = contenu
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_color_override("font_color", couleur)
	parent.add_child(etiquette)
	return etiquette


func _cadre(bordure: Color, epaisseur: int) -> StyleBoxFlat:
	var cadre := StyleBoxFlat.new()
	cadre.bg_color = FOND_CARTE
	cadre.border_color = bordure
	cadre.set_border_width_all(epaisseur)
	cadre.set_corner_radius_all(8)
	return cadre
