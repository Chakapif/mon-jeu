extends CanvasLayer
## =============================================================================
## annonce_sort.gd — « Nouveau sort ! » : lequel, sur quelle touche, ce qu'il fait
## =============================================================================
## Créé par main.gd avec le système « styles ». joueur.gd dit quels sorts sont
## nouveaux (sorts_nouveaux). Un bandeau par sort, l'un après l'autre, au-dessus de la
## jauge ; la case brille jusqu'au premier usage. Le temps s'arrête avec la pause :
## l'écran des cartes passe avant.

const DUREE_S := 5.0
const DUREE_LUEUR_S := 20.0
const OR := Color(1.0, 0.82, 0.35)
const COTE := 64.0
## Le bas du bandeau, en part de l'écran : au-dessus de la jauge du coup ultime.
const BAS := 0.74

var _file: Array = []      # les sorts qui attendent leur tour
var _reste := 0.0
var _lueurs := {}          # sort -> [secondes de lueur restantes, case]
var _panneau: PanelContainer
var _icone: TextureRect
var _titre: Label
var _touche: Label
var _phrase: Label

var _hud: CanvasLayer
@onready var _joueur: Node = get_node("/root/Joueur")


func _init(hud: CanvasLayer, combat: Node) -> void:
	name = "AnnonceSort"
	layer = 5  # sous l'écran des cartes
	_hud = hud
	combat.capacite_lancee.connect(func(capacite: Dictionary) -> void: _eteindre(capacite.get("id", "")))


func _ready() -> void:
	_construire()
	_joueur.sorts_nouveaux.connect(func(ids: Array) -> void: _file.append_array(ids))


func _process(delta: float) -> void:
	for id: String in _lueurs.keys():
		_lueurs[id][0] -= delta
		if _lueurs[id][0] <= 0.0 or _joueur.personnage.sorts.obtenir_barre()[_lueurs[id][1]] != id:
			_eteindre(id)
	# Derrière un panneau ouvert, il ne se lirait pas : le bandeau attend.
	if _hud.un_panneau_est_ouvert():
		_panneau.visible = false
		return
	_panneau.visible = _reste > 0.0
	_reste -= delta
	if _reste > 0.0:
		return
	# Un sort perdu entre-temps (arme changée, mort) ne s'annonce plus.
	while not _file.is_empty() and not _file[0] in _appris():
		_file.pop_front()
	_panneau.visible = not _file.is_empty()
	if _panneau.visible:
		_annoncer(_file.pop_front())


func _appris() -> Array:
	var personnage: Personnage = _joueur.personnage
	return Styles.sorts_de(personnage.equipement.obtenir("arme"), Styles.style_de(personnage.equipement), personnage.obtenir_niveau())


func _annoncer(id: String) -> void:
	var capacite := Catalogue.obtenir_capacite(id)
	var case: int = _joueur.personnage.sorts.obtenir_barre().find(id)
	_reste = DUREE_S
	_icone.texture = load(capacite["icone"])
	_titre.text = "Nouveau sort : %s" % capacite["nom"]
	_touche.text = "Touche %d" % (case + 1) if case >= 0 else "Porte un bouclier pour l'avoir"
	_phrase.text = Styles.explication(capacite, Styles.style_de(_joueur.personnage.equipement))
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("nouveau_sort")
	if case >= 0:
		_lueurs[id] = [DUREE_LUEUR_S, case]
		_hud.faire_briller(case, true, "nouveau")


func _eteindre(id: String) -> void:
	if _lueurs.has(id):
		_hud.faire_briller(_lueurs[id][1], false, "nouveau")
		_lueurs.erase(id)


func _construire() -> void:
	_panneau = PanelContainer.new()
	_panneau.visible = false
	_panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panneau.anchor_left = 0.5
	_panneau.anchor_right = 0.5
	_panneau.anchor_top = BAS
	_panneau.anchor_bottom = BAS
	_panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panneau.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.06, 0.06, 0.09, 0.92)
	fond.border_color = OR
	fond.set_border_width_all(2)
	fond.set_corner_radius_all(8)
	fond.set_content_margin_all(12)
	_panneau.add_theme_stylebox_override("panel", fond)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 14)
	_panneau.add_child(ligne)
	_icone = TextureRect.new()
	_icone.custom_minimum_size = Vector2.ONE * COTE
	_icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ligne.add_child(_icone)
	var textes := VBoxContainer.new()
	textes.add_theme_constant_override("separation", 0)
	ligne.add_child(textes)
	_titre = _etiquette(textes, 24, OR)
	_touche = _etiquette(textes, 20, Color.WHITE)
	_phrase = _etiquette(textes, 16, Color(0.85, 0.85, 0.9))
	for noeud: Control in [ligne, _icone, textes]:
		noeud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panneau)


func _etiquette(parent: Control, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_color_override("font_color", couleur)
	parent.add_child(etiquette)
	return etiquette
