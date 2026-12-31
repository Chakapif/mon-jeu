extends CanvasLayer
## =============================================================================
## ecran_choix.gd — Trois cartes, on en choisit une (#47, #239)
## =============================================================================
## Créé par main.gd si le système "ameliorations" est actif sur la carte. Sert aux
## améliorations (ameliorations.gd) et à toute autre question posée par demander() :
## la récompense de Maëlle. Le jeu est en pause. Choix à la souris ou avec 1, 2, 3.
##
## Une carte de niveau n'interrompt jamais le combat : elle attend ouvrir_un_choix()
## (compteur_cartes.gd, touche R). Une carte offerte s'ouvre tout de suite. S'il en
## reste, R passe à la suivante et Échap rend au combat ; refermée, une carte attend
## avec le même tirage.
##
## 1 est aussi la touche d'attaque, et on clique et on tape sans arrêt pendant un
## combat. Rien ne se choisit donc pendant ATTENTE_S, et une touche ne compte
## qu'après CALME_S sans toucher à 1, 2 ni 3 : qui martèle ne prend rien sans
## l'avoir lu. Les cartes restent pâles jusque-là.
##
## La pause fait lâcher la souris à la caméra (camera_rig.gd) : le curseur est
## libre ici, et le reste ensuite, même si un bouton était tenu.
##
## Le chat s'ouvre par-dessus (terminal_test.gd) : tant qu'on y écrit, aucune carte ne se
## prend, ni au clavier ni à la souris.

const Butin := preload("res://scripts/butin.gd")
const GROUPE := &"ecran_choix"
const SOUS_LE_CHAT := &"contexte_terminal"  # sa pause n'empêche pas d'écrire
const NOMBRE_CARTES := 3
const ATTENTE_S := 1.0
const CALME_S := 0.8
const TOUCHES := [KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3]
const PALEUR := 0.45
const FONDU_S := 0.2
const TOUCHE_SUIVANTE := "choisir_carte"
const TAILLE_CARTE := Vector2(270, 430)
const PALEUR_ENDORMIE := 0.7
const ROUGE_SANG := Color("8e0b16")
const ROUGE_LISIBLE := Color("e8505c")  # le même, pour du texte sur fond noir
const OR := Color(1.0, 0.82, 0.35)
const GRIS := Color(0.75, 0.75, 0.75)
const VERT := Color(0.6, 0.9, 0.55)
const FOND_CARTE := Color(0.12, 0.11, 0.14, 0.97)

var _ameliorations: Ameliorations
var _file: Array = []       # questions en attente
var _question := {}         # celle qui est affichée
var _cadeaux := 0           # cartes offertes, à ouvrir dès que possible
var _pause_mise := false    # la pause vient d'ici : la rendre en se fermant
var _ouvert_depuis := 0.0
var _calme := 0.0           # temps passé sans toucher à 1, 2 ni 3
var _fond: ColorRect
var _titre: Label
var _sous_titre: Label
var _aide: Label
var _cartes: HBoxContainer
var _relance: Button        # « D'autres cartes », seulement pour une amélioration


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
	_ameliorations.cadeau.connect(func() -> void: _cadeaux += 1)
	_ameliorations.change.connect(_actualiser, CONNECT_DEFERRED)


## Pose une question : {"titre", "cartes": [{"nom", "effet", "phrase", "icone",
## "note" (facultative)}], "choisir": Callable(numéro de la carte)}, et au besoin
## "sous_titre".
func demander(question: Dictionary) -> void:
	_file.append(question)
	_actualiser()


func est_ouvert() -> bool:
	return _fond.visible


## Ouvre la plus ancienne carte en attente, à la demande du joueur. Sans effet s'il n'y
## en a pas, ou si autre chose occupe l'écran.
func ouvrir_un_choix() -> void:
	var pourquoi := "déjà ouvert" if est_ouvert() else "jeu en pause" if get_tree().paused \
		else "héros à terre" if not _joueur_debout() else "aucune carte due" if _ameliorations.choix_dus() <= 0 \
		else "un autre écran est ouvert" if _autre_ecran_ouvert() else ""
	if pourquoi != "":
		_noter("carte demandée, rien ne s'ouvre : " + pourquoi)
		return
	_ouvrir(_question_d_amelioration())


