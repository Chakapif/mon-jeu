extends VBoxContainer
## =============================================================================
## jauge_ultime.gd — Au-dessus des touches : coup ultime et coup brutal (#239)
## =============================================================================
## Créée par main.gd avec le système « styles », dans l'interface. Une barre dorée
## qui se remplit, puis dit quelle touche presser ; pendant le coup ultime, le temps
## qui reste. Avec une arme de mêlée, les points du coup brutal. Cachée tant qu'il n'a
## ni l'un ni l'autre, et quand un panneau ouvert (groupe « panneaux ») passerait dessous.

const LARGEUR := 300.0
const OR := Color(1.0, 0.78, 0.2)
const ROUGE := Color(1.0, 0.3, 0.15)
const TOUCHE := 6

var _hud: CanvasLayer
var _combat: Node
var _barre: ProgressBar
var _texte: Label
var _brutal: Label
var _remplissage: StyleBoxFlat
var _temps := 0.0

@onready var _joueur: Node = get_node("/root/Joueur")


func _init(hud: CanvasLayer, combat: Node) -> void:
	name = "JaugeUltime"
	_hud = hud
	_combat = combat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = LARGEUR
	add_theme_constant_override("separation", 2)
	_brutal = _etiquette(18)
	add_child(_brutal)
	_barre = ProgressBar.new()
	_barre.custom_minimum_size = Vector2(LARGEUR, 24)
	_barre.show_percentage = false
	_barre.max_value = 1.0
	_barre.step = 0.0
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.08, 0.07, 0.1, 0.85)
	fond.border_color = Color(0.45, 0.38, 0.2)
	fond.set_border_width_all(2)
	fond.set_corner_radius_all(5)
	_barre.add_theme_stylebox_override("background", fond)
	_remplissage = StyleBoxFlat.new()
	_remplissage.set_corner_radius_all(4)
	_barre.add_theme_stylebox_override("fill", _remplissage)
	add_child(_barre)
	_texte = _etiquette(16)
	_texte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_barre.add_child(_texte)


func _etiquette(taille: int) -> Label:
	var etiquette := Label.new()
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_constant_override("outline_size", 5)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	return etiquette


func _process(delta: float) -> void:
	var pouvoirs: Node = _combat.pouvoirs
	var barre: Array = _joueur.personnage.sorts.obtenir_barre()
	# Les points du coup brutal arrivent bien avant le coup ultime.
	var ultime: bool = barre.size() >= TOUCHE and barre[TOUCHE - 1] != ""
	visible = pouvoirs != null and (ultime or "coup_brutal" in barre) and not _hud.un_panneau_est_ouvert()
	if not visible:
		return
	_temps += delta
	_montrer_le_coup_brutal(barre)
	_barre.visible = ultime
	_placer()
	if not ultime:
		return
	var nom: String = Catalogue.obtenir_capacite(barre[TOUCHE - 1])["nom"]
	if pouvoirs.ultime_en_cours() != "":
		var temps: Vector2 = pouvoirs.ultimes.temps()
		_barre.value = temps.x / maxf(temps.y, 0.1)
		_teinter(ROUGE)
		_texte.text = "%s : %d s" % [nom, ceili(temps.x)]
	elif pouvoirs.jauge >= 1.0:
		_barre.value = 1.0
		_teinter(OR.lerp(Color.WHITE, 0.35 + 0.35 * sin(_temps * 7.0)))
		_texte.text = "Touche %d : %s !" % [TOUCHE, nom]
	else:
		_barre.value = pouvoirs.jauge
		_teinter(OR.darkened(0.25))
		_texte.text = "%s  %d %%" % [nom, floori(pouvoirs.jauge * 100.0)]


# Même la même couleur referait toute la mise en page de la barre.
func _teinter(couleur: Color) -> void:
	if _remplissage.bg_color != couleur:
		_remplissage.bg_color = couleur


func _montrer_le_coup_brutal(barre: Array) -> void:
	_brutal.visible = "coup_brutal" in barre
	if not _brutal.visible:
		return
	var requises := int(Catalogue.obtenir_capacite("coup_brutal")["charges_requises"])
	var faites := mini(_combat._charges, requises)
	_brutal.text = "Coup brutal  " + "●".repeat(faites) + "○".repeat(requises - faites)
	_brutal.modulate = OR if faites >= requises else Color.WHITE


# Juste au-dessus de la barre d'objets.
func _placer() -> void:
	size = get_combined_minimum_size()
	var objets: Control = _hud._barre_objets
	var dessous := objets if objets.visible else _hud.barre_sorts as Control
	position = Vector2(dessous.position.x + (dessous.size.x - size.x) / 2.0, dessous.position.y - size.y - 8.0)
