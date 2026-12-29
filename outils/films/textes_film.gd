extends CanvasLayer
## =============================================================================
## textes_film.gd — Les petits textes dans le coin d'un film
## =============================================================================
## Trois lignes : ce que c'est, ce que ça fait, ce qu'il faut faire.
## Pour les films seulement, jamais dans le jeu. film.gd les crée :
##   textes.annoncer("Il fouette", "Sa queue rougit et s'abat.", "Dashe au travers.")
## L'image ne s'arrête jamais. La première fois, le texte entier reste 5,5 s, dans le coin
## gauche ; ensuite, le nom seul passe. Deux nouveautés proches : les cartes s'empilent,
## trois au plus. Fais court : une douzaine de mots.

const LARGE := 380.0
const ENTIER_S := 5.5
const NOM_S := 1.3
const AU_PLUS := 3

var _deja := {}
var _cartes := {}  # nom -> {"carte", "reste"}
var _pile: VBoxContainer
var _vue: Label


func _init() -> void:
	layer = 120
	_pile = VBoxContainer.new()
	_pile.position = Vector2(16.0, 92.0)
	_pile.add_theme_constant_override("separation", 8)
	_pile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pile)
	_vue = Label.new()
	_vue.text = "VUE D'OBSERVATEUR : tu ne la verras pas en jouant"
	_vue.add_theme_font_size_override("font_size", 20)
	_vue.add_theme_color_override("font_outline_color", Color.BLACK)
	_vue.add_theme_constant_override("outline_size", 8)
	_vue.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_vue.offset_top = 64.0  # sous la barre de vie de la cible
	_vue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vue.visible = false
	add_child(_vue)


func _process(delta: float) -> void:
	for nom: String in _cartes.keys():
		_cartes[nom]["reste"] -= delta
		if _cartes[nom]["reste"] <= 0.0:
			_retirer(nom)


func _retirer(nom: String) -> void:
	_cartes[nom]["carte"].queue_free()
	_cartes.erase(nom)


func connu(nom: String) -> bool:
	return _deja.has(nom)


func annoncer(nom: String, effet := "", geste := "") -> void:
	var entier := not _deja.has(nom)
	_deja[nom] = true
	if _cartes.has(nom):  # encore affichée : elle reste un peu plus
		_cartes[nom]["reste"] = maxf(_cartes[nom]["reste"], NOM_S)
		return
	while _cartes.size() >= AU_PLUS:
		_retirer(_cartes.keys()[0])
	var carte := _creer_carte(nom, effet if entier else "", geste if entier else "")
	_cartes[nom] = {"carte": carte, "reste": ENTIER_S if entier else NOM_S}
	if entier:
		print("VUE texte_%s %d" % [nom.to_lower().replace(" ", "_").replace("'", "_"), Engine.get_process_frames()])


## Hauteur de la première carte, en pixels : à régler si elle couvre le suivi des quêtes.
func placer(haut: float) -> void:
	_pile.position.y = haut


func observateur(actif: bool) -> void:
	_vue.visible = actif


func _creer_carte(nom: String, effet: String, geste: String) -> PanelContainer:
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.05, 0.05, 0.06, 0.8)
	fond.border_color = Color(0.62, 0.53, 0.36, 0.9)
	fond.set_border_width_all(1)
	fond.set_corner_radius_all(3)
	fond.set_content_margin_all(10)
	var carte := PanelContainer.new()
	carte.add_theme_stylebox_override("panel", fond)
	carte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pile.add_child(carte)
	var lignes := VBoxContainer.new()
	lignes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	carte.add_child(lignes)
	_ligne(lignes, nom, 24, Color(0.93, 0.8, 0.52))
	if effet != "":
		_ligne(lignes, effet, 18, Color(0.93, 0.92, 0.88))
	if geste != "":
		_ligne(lignes, "➜ " + geste, 19, Color(0.66, 0.9, 0.62))
	return carte


func _ligne(lignes: Control, texte: String, taille: int, teinte: Color) -> void:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", teinte)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = LARGE
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lignes.add_child(l)