## Rend au combat sans rien prendre. Sans effet sur une question de Maëlle.
func refermer() -> void:
	if est_ouvert() and _question.get("refermable", false):
		_fermer()
		_actualiser()


## Ce qui est écrit en haut (tests).
func titre() -> String:
	return _titre.text if est_ouvert() else ""


## Les cartes affichées, dans l'ordre (tests).
func cartes_affichees() -> Array:
	return _question.get("cartes", [])


func _process(delta: float) -> void:
	if not est_ouvert():
		return
	# En vrai temps : un coup de foule ralentit le jeu juste quand on gagne un niveau.
	delta /= maxf(Engine.time_scale, 0.01)
	_ouvert_depuis += delta
	_calme = 0.0 if TOUCHES.any(Input.is_physical_key_pressed) else _calme + delta
	# Invisible pour la souris plutôt que désactivée : un bouton réactivé prendrait le
	# relâchement d'un clic commencé trop tôt.
	var filtre := Control.MOUSE_FILTER_IGNORE if _ouvert_depuis < ATTENTE_S or _on_ecrit() else Control.MOUSE_FILTER_STOP
	for carte: Button in _cartes.get_children():
		carte.mouse_filter = filtre
		if carte.has_meta("bat"):
			carte.pivot_offset = carte.size / 2.0
			carte.scale = Vector2.ONE * (1.0 + 0.03 * _battement(_ouvert_depuis))
	_relance.mouse_filter = filtre
	_cartes.modulate.a = move_toward(_cartes.modulate.a, 1.0 if _touches_pretes() else PALEUR, delta / FONDU_S)


# Deux coups puis un repos, une fois par seconde, comme un cœur.
static func _battement(temps: float) -> float:
	var instant := fmod(temps, 1.0)
	return exp(-pow((instant - 0.1) * 14.0, 2.0)) + 0.7 * exp(-pow((instant - 0.35) * 14.0, 2.0))


func _touches_pretes() -> bool:
	return _ouvert_depuis >= ATTENTE_S and _calme >= CALME_S


func _on_ecrit() -> bool:
	var chat := get_tree().get_first_node_in_group("terminal")
	return chat != null and chat.est_ouvert()


## Ce que le chat ajoute à un message écrit devant les cartes : rien.
func contexte_terminal() -> Dictionary:
	return {}


# Avant tout le monde : Échap n'ouvre pas le menu, 1 à 3 ne lancent pas de coup.
func _input(evenement: InputEvent) -> void:
	if not est_ouvert() or _on_ecrit() or not evenement is InputEventKey:
		return
	var touche := evenement as InputEventKey
	var rang := TOUCHES.find(touche.physical_keycode)
	if rang >= 0 and touche.pressed and not touche.echo:
		var pretes := _touches_pretes()
		if not pretes:
			_noter("touche %s sans effet : ouvert depuis %.1f s (%.1f voulues), calme %.1f s (%.1f voulues)" % [
				OS.get_keycode_string(touche.physical_keycode), _ouvert_depuis, ATTENTE_S, _calme, CALME_S])
		_calme = 0.0
		if pretes:
			choisir(rang % NOMBRE_CARTES)
	elif evenement.is_action_pressed("pause"):
		refermer()
	elif evenement.is_action_pressed(TOUCHE_SUIVANTE) and _question.get("suite", false):
		_ouvrir_la_suivante()
	get_viewport().set_input_as_handled()


func _actualiser() -> void:
	if est_ouvert():
		return
	if not _file.is_empty():
		_ouvrir(_file.pop_front())
		return
	_cadeaux = mini(_cadeaux, _ameliorations.choix_dus())
	if _cadeaux > 0 and _joueur_debout():
		_cadeaux -= 1  # refermée, elle attend avec les autres
		_ouvrir(_question_d_amelioration("Un cadeau. Choisis une amélioration"))


# Pas de carte pendant la scène de la mort : tout y est remis à zéro.
func _joueur_debout() -> bool:
	return _ameliorations.get_parent().personnage.est_vivant()


func _autre_ecran_ouvert() -> bool:
	var voisins := get_parent()
	return get_tree().get_nodes_in_group("panneaux").any(func(p: Control) -> bool: return p.is_visible_in_tree()) \
		or voisins.has_node("Carte") and voisins.get_node("Carte").est_ouverte() \
		or voisins.has_node("Dialogue") and voisins.get_node("Dialogue").est_ouvert()


func _question_d_amelioration(titre_voulu := "Choisis une amélioration") -> Dictionary:
	var tirage := _ameliorations.tirage_en_cours(NOMBRE_CARTES)
	var cartes := tirage.map(func(a: Dictionary) -> Dictionary:
		var rarete := Catalogue.obtenir_rarete(a["rarete"])
		return {"nom": a["nom"], "effet": _ameliorations.texte_effet_pour_lui(a), "phrase": a["phrase"], "icone": a["icone"],
			"note": _ameliorations.texte_etat(a), "endormie": a["endormie"], "bat": a["chance"] != null,
			"sorte": Ameliorations.texte_sorte(a), "teinte": Ameliorations.couleur_de_la_sorte(a),
			"couleur": rarete["nom"], "cadre": ROUGE_SANG if a["chance"] != null else Color(rarete["couleur"])})
	return {
		"titre": titre_voulu,
		"cartes": cartes,
		"choisir": func(i: int) -> void: _prendre(tirage[i]),
		"refermable": true, "relance": true,
		"aide": "Clique sur une carte, ou touche 1, 2, 3. Échap : plus tard",
	}


func _prendre(carte: Dictionary) -> void:
	_ameliorations.choisir(carte["id"], carte["rarete"])
	var restent := _ameliorations.choix_dus()
	if restent > 0 and _cadeaux == 0 and _file.is_empty():
		_ouvrir({
			"titre": "Encore %d %s" % [restent, "carte" if restent == 1 else "cartes"],
			"cartes": [], "boutons": ["La suivante", "Retour au combat"],
			"choisir": func(i: int) -> void:
				if i == 0:
					_ouvrir_la_suivante(),
			"refermable": true, "suite": true,
			"aide": "R : la suivante. Échap : retour au combat",
		})


# Trois autres cartes contre de l'or. L'attente repart : on tape encore pour se battre.
func _relancer() -> void:
	if not est_ouvert() or _ouvert_depuis < ATTENTE_S or not _ameliorations.relancer(NOMBRE_CARTES):
		return
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("butin")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_ouvrir(_question_d_amelioration(_question["titre"]))


func _ouvrir_la_suivante() -> void:
	if est_ouvert():
		_fermer()
	ouvrir_un_choix()


func _ouvrir(question: Dictionary) -> void:
	if not est_ouvert():
		_pause_mise = not get_tree().paused
	_question = question
	_ouvert_depuis = 0.0
	_calme = 0.0
	_titre.text = question["titre"]
	_sous_titre.text = question.get("sous_titre", "")
	_sous_titre.visible = _sous_titre.text != ""
	_sous_titre.add_theme_color_override("font_color", question.get("couleur", Color.WHITE))
	_aide.text = question.get("aide", "Clique sur une carte, ou touche 1, 2, 3")
	for ancienne in _cartes.get_children():
		_cartes.remove_child(ancienne)
		ancienne.queue_free()
	for i in cartes_affichees().size():
		_cartes.add_child(_creer_carte(i, cartes_affichees()[i]))
	for i in question.get("boutons", []).size():
		_cartes.add_child(_creer_bouton(i, question["boutons"][i]))
	_montrer_la_relance()
	_fond.visible = true
	add_to_group(SOUS_LE_CHAT)
	_noter("ouvert : %s, cartes %s" % [question["titre"], ", ".join(cartes_affichees().map(
		func(carte: Dictionary) -> String: return str(carte.get("nom", "?"))))])
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cartes.modulate.a = 0.0


func _montrer_la_relance() -> void:
	_relance.visible = _question.get("relance", false)
	if not _relance.visible:
		return
	var prix := _ameliorations.prix_relance()
	var bourse: int = _ameliorations.get_parent().inventaire.pieces
	_relance.text = "D'autres cartes : %s     (tu as %s)" % [Butin.texte_monnaie(prix), Butin.texte_monnaie(bourse)]
	_relance.disabled = bourse < prix


func _fermer() -> void:
	if est_ouvert():
		_noter("refermé : %s" % _question.get("titre", "?"))
	_question = {}
	_fond.visible = false
	remove_from_group(SOUS_LE_CHAT)
	if _pause_mise:
		get_tree().paused = false


## Prend la carte [param index]. Sans effet pendant ATTENTE_S après l'ouverture.
func choisir(index: int) -> void:
	if not est_ouvert() or _ouvert_depuis < ATTENTE_S or index >= _cartes.get_child_count():
		_noter("carte %d sans effet : %s" % [index + 1, "écran fermé" if not est_ouvert()
			else "trop tôt, %.1f s sur %.1f" % [_ouvert_depuis, ATTENTE_S] if _ouvert_depuis < ATTENTE_S
			else "il n'y en a que %d" % _cartes.get_child_count()])
		return
	_noter("carte %d prise : %s" % [index + 1, cartes_affichees()[index].get("nom", "?")
		if index < cartes_affichees().size() else "bouton"])
	var action: Callable = _question["choisir"]
	var suite: bool = _question.get("suite", false)
	_fermer()
	action.call(index)
	if not suite:
		var sons := get_node_or_null("/root/Sons")
		if sons != null:
			sons.jouer("amelioration")
		get_node("/root/Sauvegarde").demander_sauvegarde()
	_actualiser()


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("choix", message)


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
	_relance = Button.new()
	_relance.focus_mode = Control.FOCUS_NONE
	_relance.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_relance.add_theme_font_size_override("font_size", 18)
	for etat: Array in [["normal", _cadre(Color(0.45, 0.4, 0.3), 2)], ["hover", _cadre(OR, 3)], ["pressed", _cadre(Color.WHITE, 3)],
			["disabled", _cadre(Color(0.3, 0.3, 0.3), 2)]]:
		etat[1].set_content_margin_all(10)
		_relance.add_theme_stylebox_override(etat[0], etat[1])
	_relance.pressed.connect(_relancer)
	colonne.add_child(_relance)
	_aide = _texte(colonne, "", 18, Color.WHITE)


func _creer_bouton(index: int, texte: String) -> Button:
	var bouton := _creer_cadre(index, Vector2(270, 70))
	bouton.text = texte
	bouton.add_theme_font_size_override("font_size", 22)
	return bouton


# Ce qui se clique : une carte, ou un simple bouton.
func _creer_cadre(index: int, taille: Vector2) -> Button:
	var carte := Button.new()
	carte.custom_minimum_size = taille
	carte.focus_mode = Control.FOCUS_NONE  # la barre d'espace ne doit rien choisir
	carte.mouse_filter = Control.MOUSE_FILTER_IGNORE  # voir _process
	carte.add_theme_stylebox_override("normal", _cadre(Color(0.45, 0.4, 0.3), 2))
	carte.add_theme_stylebox_override("hover", _cadre(OR, 5))
	carte.add_theme_stylebox_override("pressed", _cadre(Color.WHITE, 5))
	carte.pressed.connect(choisir.bind(index))
	return carte


func _creer_carte(index: int, contenu: Dictionary) -> Button:
	var carte := _creer_cadre(index, TAILLE_CARTE)
	if contenu.has("cadre"):
		carte.add_theme_stylebox_override("normal", _cadre(contenu["cadre"], 4))
	if contenu.get("endormie", false):
		carte.modulate.a = PALEUR_ENDORMIE
	if contenu.get("bat", false):
		carte.set_meta("bat", true)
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

	if contenu.has("sorte"):
		_texte(colonne, "%d   %s" % [index + 1, contenu["sorte"]], 17, contenu["teinte"])
	else:
		_texte(colonne, str(index + 1), 20, GRIS)
	var icone := TextureRect.new()
	icone.texture = load(contenu["icone"])
	icone.custom_minimum_size.y = 84
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_child(icone)
	_texte(colonne, contenu["nom"], 22, Color.WHITE)
	if contenu.has("couleur") and contenu.has("cadre"):
		_texte(colonne, contenu["couleur"], 15, contenu["cadre"] if contenu["cadre"] != ROUGE_SANG else ROUGE_LISIBLE)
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
